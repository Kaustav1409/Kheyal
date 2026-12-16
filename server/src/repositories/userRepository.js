const { query } = require('../config/db');

function formatTimeHHMM(pgTime, fallback) {
  if (!pgTime || typeof pgTime !== 'string') {
    return fallback;
  }
  const match = pgTime.match(/^(\d{2}:\d{2})/);
  return match ? match[1] : fallback;
}

function mapPreferencesRow(row) {
  if (!row) return null;
  return {
    displayName: row.display_name || null,
    email: row.email,
    timezone: row.timezone,
    startByBufferHours:
      row.start_by_buffer_hours !== null && row.start_by_buffer_hours !== undefined
        ? Number(row.start_by_buffer_hours)
        : 2.0,
    quietHoursStart: formatTimeHHMM(row.quiet_hours_start, '23:00'),
    quietHoursEnd: formatTimeHHMM(row.quiet_hours_end, '07:00'),
    onboardingCompleted: Boolean(row.onboarding_completed),
  };
}

async function findByEmail(email) {
  const sql = `
    SELECT id, email, display_name, password_hash, timezone,
           start_by_buffer_hours, quiet_hours_start, quiet_hours_end, onboarding_completed,
           created_at, updated_at
    FROM users
    WHERE email = $1;
  `;
  const { rows } = await query(sql, [email.toLowerCase().trim()]);
  return rows[0] || null;
}

async function findById(id) {
  const sql = `
    SELECT id, email, display_name, password_hash, timezone,
           start_by_buffer_hours, quiet_hours_start, quiet_hours_end, onboarding_completed,
           created_at, updated_at
    FROM users
    WHERE id = $1;
  `;
  const { rows } = await query(sql, [id]);
  return rows[0] || null;
}

async function findPreferencesById(id, client = null) {
  const exec = client ? client.query.bind(client) : query;
  const sql = `
    SELECT email, display_name, timezone,
           start_by_buffer_hours, quiet_hours_start, quiet_hours_end, onboarding_completed
    FROM users
    WHERE id = $1;
  `;
  const { rows } = await exec(sql, [id]);
  return mapPreferencesRow(rows[0]);
}

async function lockAndGetPreferencesById(id, client) {
  const sql = `
    SELECT email, display_name, timezone,
           start_by_buffer_hours, quiet_hours_start, quiet_hours_end, onboarding_completed
    FROM users
    WHERE id = $1
    FOR UPDATE;
  `;
  const { rows } = await client.query(sql, [id]);
  return mapPreferencesRow(rows[0]);
}

async function shareLockAndGetPreferencesById(id, client) {
  const sql = `
    SELECT email, display_name, timezone,
           start_by_buffer_hours, quiet_hours_start, quiet_hours_end, onboarding_completed
    FROM users
    WHERE id = $1
    FOR SHARE;
  `;
  const { rows } = await client.query(sql, [id]);
  return mapPreferencesRow(rows[0]);
}

async function updatePreferences(id, fields, client = null) {
  const exec = client ? client.query.bind(client) : query;
  const columnMap = {
    displayName: 'display_name',
    timezone: 'timezone',
    startByBufferHours: 'start_by_buffer_hours',
    quietHoursStart: 'quiet_hours_start',
    quietHoursEnd: 'quiet_hours_end',
    onboardingCompleted: 'onboarding_completed',
  };

  const setClauses = [];
  const values = [id];
  let idx = 2;

  for (const [key, column] of Object.entries(columnMap)) {
    if (Object.prototype.hasOwnProperty.call(fields, key) && fields[key] !== undefined) {
      setClauses.push(`${column} = $${idx}`);
      values.push(fields[key]);
      idx++;
    }
  }

  if (setClauses.length === 0) {
    return await findPreferencesById(id, client);
  }

  setClauses.push('updated_at = NOW()');

  const sql = `
    UPDATE users
    SET ${setClauses.join(', ')}
    WHERE id = $1
    RETURNING email, display_name, timezone,
              start_by_buffer_hours, quiet_hours_start, quiet_hours_end, onboarding_completed;
  `;
  const { rows } = await exec(sql, values);
  return mapPreferencesRow(rows[0]);
}

async function create({ email, displayName = null, passwordHash = null, timezone = 'Asia/Kolkata' }) {
  const sql = `
    INSERT INTO users (email, display_name, password_hash, timezone)
    VALUES ($1, $2, $3, $4)
    RETURNING id, email, display_name, timezone,
              start_by_buffer_hours, quiet_hours_start, quiet_hours_end, onboarding_completed,
              created_at, updated_at;
  `;
  const { rows } = await query(sql, [email.toLowerCase().trim(), displayName, passwordHash, timezone]);
  return rows[0];
}

async function updateTimezone(id, timezone) {
  const sql = `
    UPDATE users
    SET timezone = $2, updated_at = NOW()
    WHERE id = $1
    RETURNING id, email, timezone, updated_at;
  `;
  const { rows } = await query(sql, [id, timezone]);
  return rows[0] || null;
}

async function updatePasswordHash(id, passwordHash, client = null) {
  const exec = client ? client.query.bind(client) : query;
  const sql = `
    UPDATE users
    SET password_hash = $2, updated_at = NOW()
    WHERE id = $1
    RETURNING id, email, updated_at;
  `;
  const { rows } = await exec(sql, [id, passwordHash]);
  return rows[0] || null;
}

module.exports = {
  findByEmail,
  findById,
  findPreferencesById,
  lockAndGetPreferencesById,
  shareLockAndGetPreferencesById,
  updatePreferences,
  create,
  updateTimezone,
  updatePasswordHash,
  formatTimeHHMM,
};

