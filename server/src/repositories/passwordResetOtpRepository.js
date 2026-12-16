const { query, withTransaction } = require('../config/db');
const {
  OTP_TTL_MS,
  OTP_MAX_ATTEMPTS,
  RESET_TOKEN_TTL_MS,
  verifyOtpHash,
  generateResetToken,
  hashResetToken,
} = require('../utils/otpCrypto');

async function invalidatePreviousOtps(userId, client = null) {
  const exec = client ? client.query.bind(client) : query;
  const sql = `
    UPDATE password_reset_otps
    SET used_at = NOW()
    WHERE user_id = $1 AND used_at IS NULL
    RETURNING id;
  `;
  const { rows } = await exec(sql, [userId]);
  return rows;
}

async function createOtpRecordWithCooldown(
  {
    userId,
    otpSalt,
    otpHash,
    cooldownMs = 0,
    expiresAt = new Date(Date.now() + OTP_TTL_MS),
    maxAttempts = OTP_MAX_ATTEMPTS,
  },
  client = null
) {
  const execute = async (txClient) => {
    // Serialize OTP issuance per user to prevent concurrent active OTPs and resend-cooldown races
    const { rows: userRows } = await txClient.query(
      'SELECT id FROM users WHERE id = $1 FOR UPDATE;',
      [userId]
    );
    if (!userRows[0]) {
      return { created: false, cooldownActive: false, record: null };
    }

    if (cooldownMs > 0) {
      const cooldownSql = `
        SELECT id, created_at
        FROM password_reset_otps
        WHERE user_id = $1
          AND used_at IS NULL
          AND expires_at > NOW()
          AND attempts < max_attempts
          AND created_at > NOW() - ($2 * INTERVAL '1 millisecond')
        ORDER BY created_at DESC
        LIMIT 1;
      `;
      const { rows: recentRows } = await txClient.query(cooldownSql, [userId, cooldownMs]);
      if (recentRows[0]) {
        return { created: false, cooldownActive: true, record: null };
      }
    }

    await invalidatePreviousOtps(userId, txClient);

    const sql = `
      INSERT INTO password_reset_otps (
        user_id, otp_salt, otp_hash, attempts, max_attempts, expires_at
      )
      VALUES ($1, $2, $3, 0, $4, $5)
      RETURNING id, user_id, otp_salt, otp_hash, attempts, max_attempts,
                expires_at, used_at, reset_token_hash, reset_token_expires_at,
                reset_completed_at, created_at;
    `;
    const { rows } = await txClient.query(sql, [
      userId,
      otpSalt,
      otpHash,
      maxAttempts,
      expiresAt,
    ]);
    return { created: true, cooldownActive: false, record: rows[0] };
  };

  if (client) {
    return execute(client);
  }
  return withTransaction(execute);
}

async function createOtpRecord(params, client = null) {
  const result = await createOtpRecordWithCooldown({ ...params, cooldownMs: 0 }, client);
  return result.record;
}

async function findActiveOtpForUser(userId, client = null) {
  const exec = client ? client.query.bind(client) : query;
  const sql = `
    SELECT id, user_id, otp_salt, otp_hash, attempts, max_attempts,
           expires_at, used_at, reset_token_hash, reset_token_expires_at,
           reset_completed_at, created_at
    FROM password_reset_otps
    WHERE user_id = $1
      AND used_at IS NULL
      AND expires_at > NOW()
      AND attempts < max_attempts
    ORDER BY created_at DESC
    LIMIT 1;
  `;
  const { rows } = await exec(sql, [userId]);
  return rows[0] || null;
}

async function incrementFailedAttempts(otpId, client = null) {
  const exec = client ? client.query.bind(client) : query;
  const sql = `
    UPDATE password_reset_otps
    SET
      attempts = attempts + 1,
      used_at = CASE
        WHEN attempts + 1 >= max_attempts THEN COALESCE(used_at, NOW())
        ELSE used_at
      END
    WHERE id = $1
      AND used_at IS NULL
      AND attempts < max_attempts
    RETURNING id, user_id, attempts, max_attempts, used_at, expires_at;
  `;
  const { rows } = await exec(sql, [otpId]);
  return rows[0] || null;
}

async function consumeOtpAndCreateResetToken(
  {
    otpId,
    resetTokenHash,
    resetTokenExpiresAt = new Date(Date.now() + RESET_TOKEN_TTL_MS),
  },
  client = null
) {
  const exec = client ? client.query.bind(client) : query;
  const sql = `
    UPDATE password_reset_otps
    SET
      used_at = NOW(),
      reset_token_hash = $2,
      reset_token_expires_at = $3
    WHERE id = $1
      AND used_at IS NULL
      AND expires_at > NOW()
      AND attempts < max_attempts
    RETURNING id, user_id, used_at, reset_token_hash, reset_token_expires_at, reset_completed_at;
  `;
  const { rows } = await exec(sql, [otpId, resetTokenHash, resetTokenExpiresAt]);
  return rows[0] || null;
}

/**
 * Atomically verifies a candidate 6-digit OTP under a PostgreSQL FOR UPDATE row lock.
 * - Prevents two concurrent requests from consuming the same OTP.
 * - Prevents concurrent failed attempts from losing attempt increments.
 * - On success, consumes the OTP and mints a single-use 256-bit reset token
 *   (returning the raw token ONLY to the trusted caller; only SHA-256 is stored).
 */
async function verifyAndConsumeOtp({
  userId,
  candidateOtp,
  verifyFn = verifyOtpHash,
  resetTokenTtlMs = RESET_TOKEN_TTL_MS,
}) {
  return withTransaction(async (txClient) => {
    const lockSql = `
      SELECT id, user_id, otp_salt, otp_hash, attempts, max_attempts,
             expires_at, used_at, created_at
      FROM password_reset_otps
      WHERE user_id = $1
        AND used_at IS NULL
      ORDER BY created_at DESC
      LIMIT 1
      FOR UPDATE;
    `;
    const { rows } = await txClient.query(lockSql, [userId]);
    const record = rows[0];

    if (!record) {
      return { ok: false, reason: 'not_found' };
    }

    if (new Date(record.expires_at).getTime() <= Date.now()) {
      await txClient.query(
        'UPDATE password_reset_otps SET used_at = NOW() WHERE id = $1 AND used_at IS NULL;',
        [record.id]
      );
      return { ok: false, reason: 'expired' };
    }

    if (record.attempts >= record.max_attempts) {
      await txClient.query(
        'UPDATE password_reset_otps SET used_at = NOW() WHERE id = $1 AND used_at IS NULL;',
        [record.id]
      );
      return { ok: false, reason: 'max_attempts' };
    }

    const isValid = verifyFn(candidateOtp, record.otp_salt, record.otp_hash);
    if (!isValid) {
      const updated = await incrementFailedAttempts(record.id, txClient);
      const exhausted = !updated || updated.attempts >= updated.max_attempts;
      return {
        ok: false,
        reason: exhausted ? 'max_attempts' : 'invalid',
        attempts: updated ? updated.attempts : record.max_attempts,
        maxAttempts: record.max_attempts,
      };
    }

    const rawResetToken = generateResetToken();
    const resetTokenHash = hashResetToken(rawResetToken);
    const resetTokenExpiresAt = new Date(Date.now() + resetTokenTtlMs);

    const consumed = await consumeOtpAndCreateResetToken(
      {
        otpId: record.id,
        resetTokenHash,
        resetTokenExpiresAt,
      },
      txClient
    );

    if (!consumed) {
      return { ok: false, reason: 'already_used' };
    }

    return {
      ok: true,
      otpId: consumed.id,
      userId: consumed.user_id,
      resetToken: rawResetToken,
      resetTokenExpiresAt: consumed.reset_token_expires_at,
    };
  });
}

async function findValidResetToken(resetTokenHash, client = null) {
  const exec = client ? client.query.bind(client) : query;
  const sql = `
    SELECT id, user_id, used_at, reset_token_hash, reset_token_expires_at, reset_completed_at
    FROM password_reset_otps
    WHERE reset_token_hash = $1
      AND used_at IS NOT NULL
      AND reset_completed_at IS NULL
      AND reset_token_expires_at > NOW()
    LIMIT 1;
  `;
  const { rows } = await exec(sql, [resetTokenHash]);
  return rows[0] || null;
}

async function consumeResetToken(resetTokenHash, client = null) {
  const exec = client ? client.query.bind(client) : query;
  const sql = `
    UPDATE password_reset_otps
    SET reset_completed_at = NOW()
    WHERE reset_token_hash = $1
      AND used_at IS NOT NULL
      AND reset_completed_at IS NULL
      AND reset_token_expires_at > NOW()
    RETURNING id, user_id, reset_completed_at;
  `;
  const { rows } = await exec(sql, [resetTokenHash]);
  return rows[0] || null;
}

async function cleanupExpiredRecords({ olderThanHours = 24 } = {}, client = null) {
  const exec = client ? client.query.bind(client) : query;
  const sql = `
    DELETE FROM password_reset_otps
    WHERE (
      (expires_at < NOW() - ($1 * INTERVAL '1 hour')
        AND (reset_token_expires_at IS NULL OR reset_token_expires_at < NOW() - ($1 * INTERVAL '1 hour')))
      OR (reset_completed_at IS NOT NULL AND reset_completed_at < NOW() - ($1 * INTERVAL '1 hour'))
    )
    RETURNING id;
  `;
  const { rows } = await exec(sql, [olderThanHours]);
  return rows.length;
}

module.exports = {
  invalidatePreviousOtps,
  createOtpRecord,
  createOtpRecordWithCooldown,
  findActiveOtpForUser,
  incrementFailedAttempts,
  consumeOtpAndCreateResetToken,
  verifyAndConsumeOtp,
  findValidResetToken,
  consumeResetToken,
  cleanupExpiredRecords,
};
