const { query } = require('../config/db');
const reminderDeliveryRepository = require('./reminderDeliveryRepository');

async function createMany(reminders, client = null) {
  if (!reminders || reminders.length === 0) {
    return [];
  }

  const exec = client ? client.query.bind(client) : query;
  const values = [];
  const rowsClauses = [];

  reminders.forEach((r, index) => {
    const offset = index * 4;
    values.push(r.deadlineId, r.kind, new Date(r.sendAt).toISOString(), r.status || 'pending');
    rowsClauses.push(`($${offset + 1}, $${offset + 2}, $${offset + 3}, $${offset + 4})`);
  });

  const sql = `
    INSERT INTO reminders (deadline_id, kind, send_at, status)
    VALUES ${rowsClauses.join(', ')}
    RETURNING id, deadline_id AS "deadlineId", kind, send_at AS "sendAt", status, attempts, created_at AS "createdAt";
  `;

  const { rows } = await exec(sql, values);
  return rows;
}

async function cancelPendingByDeadlineId(deadlineId, client = null) {
  const exec = client ? client.query.bind(client) : query;
  const sql = `
    UPDATE reminders
    SET status = 'cancelled'
    WHERE deadline_id = $1 AND status = 'pending'
    RETURNING id, deadline_id AS "deadlineId", kind, send_at AS "sendAt", status;
  `;
  const { rows } = await exec(sql, [deadlineId]);
  await reminderDeliveryRepository.cancelDeliveriesForDeadline(deadlineId, client);
  return rows;
}

async function findByDeadlineId(deadlineId) {
  const sql = `
    SELECT 
      id, 
      deadline_id AS "deadlineId", 
      kind, 
      send_at AS "sendAt", 
      status, 
      attempts, 
      sent_at AS "sentAt", 
      error_details AS "errorDetails", 
      created_at AS "createdAt"
    FROM reminders
    WHERE deadline_id = $1
    ORDER BY send_at ASC;
  `;
  const { rows } = await query(sql, [deadlineId]);
  return rows;
}

async function deleteByDeadlineId(deadlineId) {
  const sql = `
    DELETE FROM reminders
    WHERE deadline_id = $1
    RETURNING id;
  `;
  const { rows } = await query(sql, [deadlineId]);
  return rows;
}

async function findFeedByUser(userId, { limit = 50, unreadOnly = false } = {}) {
  const conditions = [`d.user_id = $1`, `r.status = 'sent'`];
  const values = [userId];

  if (unreadOnly) {
    conditions.push('r.opened_at IS NULL');
  }

  values.push(limit);

  const feedSql = `
    SELECT
      r.id,
      r.deadline_id AS "deadlineId",
      r.kind,
      r.send_at AS "sendAt",
      r.status,
      r.sent_at AS "sentAt",
      r.opened_at AS "openedAt",
      r.created_at AS "createdAt",
      d.title AS "deadlineTitle",
      d.subject AS "deadlineSubject",
      d.due_at AS "deadlineDueAt",
      d.has_due_time AS "deadlineHasDueTime",
      d.effort_hours AS "deadlineEffortHours",
      d.status AS "deadlineStatus"
    FROM reminders r
    JOIN deadlines d ON r.deadline_id = d.id
    WHERE ${conditions.join(' AND ')}
    ORDER BY COALESCE(r.sent_at, r.send_at) DESC, r.id DESC
    LIMIT $2;
  `;

  const unreadSql = `
    SELECT COUNT(*)::INTEGER AS "unreadCount"
    FROM reminders r
    JOIN deadlines d ON r.deadline_id = d.id
    WHERE d.user_id = $1
      AND r.status = 'sent'
      AND r.opened_at IS NULL;
  `;

  const [feedResult, unreadResult] = await Promise.all([
    query(feedSql, values),
    query(unreadSql, [userId]),
  ]);

  return {
    rows: feedResult.rows,
    unreadCount: unreadResult.rows[0] ? unreadResult.rows[0].unreadCount : 0,
  };
}

async function markOpenedByIdAndUser({ id, userId }) {
  const sql = `
    UPDATE reminders r
    SET opened_at = COALESCE(r.opened_at, NOW())
    FROM deadlines d
    WHERE r.deadline_id = d.id
      AND r.id = $1
      AND d.user_id = $2
    RETURNING
      r.id,
      r.deadline_id AS "deadlineId",
      r.kind,
      r.status,
      r.send_at AS "sendAt",
      r.sent_at AS "sentAt",
      r.opened_at AS "openedAt";
  `;
  const { rows } = await query(sql, [id, userId]);
  return rows[0] || null;
}

async function lockActiveFutureDeadlinesForUser(userId, client) {
  const sql = `
    SELECT
      id,
      user_id AS "userId",
      title,
      subject,
      due_at AS "dueAt",
      has_due_time AS "hasDueTime",
      effort_hours AS "effortHours",
      status
    FROM deadlines
    WHERE user_id = $1
      AND status = 'active'
      AND due_at IS NOT NULL
      AND due_at > NOW()
    ORDER BY id ASC
    FOR UPDATE;
  `;
  const { rows } = await client.query(sql, [userId]);
  return rows;
}

async function cancelPendingByDeadlineIds(deadlineIds, client) {
  if (!deadlineIds || deadlineIds.length === 0) {
    return [];
  }
  const sql = `
    UPDATE reminders
    SET status = 'cancelled'
    WHERE deadline_id = ANY($1::uuid[])
      AND status = 'pending'
    RETURNING id, deadline_id AS "deadlineId", kind, send_at AS "sendAt", status;
  `;
  const { rows } = await client.query(sql, [deadlineIds]);
  // M34-L-02: cancel deliveries ONLY for the exact reminders that were cancelled
  // in this preference reschedule — never cancel pending retries of already-sent reminders.
  const cancelledIds = rows.map((r) => r.id);
  if (cancelledIds.length > 0) {
    await reminderDeliveryRepository.cancelDeliveriesForReminderIds(cancelledIds, client);
  }
  return rows;
}

async function findDispatchedKindsByDeadlineIds(deadlineIds, client) {
  if (!deadlineIds || deadlineIds.length === 0) {
    return [];
  }
  const sql = `
    SELECT DISTINCT
      deadline_id AS "deadlineId",
      kind
    FROM reminders
    WHERE deadline_id = ANY($1::uuid[])
      AND status IN ('sent', 'processing');
  `;
  const { rows } = await client.query(sql, [deadlineIds]);
  return rows;
}

module.exports = {
  createMany,
  cancelPendingByDeadlineId,
  findByDeadlineId,
  deleteByDeadlineId,
  findFeedByUser,
  markOpenedByIdAndUser,
  lockActiveFutureDeadlinesForUser,
  cancelPendingByDeadlineIds,
  findDispatchedKindsByDeadlineIds,
};

