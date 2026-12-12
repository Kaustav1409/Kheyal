const { query, getClient } = require('../config/db');
const reminderDeliveryRepository = require('./reminderDeliveryRepository');

/**
 * Registers or refreshes an FCM device push token for [userId].
 *
 * Wraps the `device_push_tokens` upsert and cross-account pending-delivery
 * cancellation in one transaction so a reassignment cannot leave stale
 * pending deliveries uncommitted or vice versa (M34-M-02).
 */
async function upsertToken({ userId, platform, fcmToken, deviceName = null }) {
  const client = await getClient();
  try {
    await client.query('BEGIN;');
    const sql = `
      INSERT INTO device_push_tokens (user_id, platform, fcm_token, device_name, last_seen_at)
      VALUES ($1, $2, $3, $4, NOW())
      ON CONFLICT (fcm_token)
      DO UPDATE SET
        user_id = EXCLUDED.user_id,
        platform = EXCLUDED.platform,
        device_name = COALESCE(EXCLUDED.device_name, device_push_tokens.device_name),
        last_seen_at = NOW()
      RETURNING
        id,
        user_id AS "userId",
        platform,
        device_name AS "deviceName",
        created_at AS "createdAt",
        last_seen_at AS "lastSeenAt";
    `;
    const { rows } = await client.query(sql, [userId, platform, fcmToken, deviceName]);
    const saved = rows[0];
    if (saved) {
      await reminderDeliveryRepository.cancelDeliveriesForDestination('fcm', saved.id, {
        excludeUserId: userId,
        client,
      });
    }
    await client.query('COMMIT;');
    return saved;
  } catch (err) {
    await client.query('ROLLBACK;');
    throw err;
  } finally {
    client.release();
  }
}

/**
 * Ownership-checked unregister for logout / settings disconnect, executed
 * atomically with pending delivery cancellation (M34-M-02).
 */
async function deleteTokenForUser({ userId, fcmToken }) {
  const client = await getClient();
  try {
    await client.query('BEGIN;');
    const sql = `
      DELETE FROM device_push_tokens
      WHERE fcm_token = $1 AND user_id = $2
      RETURNING id;
    `;
    const { rows } = await client.query(sql, [fcmToken, userId]);
    const deleted = rows[0] || null;
    if (deleted) {
      await reminderDeliveryRepository.cancelDeliveriesForDestination('fcm', deleted.id, {
        client,
      });
    }
    await client.query('COMMIT;');
    return deleted;
  } catch (err) {
    await client.query('ROLLBACK;');
    throw err;
  } finally {
    client.release();
  }
}

/**
 * Trusted backend cleanup after FCM confirms a token is invalid or unregistered,
 * executed atomically with pending delivery cancellation (M34-M-02).
 */
async function deleteByToken(fcmToken) {
  const client = await getClient();
  try {
    await client.query('BEGIN;');
    const sql = `
      DELETE FROM device_push_tokens
      WHERE fcm_token = $1
      RETURNING id;
    `;
    const { rows } = await client.query(sql, [fcmToken]);
    const deleted = rows[0] || null;
    if (deleted) {
      await reminderDeliveryRepository.cancelDeliveriesForDestination('fcm', deleted.id, {
        client,
      });
    }
    await client.query('COMMIT;');
    return deleted;
  } catch (err) {
    await client.query('ROLLBACK;');
    throw err;
  } finally {
    client.release();
  }
}

async function findByUserId(userId, client = null) {
  const exec = client ? client.query.bind(client) : query;
  const sql = `
    SELECT
      id,
      user_id AS "userId",
      platform,
      fcm_token AS "fcmToken",
      device_name AS "deviceName",
      created_at AS "createdAt",
      last_seen_at AS "lastSeenAt"
    FROM device_push_tokens
    WHERE user_id = $1
    ORDER BY last_seen_at DESC;
  `;
  const { rows } = await exec(sql, [userId]);
  return rows;
}

async function findByIdAndUser({ id, userId }) {
  const sql = `
    SELECT
      id,
      user_id AS "userId",
      platform,
      fcm_token AS "fcmToken",
      device_name AS "deviceName",
      created_at AS "createdAt",
      last_seen_at AS "lastSeenAt"
    FROM device_push_tokens
    WHERE id = $1 AND user_id = $2;
  `;
  const { rows } = await query(sql, [id, userId]);
  return rows[0] || null;
}

async function countByUserId(userId) {
  const sql = `
    SELECT COUNT(*)::INTEGER AS count
    FROM device_push_tokens
    WHERE user_id = $1;
  `;
  const { rows } = await query(sql, [userId]);
  return rows[0] ? rows[0].count : 0;
}

module.exports = {
  upsertToken,
  deleteTokenForUser,
  deleteByToken,
  findByUserId,
  findByIdAndUser,
  countByUserId,
};
