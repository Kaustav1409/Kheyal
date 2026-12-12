const { query, getClient } = require('../config/db');
const reminderDeliveryRepository = require('./reminderDeliveryRepository');

async function upsert({ userId, endpoint, p256dh, auth }) {
  const client = await getClient();
  try {
    await client.query('BEGIN;');
    const sql = `
      INSERT INTO push_subscriptions (user_id, endpoint, p256dh, auth)
      VALUES ($1, $2, $3, $4)
      ON CONFLICT (endpoint)
      DO UPDATE SET user_id = $1, p256dh = $3, auth = $4
      RETURNING id, user_id AS "userId", endpoint, created_at AS "createdAt";
    `;
    const { rows } = await client.query(sql, [userId, endpoint, p256dh, auth]);
    const saved = rows[0];
    if (saved) {
      await reminderDeliveryRepository.cancelDeliveriesForDestination('web', saved.id, {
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

async function deleteByEndpointAndUser({ endpoint, userId }) {
  const client = await getClient();
  try {
    await client.query('BEGIN;');
    const sql = `
      DELETE FROM push_subscriptions
      WHERE endpoint = $1 AND user_id = $2
      RETURNING id;
    `;
    const { rows } = await client.query(sql, [endpoint, userId]);
    const deleted = rows[0] || null;
    if (deleted) {
      await reminderDeliveryRepository.cancelDeliveriesForDestination('web', deleted.id, {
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

async function deleteByEndpoint(endpoint) {
  const client = await getClient();
  try {
    await client.query('BEGIN;');
    const sql = `
      DELETE FROM push_subscriptions
      WHERE endpoint = $1
      RETURNING id;
    `;
    const { rows } = await client.query(sql, [endpoint]);
    const deleted = rows[0] || null;
    if (deleted) {
      await reminderDeliveryRepository.cancelDeliveriesForDestination('web', deleted.id, {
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
    SELECT id, user_id AS "userId", endpoint, p256dh, auth, created_at AS "createdAt"
    FROM push_subscriptions
    WHERE user_id = $1;
  `;
  const { rows } = await exec(sql, [userId]);
  return rows;
}

async function findByIdAndUser({ id, userId }) {
  const sql = `
    SELECT id, user_id AS "userId", endpoint, p256dh, auth, created_at AS "createdAt"
    FROM push_subscriptions
    WHERE id = $1 AND user_id = $2;
  `;
  const { rows } = await query(sql, [id, userId]);
  return rows[0] || null;
}

module.exports = {
  upsert,
  deleteByEndpointAndUser,
  deleteByEndpoint,
  findByUserId,
  findByIdAndUser,
};
