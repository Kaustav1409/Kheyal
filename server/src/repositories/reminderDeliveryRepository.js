const { query } = require('../config/db');

const DEFAULT_LEASE_SECONDS = 120;

/**
 * Idempotently creates one pending delivery record per destination for [reminderId].
 * Uses `UNIQUE (reminder_id, channel, destination_id)` so repeated fan-out never
 * produces duplicate delivery rows. Never stores raw FCM tokens or push endpoints.
 */
async function createPendingDeliveries(reminderId, destinations, client = null) {
  if (!destinations || destinations.length === 0) {
    return [];
  }

  const exec = client ? client.query.bind(client) : query;
  const values = [];
  const tuples = [];

  destinations.forEach((dest, idx) => {
    const offset = idx * 3;
    values.push(reminderId, dest.channel, dest.destinationId);
    tuples.push(`($${offset + 1}, $${offset + 2}, $${offset + 3})`);
  });

  const sql = `
    INSERT INTO reminder_deliveries (reminder_id, channel, destination_id)
    VALUES ${tuples.join(', ')}
    ON CONFLICT (reminder_id, channel, destination_id) DO NOTHING
    RETURNING
      id,
      reminder_id AS "reminderId",
      channel,
      destination_id AS "destinationId",
      status,
      attempts,
      next_attempt_at AS "nextAttemptAt",
      created_at AS "createdAt";
  `;
  const { rows } = await exec(sql, values);
  return rows;
}

/**
 * Atomically claims due pending deliveries using `FOR UPDATE OF rd SKIP LOCKED`,
 * setting a bounded processing lease so crashed workers can be recovered safely.
 */
async function claimDueDeliveries(
  limit = 50,
  { leaseSeconds = DEFAULT_LEASE_SECONDS, reminderId = null } = {}
) {
  const filterReminder = reminderId ? 'AND rd.reminder_id = $3' : '';
  const params = reminderId ? [limit, leaseSeconds, reminderId] : [limit, leaseSeconds];

  const sql = `
    WITH claimable AS (
      SELECT rd.id
      FROM reminder_deliveries rd
      WHERE rd.status = 'pending'
        AND rd.next_attempt_at <= NOW()
        ${filterReminder}
      ORDER BY rd.next_attempt_at ASC, rd.id ASC
      LIMIT $1
      FOR UPDATE OF rd SKIP LOCKED
    )
    UPDATE reminder_deliveries rd
    SET
      status = 'processing',
      attempts = rd.attempts + 1,
      claimed_at = NOW(),
      lease_expires_at = NOW() + ($2 || ' seconds')::INTERVAL,
      updated_at = NOW()
    FROM claimable c
    JOIN reminder_deliveries rd2 ON c.id = rd2.id
    JOIN reminders r ON rd2.reminder_id = r.id
    JOIN deadlines d ON r.deadline_id = d.id
    WHERE rd.id = c.id
    RETURNING
      rd.id,
      rd.reminder_id AS "reminderId",
      rd.channel,
      rd.destination_id AS "destinationId",
      rd.status,
      rd.attempts,
      rd.claimed_at AS "claimedAt",
      rd.lease_expires_at AS "leaseExpiresAt",
      r.deadline_id AS "deadlineId",
      r.kind,
      r.status AS "reminderStatus",
      d.user_id AS "userId",
      d.title,
      d.subject,
      d.due_at AS "dueAt",
      d.effort_hours AS "effortHours",
      d.has_due_time AS "hasDueTime",
      d.status AS "deadlineStatus";
  `;
  const { rows } = await query(sql, params);
  return rows;
}

async function markDelivered(deliveryId, { expectedAttempts = null } = {}) {
  const attemptsClause = expectedAttempts !== null ? 'AND attempts = $2' : '';
  const params = expectedAttempts !== null ? [deliveryId, expectedAttempts] : [deliveryId];
  const sql = `
    UPDATE reminder_deliveries
    SET
      status = 'delivered',
      delivered_at = NOW(),
      lease_expires_at = NULL,
      last_error_code = NULL,
      last_error_message = NULL,
      updated_at = NOW()
    WHERE id = $1
      AND status = 'processing'
      ${attemptsClause}
    RETURNING
      id,
      reminder_id AS "reminderId",
      channel,
      destination_id AS "destinationId",
      status,
      attempts,
      delivered_at AS "deliveredAt";
  `;
  const { rows } = await query(sql, params);
  return rows[0] || null;
}

async function scheduleRetry(
  deliveryId,
  nextAttemptAt,
  { errorCode = null, errorMessage = null, expectedAttempts = null } = {}
) {
  const attemptsClause = expectedAttempts !== null ? 'AND attempts = $5' : '';
  const params = [
    deliveryId,
    new Date(nextAttemptAt).toISOString(),
    errorCode,
    errorMessage,
  ];
  if (expectedAttempts !== null) {
    params.push(expectedAttempts);
  }
  const sql = `
    UPDATE reminder_deliveries
    SET
      status = 'pending',
      next_attempt_at = $2,
      lease_expires_at = NULL,
      last_error_code = $3,
      last_error_message = $4,
      updated_at = NOW()
    WHERE id = $1
      AND status = 'processing'
      ${attemptsClause}
    RETURNING
      id,
      reminder_id AS "reminderId",
      channel,
      destination_id AS "destinationId",
      status,
      attempts,
      next_attempt_at AS "nextAttemptAt",
      last_error_code AS "lastErrorCode";
  `;
  const { rows } = await query(sql, params);
  return rows[0] || null;
}

/**
 * Safely defers an FCM delivery when Firebase is unconfigured without consuming
 * retry attempts, so it automatically resumes once Firebase credentials are configured.
 */
async function deferUnconfigured(
  deliveryId,
  nextAttemptAt,
  {
    errorCode = 'fcm/not-configured',
    errorMessage = 'Firebase messaging is not configured',
    expectedAttempts = null,
  } = {}
) {
  const attemptsClause = expectedAttempts !== null ? 'AND attempts = $5' : '';
  const params = [
    deliveryId,
    new Date(nextAttemptAt).toISOString(),
    errorCode,
    errorMessage,
  ];
  if (expectedAttempts !== null) {
    params.push(expectedAttempts);
  }
  const sql = `
    UPDATE reminder_deliveries
    SET
      status = 'pending',
      attempts = GREATEST(attempts - 1, 0),
      next_attempt_at = $2,
      lease_expires_at = NULL,
      last_error_code = $3,
      last_error_message = $4,
      updated_at = NOW()
    WHERE id = $1
      AND status = 'processing'
      ${attemptsClause}
    RETURNING
      id,
      reminder_id AS "reminderId",
      channel,
      destination_id AS "destinationId",
      status,
      attempts,
      next_attempt_at AS "nextAttemptAt",
      last_error_code AS "lastErrorCode";
  `;
  const { rows } = await query(sql, params);
  return rows[0] || null;
}

async function markFailed(
  deliveryId,
  { errorCode = null, errorMessage = null, expectedAttempts = null } = {}
) {
  const attemptsClause = expectedAttempts !== null ? 'AND attempts = $4' : '';
  const params = [deliveryId, errorCode, errorMessage];
  if (expectedAttempts !== null) {
    params.push(expectedAttempts);
  }
  const sql = `
    UPDATE reminder_deliveries
    SET
      status = 'failed',
      lease_expires_at = NULL,
      last_error_code = $2,
      last_error_message = $3,
      updated_at = NOW()
    WHERE id = $1
      AND status = 'processing'
      ${attemptsClause}
    RETURNING
      id,
      reminder_id AS "reminderId",
      channel,
      destination_id AS "destinationId",
      status,
      attempts,
      last_error_code AS "lastErrorCode";
  `;
  const { rows } = await query(sql, params);
  return rows[0] || null;
}

async function markCancelled(
  deliveryId,
  { errorCode = null, errorMessage = null, expectedAttempts = null } = {}
) {
  const attemptsClause = expectedAttempts !== null ? 'AND attempts = $4' : '';
  const params = [deliveryId, errorCode, errorMessage];
  if (expectedAttempts !== null) {
    params.push(expectedAttempts);
  }
  const sql = `
    UPDATE reminder_deliveries
    SET
      status = 'cancelled',
      lease_expires_at = NULL,
      last_error_code = $2,
      last_error_message = $3,
      updated_at = NOW()
    WHERE id = $1
      AND status = 'processing'
      ${attemptsClause}
    RETURNING
      id,
      reminder_id AS "reminderId",
      channel,
      destination_id AS "destinationId",
      status;
  `;
  const { rows } = await query(sql, params);
  return rows[0] || null;
}

async function cancelDeliveriesForReminder(reminderId, client = null) {
  const exec = client ? client.query.bind(client) : query;
  const sql = `
    UPDATE reminder_deliveries
    SET
      status = 'cancelled',
      lease_expires_at = NULL,
      last_error_code = COALESCE(last_error_code, 'reminder/cancelled'),
      last_error_message = COALESCE(last_error_message, 'Parent reminder cancelled'),
      updated_at = NOW()
    WHERE reminder_id = $1
      AND status IN ('pending', 'processing')
    RETURNING id;
  `;
  const { rows } = await exec(sql, [reminderId]);
  return rows;
}

async function cancelDeliveriesForReminderIds(reminderIds, client = null) {
  if (!reminderIds || reminderIds.length === 0) {
    return [];
  }
  const exec = client ? client.query.bind(client) : query;
  const sql = `
    UPDATE reminder_deliveries
    SET
      status = 'cancelled',
      lease_expires_at = NULL,
      last_error_code = COALESCE(last_error_code, 'reminder/cancelled'),
      last_error_message = COALESCE(last_error_message, 'Parent reminder cancelled'),
      updated_at = NOW()
    WHERE reminder_id = ANY($1::uuid[])
      AND status IN ('pending', 'processing')
    RETURNING id, reminder_id AS "reminderId";
  `;
  const { rows } = await exec(sql, [reminderIds]);
  return rows;
}

async function cancelDeliveriesForDeadline(deadlineId, client = null) {
  const exec = client ? client.query.bind(client) : query;
  const sql = `
    UPDATE reminder_deliveries rd
    SET
      status = 'cancelled',
      lease_expires_at = NULL,
      last_error_code = COALESCE(rd.last_error_code, 'reminder/cancelled'),
      last_error_message = COALESCE(rd.last_error_message, 'Deadline reminders cancelled'),
      updated_at = NOW()
    FROM reminders r
    WHERE rd.reminder_id = r.id
      AND r.deadline_id = $1
      AND rd.status IN ('pending', 'processing')
    RETURNING rd.id;
  `;
  const { rows } = await exec(sql, [deadlineId]);
  return rows;
}

async function cancelDeliveriesForDestination(
  channel,
  destinationId,
  { excludeUserId = null, client = null } = {}
) {
  const exec = client ? client.query.bind(client) : query;
  if (excludeUserId) {
    const sql = `
      UPDATE reminder_deliveries rd
      SET
        status = 'cancelled',
        lease_expires_at = NULL,
        last_error_code = 'destination/reassigned',
        last_error_message = 'Destination reassigned to another account',
        updated_at = NOW()
      FROM reminders r
      JOIN deadlines d ON r.deadline_id = d.id
      WHERE rd.reminder_id = r.id
        AND rd.channel = $1
        AND rd.destination_id = $2
        AND d.user_id <> $3
        AND rd.status IN ('pending', 'processing')
      RETURNING rd.id;
    `;
    const { rows } = await exec(sql, [channel, destinationId, excludeUserId]);
    return rows;
  }

  const sql = `
    UPDATE reminder_deliveries
    SET
      status = 'cancelled',
      lease_expires_at = NULL,
      last_error_code = 'destination/removed',
      last_error_message = 'Destination removed or invalidated',
      updated_at = NOW()
    WHERE channel = $1
      AND destination_id = $2
      AND status IN ('pending', 'processing')
    RETURNING id;
  `;
  const { rows } = await exec(sql, [channel, destinationId]);
  return rows;
}

async function findByReminderId(reminderId) {
  const sql = `
    SELECT
      id,
      reminder_id AS "reminderId",
      channel,
      destination_id AS "destinationId",
      status,
      attempts,
      next_attempt_at AS "nextAttemptAt",
      claimed_at AS "claimedAt",
      lease_expires_at AS "leaseExpiresAt",
      delivered_at AS "deliveredAt",
      last_error_code AS "lastErrorCode",
      last_error_message AS "lastErrorMessage",
      created_at AS "createdAt",
      updated_at AS "updatedAt"
    FROM reminder_deliveries
    WHERE reminder_id = $1
    ORDER BY created_at ASC, id ASC;
  `;
  const { rows } = await query(sql, [reminderId]);
  return rows;
}

/**
 * Recovers processing deliveries whose worker lease expired (e.g., after a crash).
 * Rows below [maxAttempts] return to `pending` for retry; rows at/above [maxAttempts]
 * transition to `failed`.
 */
async function recoverExpiredProcessingClaims(maxAttempts = 3) {
  const retrySql = `
    UPDATE reminder_deliveries
    SET
      status = 'pending',
      lease_expires_at = NULL,
      next_attempt_at = NOW(),
      last_error_code = COALESCE(last_error_code, 'worker/lease-expired'),
      last_error_message = COALESCE(last_error_message, 'Recovered after worker lease expiration'),
      updated_at = NOW()
    WHERE status = 'processing'
      AND lease_expires_at IS NOT NULL
      AND lease_expires_at < NOW()
      AND attempts < $1
    RETURNING id;
  `;
  const failSql = `
    UPDATE reminder_deliveries
    SET
      status = 'failed',
      lease_expires_at = NULL,
      last_error_code = COALESCE(last_error_code, 'worker/lease-expired'),
      last_error_message = COALESCE(last_error_message, 'Failed after lease expiration at max attempts'),
      updated_at = NOW()
    WHERE status = 'processing'
      AND lease_expires_at IS NOT NULL
      AND lease_expires_at < NOW()
      AND attempts >= $1
    RETURNING id;
  `;

  const [retried, failed] = await Promise.all([
    query(retrySql, [maxAttempts]),
    query(failSql, [maxAttempts]),
  ]);

  return {
    requeuedCount: retried.rows.length,
    failedCount: failed.rows.length,
  };
}

module.exports = {
  DEFAULT_LEASE_SECONDS,
  createPendingDeliveries,
  claimDueDeliveries,
  markDelivered,
  scheduleRetry,
  deferUnconfigured,
  markFailed,
  markCancelled,
  cancelDeliveriesForReminder,
  cancelDeliveriesForReminderIds,
  cancelDeliveriesForDeadline,
  cancelDeliveriesForDestination,
  findByReminderId,
  recoverExpiredProcessingClaims,
};
