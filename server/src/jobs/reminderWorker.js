const { query, getClient } = require('../config/db');
const { webpush } = require('../config/push');
const fcm = require('../config/fcm');
const pushSubscriptionRepository = require('../repositories/pushSubscriptionRepository');
const deviceTokenRepository = require('../repositories/deviceTokenRepository');
const reminderDeliveryRepository = require('../repositories/reminderDeliveryRepository');

const MAX_ATTEMPTS = 3;
const GRACE_WINDOW_MINUTES = 15;
const RETRY_BASE_DELAY_MS = 60 * 1000;
const UNCONFIGURED_DEFER_MS = 5 * 60 * 1000;

/**
 * Generates clear, helpful English notification copy consistent with the mobile UI (M3 Decision 1).
 */
function formatNotification(reminder, deadline) {
  const titleText = deadline.title || 'Deadline';
  let title = '';
  let body = '';

  switch (reminder.kind) {
    case '48h':
      title = `${titleText} — 2 days left`;
      body = deadline.effort_hours
        ? `~${Number(deadline.effort_hours)}h of work. Start a small piece today?`
        : '2 days remaining. Plan your start today.';
      break;
    case '24h':
      title = `Due tomorrow: ${titleText}`;
      body = 'Due in 24 hours. Stay on track.';
      break;
    case '6h':
      title = `Due in 6 hours: ${titleText}`;
      body = '6 hours left — start now to finish comfortably.';
      break;
    case 'night_before':
      title = `Due tomorrow: ${titleText}`;
      body = 'No due time set — review your plan in the morning.';
      break;
    case 'morning_of':
      title = `Due today: ${titleText}`;
      body = 'Due today. Start your plan with this task.';
      break;
    default:
      title = `Reminder: ${titleText}`;
      body = 'Deadline approaching.';
  }

  return {
    title,
    body,
    icon: '/icon-192.png',
    badge: '/badge-72.png',
    data: {
      deadlineId: deadline.id || reminder.deadline_id,
      url: '/deadlines',
      kind: reminder.kind,
    },
  };
}

/**
 * Expires reminders that missed the grace window during server restarts.
 */
async function expireMissedReminders(graceMinutes = GRACE_WINDOW_MINUTES) {
  const sql = `
    UPDATE reminders
    SET status = 'skipped', error_details = 'Missed during server downtime; outside grace window'
    WHERE status = 'pending'
      AND send_at < NOW() - ($1 || ' minutes')::INTERVAL
    RETURNING id;
  `;
  const { rows } = await query(sql, [graceMinutes]);
  return rows.length;
}

/**
 * Atomically claims due reminder rows using FOR UPDATE SKIP LOCKED.
 */
async function claimDueReminders(limit = 50, graceMinutes = GRACE_WINDOW_MINUTES) {
  const sql = `
    WITH claimable AS (
      SELECT r.id
      FROM reminders r
      JOIN deadlines d ON r.deadline_id = d.id
      WHERE r.status = 'pending'
        AND r.send_at <= NOW()
        AND r.send_at >= NOW() - ($2 || ' minutes')::INTERVAL
        AND d.status = 'active'
      ORDER BY r.send_at ASC
      LIMIT $1
      FOR UPDATE OF r SKIP LOCKED
    )
    UPDATE reminders r
    SET status = 'processing', attempts = r.attempts + 1
    FROM claimable
    JOIN deadlines d ON claimable.id = d.id -- joining for deadline details
    WHERE r.id = claimable.id
    RETURNING 
      r.id, 
      r.deadline_id, 
      r.kind, 
      r.send_at, 
      r.attempts, 
      d.user_id, 
      d.title, 
      d.subject, 
      d.due_at, 
      d.effort_hours, 
      d.has_due_time;
  `;

  // Note: the RETURNING join above joins d on r.deadline_id
  const properSql = `
    WITH claimable AS (
      SELECT r.id
      FROM reminders r
      JOIN deadlines d ON r.deadline_id = d.id
      WHERE r.status = 'pending'
        AND r.send_at <= NOW()
        AND r.send_at >= NOW() - ($2 || ' minutes')::INTERVAL
        AND d.status = 'active'
      ORDER BY r.send_at ASC
      LIMIT $1
      FOR UPDATE OF r SKIP LOCKED
    )
    UPDATE reminders r
    SET status = 'processing', attempts = r.attempts + 1
    FROM claimable c
    JOIN reminders r2 ON c.id = r2.id
    JOIN deadlines d ON r2.deadline_id = d.id
    WHERE r.id = c.id
    RETURNING 
      r.id, 
      r.deadline_id, 
      r.kind, 
      r.send_at, 
      r.attempts, 
      d.user_id, 
      d.title, 
      d.subject, 
      d.due_at, 
      d.effort_hours, 
      d.has_due_time;
  `;

  const { rows } = await query(properSql, [limit, graceMinutes]);
  return rows;
}

/**
 * Atomically fans out a claimed reminder into per-destination `reminder_deliveries`
 * rows and marks the parent reminder `sent` inside one PostgreSQL transaction
 * (`BEGIN … COMMIT`, M34-M-01) so a partial crash can never leave `reminders.status`
 * stuck in `processing` with committed deliveries or vice versa.
 */
async function fanOutReminder(claimedReminder) {
  const client = await getClient();
  try {
    await client.query('BEGIN;');

    const subscriptions = await pushSubscriptionRepository.findByUserId(
      claimedReminder.user_id,
      client
    );
    const deviceTokens = await deviceTokenRepository.findByUserId(
      claimedReminder.user_id,
      client
    );

    const destinations = [
      ...subscriptions.map((sub) => ({ channel: 'web', destinationId: sub.id })),
      ...deviceTokens.map((dev) => ({ channel: 'fcm', destinationId: dev.id })),
    ];

    const createdDeliveries = await reminderDeliveryRepository.createPendingDeliveries(
      claimedReminder.id,
      destinations,
      client
    );

    // In-app Notification Centre visibility is decoupled from external push success.
    const note =
      destinations.length === 0 ? 'No active push subscriptions registered' : null;
    await client.query(
      `UPDATE reminders SET status = 'sent', sent_at = COALESCE(sent_at, NOW()), error_details = $2 WHERE id = $1;`,
      [claimedReminder.id, note]
    );

    await client.query('COMMIT;');

    return {
      reminderId: claimedReminder.id,
      totalDestinations: destinations.length,
      createdDeliveriesCount: createdDeliveries.length,
    };
  } catch (err) {
    await client.query('ROLLBACK;');
    throw err;
  } finally {
    client.release();
  }
}

function computeNextRetryAt(attempts) {
  const delayMs = RETRY_BASE_DELAY_MS * Math.max(1, attempts);
  return new Date(Date.now() + delayMs);
}

/**
 * Processes a single claimed `reminder_deliveries` row independently.
 *
 * Verifies destination ownership before dispatch, applies per-destination
 * retry backoff (MAX_ATTEMPTS = 3), prunes only confirmed permanent invalid
 * destinations, and defers FCM deliveries without burning retries when
 * Firebase is unconfigured.
 */
async function processDelivery(delivery) {
  const expectedAttempts = delivery.attempts;

  if (delivery.deadlineStatus !== 'active' || delivery.reminderStatus === 'cancelled') {
    await reminderDeliveryRepository.markCancelled(delivery.id, {
      errorCode: 'reminder/cancelled',
      errorMessage: 'Parent deadline or reminder is no longer active',
      expectedAttempts,
    });
    return { status: 'cancelled', channel: delivery.channel };
  }

  const deadline = {
    id: delivery.deadlineId,
    title: delivery.title,
    subject: delivery.subject,
    effort_hours: delivery.effortHours,
  };
  const payload = formatNotification(
    { kind: delivery.kind, deadline_id: delivery.deadlineId },
    deadline
  );

  if (delivery.channel === 'web') {
    const sub = await pushSubscriptionRepository.findByIdAndUser({
      id: delivery.destinationId,
      userId: delivery.userId,
    });
    if (!sub) {
      await reminderDeliveryRepository.markCancelled(delivery.id, {
        errorCode: 'destination/removed',
        errorMessage: 'Web push subscription is no longer registered for this user',
        expectedAttempts,
      });
      return { status: 'cancelled', channel: 'web' };
    }

    try {
      await webpush.sendNotification(
        {
          endpoint: sub.endpoint,
          keys: {
            p256dh: sub.p256dh,
            auth: sub.auth,
          },
        },
        JSON.stringify(payload)
      );
      await reminderDeliveryRepository.markDelivered(delivery.id, { expectedAttempts });
      return { status: 'delivered', channel: 'web' };
    } catch (err) {
      const statusCode = err && err.statusCode ? err.statusCode : null;
      const errorMessage = err && err.message ? err.message : 'Web push dispatch failed';

      if (statusCode === 404 || statusCode === 410) {
        await reminderDeliveryRepository.markFailed(delivery.id, {
          errorCode: `webpush/${statusCode}`,
          errorMessage,
          expectedAttempts,
        });
        await pushSubscriptionRepository.deleteByEndpoint(sub.endpoint);
        return { status: 'failed', channel: 'web', pruned: true };
      }

      if (delivery.attempts >= MAX_ATTEMPTS) {
        await reminderDeliveryRepository.markFailed(delivery.id, {
          errorCode: statusCode ? `webpush/${statusCode}` : 'webpush/error',
          errorMessage,
          expectedAttempts,
        });
        return { status: 'failed', channel: 'web', exhausted: true };
      }

      await reminderDeliveryRepository.scheduleRetry(
        delivery.id,
        computeNextRetryAt(delivery.attempts),
        {
          errorCode: statusCode ? `webpush/${statusCode}` : 'webpush/error',
          errorMessage,
          expectedAttempts,
        }
      );
      return { status: 'retry', channel: 'web' };
    }
  }

  if (delivery.channel === 'fcm') {
    const device = await deviceTokenRepository.findByIdAndUser({
      id: delivery.destinationId,
      userId: delivery.userId,
    });
    if (!device) {
      await reminderDeliveryRepository.markCancelled(delivery.id, {
        errorCode: 'destination/removed',
        errorMessage: 'FCM device token is no longer registered for this user',
        expectedAttempts,
      });
      return { status: 'cancelled', channel: 'fcm' };
    }

    if (!fcm.isConfigured()) {
      await reminderDeliveryRepository.deferUnconfigured(
        delivery.id,
        new Date(Date.now() + UNCONFIGURED_DEFER_MS),
        { expectedAttempts }
      );
      return { status: 'deferred', channel: 'fcm', unconfigured: true };
    }

    const fcmData = {
      reminderId: String(delivery.reminderId),
      deadlineId: String(delivery.deadlineId),
      kind: String(delivery.kind),
      route: '/notifications',
    };

    try {
      const result = await fcm.sendToToken({
        token: device.fcmToken,
        title: payload.title,
        body: payload.body,
        data: fcmData,
      });

      if (result.ok) {
        await reminderDeliveryRepository.markDelivered(delivery.id, { expectedAttempts });
        return { status: 'delivered', channel: 'fcm' };
      }

      if (result.unconfigured) {
        await reminderDeliveryRepository.deferUnconfigured(
          delivery.id,
          new Date(Date.now() + UNCONFIGURED_DEFER_MS),
          { expectedAttempts }
        );
        return { status: 'deferred', channel: 'fcm', unconfigured: true };
      }

      if (result.invalidToken) {
        await reminderDeliveryRepository.markFailed(delivery.id, {
          errorCode: result.errorCode,
          errorMessage: result.message,
          expectedAttempts,
        });
        await deviceTokenRepository.deleteByToken(device.fcmToken);
        return { status: 'failed', channel: 'fcm', pruned: true };
      }

      if (delivery.attempts >= MAX_ATTEMPTS) {
        await reminderDeliveryRepository.markFailed(delivery.id, {
          errorCode: result.errorCode,
          errorMessage: result.message,
          expectedAttempts,
        });
        return { status: 'failed', channel: 'fcm', exhausted: true };
      }

      await reminderDeliveryRepository.scheduleRetry(
        delivery.id,
        computeNextRetryAt(delivery.attempts),
        {
          errorCode: result.errorCode,
          errorMessage: result.message,
          expectedAttempts,
        }
      );
      return { status: 'retry', channel: 'fcm' };
    } catch (err) {
      const errorMessage = err && err.message ? err.message : 'FCM dispatch failed';
      if (delivery.attempts >= MAX_ATTEMPTS) {
        await reminderDeliveryRepository.markFailed(delivery.id, {
          errorCode: 'fcm/exception',
          errorMessage,
          expectedAttempts,
        });
        return { status: 'failed', channel: 'fcm', exhausted: true };
      }

      await reminderDeliveryRepository.scheduleRetry(
        delivery.id,
        computeNextRetryAt(delivery.attempts),
        {
          errorCode: 'fcm/exception',
          errorMessage,
          expectedAttempts,
        }
      );
      return { status: 'retry', channel: 'fcm' };
    }
  }

  await reminderDeliveryRepository.markFailed(delivery.id, {
    errorCode: 'delivery/unknown-channel',
    errorMessage: `Unsupported delivery channel: ${delivery.channel}`,
    expectedAttempts,
  });
  return { status: 'failed', channel: delivery.channel };
}

/**
 * Claims and processes due per-destination delivery rows independently.
 */
async function processDueDeliveries(
  limit = 50,
  { reminderId = null, leaseSeconds = reminderDeliveryRepository.DEFAULT_LEASE_SECONDS } = {}
) {
  const claimed = await reminderDeliveryRepository.claimDueDeliveries(limit, {
    reminderId,
    leaseSeconds,
  });

  let webDelivered = 0;
  let mobileDelivered = 0;
  let retried = 0;
  let failed = 0;
  let deferred = 0;
  let cancelled = 0;

  for (const delivery of claimed) {
    const outcome = await processDelivery(delivery);
    if (outcome.status === 'delivered') {
      if (outcome.channel === 'web') webDelivered++;
      if (outcome.channel === 'fcm') mobileDelivered++;
    } else if (outcome.status === 'retry') {
      retried++;
    } else if (outcome.status === 'failed') {
      failed++;
    } else if (outcome.status === 'deferred') {
      deferred++;
    } else if (outcome.status === 'cancelled') {
      cancelled++;
    }
  }

  return {
    claimedDeliveries: claimed.length,
    deliveredDevices: webDelivered + mobileDelivered,
    webDelivered,
    mobileDelivered,
    retried,
    failed,
    deferred,
    cancelled,
  };
}

/**
 * Fans out a claimed reminder and immediately processes its newly created
 * destination deliveries so callers get both in-app availability and immediate
 * first-attempt external dispatch.
 */
async function processClaimedReminder(claimedReminder) {
  const fanOut = await fanOutReminder(claimedReminder);
  if (fanOut.totalDestinations === 0) {
    return {
      success: true,
      noDestinations: true,
      deliveredDevices: 0,
      webDelivered: 0,
      mobileDelivered: 0,
      retried: 0,
      failed: 0,
      deferred: 0,
    };
  }

  const deliverySummary = await processDueDeliveries(100, {
    reminderId: claimedReminder.id,
  });

  return {
    success: true,
    ...deliverySummary,
    unconfigured: deliverySummary.deferred > 0 && deliverySummary.deliveredDevices === 0,
  };
}

/**
 * Runs one full worker execution cycle:
 * 1. Expire missed reminders outside grace window.
 * 2. Recover expired processing delivery leases from crashed workers.
 * 3. Claim due reminders and fan out per-destination delivery rows.
 * 4. Claim and dispatch due pending deliveries (new + retrying + recovered).
 */
async function runReminderTick() {
  const expiredCount = await expireMissedReminders();
  const leaseRecovery = await reminderDeliveryRepository.recoverExpiredProcessingClaims(
    MAX_ATTEMPTS
  );
  const claimedReminders = await claimDueReminders();

  for (const reminder of claimedReminders) {
    await fanOutReminder(reminder);
  }

  const deliverySummary = await processDueDeliveries();

  return {
    expiredCount,
    claimedCount: claimedReminders.length,
    sentCount: claimedReminders.length,
    leaseRecovery,
    ...deliverySummary,
  };
}

module.exports = {
  formatNotification,
  expireMissedReminders,
  claimDueReminders,
  fanOutReminder,
  processDelivery,
  processDueDeliveries,
  processClaimedReminder,
  runReminderTick,
  MAX_ATTEMPTS,
  GRACE_WINDOW_MINUTES,
};
