const request = require('supertest');
const app = require('../src/app');
const { query, close } = require('../src/config/db');
const { SESSION_COOKIE_NAME } = require('../src/middleware/auth');
const fcm = require('../src/config/fcm');
const { webpush } = require('../src/config/push');
const deviceTokenRepository = require('../src/repositories/deviceTokenRepository');
const pushSubscriptionRepository = require('../src/repositories/pushSubscriptionRepository');
const reminderDeliveryRepository = require('../src/repositories/reminderDeliveryRepository');
const reminderRepository = require('../src/repositories/reminderRepository');
const {
  claimDueReminders,
  expireMissedReminders,
  fanOutReminder,
  processDueDeliveries,
  processClaimedReminder,
  MAX_ATTEMPTS,
} = require('../src/jobs/reminderWorker');

describe('Stage M3.4a: Backend FCM, Device Token APIs & Per-Destination Reminder Delivery', () => {
  const ts = Date.now();
  const userA = { email: `m34_user_a_${ts}@college.edu`, password: 'Password123!' };
  const userB = { email: `m34_user_b_${ts}@college.edu`, password: 'Password123!' };

  let cookieA = null;
  let cookieB = null;
  let userAId = null;
  let userBId = null;
  let deadlineAId = null;

  beforeAll(async () => {
    const resA = await request(app).post('/auth/signup').send(userA);
    cookieA = resA.headers['set-cookie']
      .find((c) => c.startsWith(`${SESSION_COOKIE_NAME}=`))
      .split(';')[0];
    userAId = resA.body.user.id;

    const resB = await request(app).post('/auth/signup').send(userB);
    cookieB = resB.headers['set-cookie']
      .find((c) => c.startsWith(`${SESSION_COOKIE_NAME}=`))
      .split(';')[0];
    userBId = resB.body.user.id;

    const dlRes = await request(app)
      .post('/deadlines')
      .set('Cookie', [cookieA])
      .send({
        title: 'Operating Systems Assignment',
        subject: 'OS',
        dueAt: new Date(Date.now() + 48 * 60 * 60 * 1000).toISOString(),
        effortHours: 3.0,
      });
    deadlineAId = dlRes.body.deadline.id;
  });

  afterEach(() => {
    vi.restoreAllMocks();
    fcm._resetForTesting();
    delete process.env.FIREBASE_SERVICE_ACCOUNT_PATH;
    delete process.env.FIREBASE_SERVICE_ACCOUNT_JSON;
  });

  afterAll(async () => {
    await query('DELETE FROM users WHERE email IN ($1, $2);', [
      userA.email.toLowerCase(),
      userB.email.toLowerCase(),
    ]);
    await close();
  });

  describe('1. Migration 010 Schema, Constraints & Indexes', () => {
    it('verifies reminder_deliveries table, unique constraint, and required indexes exist', async () => {
      const { rows: ledger } = await query(
        `SELECT name FROM schema_migrations WHERE name = '010_create_reminder_deliveries.sql';`
      );
      expect(ledger).toHaveLength(1);

      const { rows: indexes } = await query(
        `SELECT indexname FROM pg_indexes WHERE tablename = 'reminder_deliveries';`
      );
      const indexNames = indexes.map((r) => r.indexname);
      expect(indexNames).toEqual(
        expect.arrayContaining([
          'uq_reminder_deliveries_destination',
          'idx_reminder_deliveries_due_pending',
          'idx_reminder_deliveries_expired_lease',
          'idx_reminder_deliveries_reminder_id',
          'idx_reminder_deliveries_destination',
        ])
      );

      // Verify raw token/endpoint columns do NOT exist in reminder_deliveries
      const { rows: cols } = await query(
        `SELECT column_name FROM information_schema.columns WHERE table_name = 'reminder_deliveries';`
      );
      const colNames = cols.map((c) => c.column_name);
      expect(colNames).not.toContain('fcm_token');
      expect(colNames).not.toContain('endpoint');
      expect(colNames).toEqual(
        expect.arrayContaining([
          'id',
          'reminder_id',
          'channel',
          'destination_id',
          'status',
          'attempts',
          'next_attempt_at',
          'lease_expires_at',
          'delivered_at',
        ])
      );
    });
  });

  describe('2. Firebase Admin configuration (fcm.js)', () => {
    it('returns unconfigured status without crashing when credentials are absent', async () => {
      delete process.env.FIREBASE_SERVICE_ACCOUNT_PATH;
      delete process.env.FIREBASE_SERVICE_ACCOUNT_JSON;
      fcm._resetForTesting();

      expect(fcm.isConfigured()).toBe(false);
      const result = await fcm.sendToToken({
        token: 'tok-unconfigured',
        title: 'Test',
        body: 'Body',
      });
      expect(result.ok).toBe(false);
      expect(result.unconfigured).toBe(true);
      expect(result.invalidToken).toBe(false);
    });

    it('initializes lazily without duplicate apps, stringifies data, and classifies errors', async () => {
      const sendMock = vi.fn().mockResolvedValueOnce('projects/test/messages/123');
      const initializeAppMock = vi.fn(() => ({ name: '[DEFAULT]' }));
      const certMock = vi.fn((sa) => sa);
      const getMessagingMock = vi.fn(() => ({ send: sendMock }));
      const mockSdk = {
        getApps: vi.fn(() => []),
        getApp: vi.fn(() => ({ name: '[DEFAULT]' })),
        initializeApp: initializeAppMock,
        cert: certMock,
        getMessaging: getMessagingMock,
      };

      process.env.FIREBASE_SERVICE_ACCOUNT_JSON = JSON.stringify({
        project_id: 'kheyal-test-project',
        private_key: '-----BEGIN PRIVATE KEY-----\nTEST\n-----END PRIVATE KEY-----\n',
        client_email: 'test@kheyal-test-project.iam.gserviceaccount.com',
      });
      fcm._setAdminForTesting(mockSdk);

      expect(fcm.isConfigured()).toBe(true);
      expect(fcm.isConfigured()).toBe(true);
      expect(initializeAppMock).toHaveBeenCalledTimes(1);
      expect(certMock).toHaveBeenCalledTimes(1);

      const okRes = await fcm.sendToToken({
        token: 'tok-valid-1',
        title: 'Due in 6 hours',
        body: 'Start now',
        data: { reminderId: 'rem-1', deadlineId: 'dl-1', attempt: 1 },
      });
      expect(okRes).toMatchObject({ ok: true, unconfigured: false, invalidToken: false });
      expect(getMessagingMock).toHaveBeenCalledWith({ name: '[DEFAULT]' });
      expect(sendMock).toHaveBeenCalledWith(
        expect.objectContaining({
          token: 'tok-valid-1',
          notification: { title: 'Due in 6 hours', body: 'Start now' },
          data: { reminderId: 'rem-1', deadlineId: 'dl-1', attempt: '1' },
          android: {
            priority: 'high',
            notification: { channelId: 'kheyal_reminders' },
          },
        })
      );

      sendMock.mockRejectedValueOnce(
        Object.assign(new Error('Service unavailable'), { code: 'messaging/server-unavailable' })
      );
      const transientRes = await fcm.sendToToken({
        token: 'tok-valid-1',
        title: 'Retry',
        body: 'Transient',
      });
      expect(transientRes.ok).toBe(false);
      expect(transientRes.invalidToken).toBe(false);

      sendMock.mockRejectedValueOnce(
        Object.assign(new Error('Not registered'), {
          code: 'messaging/registration-token-not-registered',
        })
      );
      const invalidRes = await fcm.sendToToken({
        token: 'tok-dead-1',
        title: 'Dead',
        body: 'Dead',
      });
      expect(invalidRes.ok).toBe(false);
      expect(invalidRes.invalidToken).toBe(true);
      expect(fcm.isInvalidTokenError('messaging/invalid-registration-token')).toBe(true);
    });

    it('M34C-C-01: aligns with installed firebase-admin v14 modular exports and reuses existing app', () => {
      const firebaseApp = require('firebase-admin/app');
      const firebaseMessaging = require('firebase-admin/messaging');

      expect(typeof firebaseApp.initializeApp).toBe('function');
      expect(typeof firebaseApp.getApps).toBe('function');
      expect(typeof firebaseApp.getApp).toBe('function');
      expect(typeof firebaseApp.cert).toBe('function');
      expect(typeof firebaseMessaging.getMessaging).toBe('function');

      const existingApp = { name: '[DEFAULT]' };
      const initializeAppMock = vi.fn();
      const getAppMock = vi.fn(() => existingApp);
      fcm._setAdminForTesting({
        getApps: vi.fn(() => [existingApp]),
        getApp: getAppMock,
        initializeApp: initializeAppMock,
        cert: vi.fn(),
        getMessaging: vi.fn(),
      });

      process.env.FIREBASE_SERVICE_ACCOUNT_JSON = JSON.stringify({
        project_id: 'kheyal-test-project',
        private_key: '-----BEGIN PRIVATE KEY-----\nTEST\n-----END PRIVATE KEY-----\n',
        client_email: 'test@kheyal-test-project.iam.gserviceaccount.com',
      });

      expect(fcm.isConfigured()).toBe(true);
      expect(getAppMock).toHaveBeenCalledTimes(1);
      expect(initializeAppMock).not.toHaveBeenCalled();
    });
  });

  describe('3. Device Token Repository & APIs (/push/devices, /push/test)', () => {
    const sharedDeviceToken = `fcm_shared_device_${ts}`;
    const apiTokenA = `fcm_api_token_a_${ts}`;
    const apiTokenB = `fcm_api_token_b_${ts}`;

    afterEach(async () => {
      await query('DELETE FROM device_push_tokens WHERE user_id IN ($1, $2);', [userAId, userBId]);
      await query('DELETE FROM push_subscriptions WHERE user_id IN ($1, $2);', [userAId, userBId]);
    });

    it('supports registration, upsert, account reassignment, ownership unregister, and idempotent cleanup', async () => {
      const created = await deviceTokenRepository.upsertToken({
        userId: userAId,
        platform: 'android',
        fcmToken: sharedDeviceToken,
        deviceName: 'Vivo V2428',
      });
      expect(created.userId).toBe(userAId);
      expect(created).not.toHaveProperty('fcmToken');

      const reassigned = await deviceTokenRepository.upsertToken({
        userId: userBId,
        platform: 'android',
        fcmToken: sharedDeviceToken,
        deviceName: 'Vivo V2428',
      });
      expect(reassigned.id).toBe(created.id);
      expect(reassigned.userId).toBe(userBId);
      expect(await deviceTokenRepository.findByUserId(userAId)).toHaveLength(0);
      expect(await deviceTokenRepository.findByUserId(userBId)).toHaveLength(1);

      // Delayed User A unregister must NOT delete Account B's token
      expect(
        await deviceTokenRepository.deleteTokenForUser({
          userId: userAId,
          fcmToken: sharedDeviceToken,
        })
      ).toBeNull();
      expect(await deviceTokenRepository.findByUserId(userBId)).toHaveLength(1);

      // User B unregisters idempotently
      expect(
        await deviceTokenRepository.deleteTokenForUser({
          userId: userBId,
          fcmToken: sharedDeviceToken,
        })
      ).not.toBeNull();
      expect(
        await deviceTokenRepository.deleteTokenForUser({
          userId: userBId,
          fcmToken: sharedDeviceToken,
        })
      ).toBeNull();
    });

    it('enforces auth, validation, ownership, safe status, and isolated /push/test delivery', async () => {
      expect((await request(app).get('/push/devices')).status).toBe(401);
      expect(
        (
          await request(app)
            .post('/push/devices')
            .set('Cookie', [cookieA])
            .send({ platform: 'windows', fcmToken: apiTokenA })
        ).status
      ).toBe(400);

      const regRes = await request(app)
        .post('/push/devices')
        .set('Cookie', [cookieA])
        .send({ userId: userBId, platform: 'android', fcmToken: apiTokenA, deviceName: 'Vivo' });
      expect(regRes.status).toBe(201);
      expect(JSON.stringify(regRes.body)).not.toContain(apiTokenA);

      const statusRes = await request(app).get('/push/devices').set('Cookie', [cookieA]);
      expect(statusRes.status).toBe(200);
      expect(statusRes.body).toEqual({ configured: false, count: 1 });

      // Cross-user unregister blocked
      const crossDel = await request(app)
        .delete('/push/devices')
        .set('Cookie', [cookieB])
        .send({ fcmToken: apiTokenA });
      expect(crossDel.status).toBe(200);
      expect(crossDel.body.removed).toBe(false);

      // POST /push/test isolates web and FCM failures
      await pushSubscriptionRepository.upsert({
        userId: userAId,
        endpoint: `https://push.example.com/m34_test_${ts}`,
        p256dh: 'key_p256',
        auth: 'key_auth',
      });
      await deviceTokenRepository.upsertToken({
        userId: userAId,
        platform: 'android',
        fcmToken: apiTokenB,
      });

      vi.spyOn(webpush, 'sendNotification').mockRejectedValueOnce(new Error('Web timeout'));
      vi.spyOn(fcm, 'isConfigured').mockReturnValue(true);
      vi.spyOn(fcm, 'sendToToken').mockResolvedValue({
        ok: true,
        unconfigured: false,
        invalidToken: false,
        messageId: 'm1',
      });

      const testRes = await request(app).post('/push/test').set('Cookie', [cookieA]);
      expect(testRes.status).toBe(200);
      expect(testRes.body.web).toEqual({ attempted: 1, delivered: 0 });
      expect(testRes.body.mobile.delivered).toBe(2);
      expect(JSON.stringify(testRes.body)).not.toContain(apiTokenB);
    });
  });

  describe('4. Per-Destination Fan-Out, Independent Retries, Leases & Notification Centre Visibility', () => {
    async function insertClaimedReminder(kind = '6h') {
      const { rows } = await query(
        `INSERT INTO reminders (deadline_id, kind, send_at, status, attempts)
         VALUES ($1, $2, NOW() - INTERVAL '1 minute', 'processing', 1)
         RETURNING id, deadline_id, kind, send_at, attempts;`,
        [deadlineAId, kind]
      );
      return {
        ...rows[0],
        user_id: userAId,
        title: 'Operating Systems Assignment',
        subject: 'OS',
        due_at: new Date(Date.now() + 6 * 60 * 60 * 1000).toISOString(),
        effort_hours: 3.0,
        has_due_time: true,
      };
    }

    afterEach(async () => {
      await query('DELETE FROM device_push_tokens WHERE user_id IN ($1, $2);', [userAId, userBId]);
      await query('DELETE FROM push_subscriptions WHERE user_id IN ($1, $2);', [userAId, userBId]);
      await query('DELETE FROM reminders WHERE deadline_id = $1;', [deadlineAId]);
    });

    it('creates one delivery per destination idempotently (repeated fan-out never duplicates)', async () => {
      await pushSubscriptionRepository.upsert({
        userId: userAId,
        endpoint: `https://push.example.com/fanout_1_${ts}`,
        p256dh: 'p1',
        auth: 'a1',
      });
      await deviceTokenRepository.upsertToken({
        userId: userAId,
        platform: 'android',
        fcmToken: `fcm_fanout_1_${ts}`,
      });

      const claimed = await insertClaimedReminder('48h');
      const first = await fanOutReminder(claimed);
      const second = await fanOutReminder(claimed);

      expect(first.createdDeliveriesCount).toBe(2);
      expect(second.createdDeliveriesCount).toBe(0);
      const deliveries = await reminderDeliveryRepository.findByReminderId(claimed.id);
      expect(deliveries).toHaveLength(2);
      expect(deliveries.map((d) => d.channel).sort()).toEqual(['fcm', 'web']);
    });

    it('retries ONLY failed destinations across web A/B and FCM A/B without re-sending succeeded destinations', async () => {
      const webA = await pushSubscriptionRepository.upsert({
        userId: userAId,
        endpoint: `https://push.example.com/web_a_${ts}`,
        p256dh: 'pa',
        auth: 'aa',
      });
      const webB = await pushSubscriptionRepository.upsert({
        userId: userAId,
        endpoint: `https://push.example.com/web_b_${ts}`,
        p256dh: 'pb',
        auth: 'ab',
      });
      const fcmA = await deviceTokenRepository.upsertToken({
        userId: userAId,
        platform: 'android',
        fcmToken: `fcm_a_${ts}`,
      });
      const fcmB = await deviceTokenRepository.upsertToken({
        userId: userAId,
        platform: 'ios',
        fcmToken: `fcm_b_${ts}`,
      });

      // Attempt 1: Web A succeeds, Web B fails transiently; FCM A succeeds, FCM B fails transiently
      const webSpy = vi.spyOn(webpush, 'sendNotification').mockImplementation(async (sub) => {
        if (sub.endpoint.includes('web_b')) {
          throw new Error('Web B temporary network error');
        }
        return { statusCode: 201 };
      });
      vi.spyOn(fcm, 'isConfigured').mockReturnValue(true);
      const fcmSpy = vi.spyOn(fcm, 'sendToToken').mockImplementation(async ({ token }) => {
        if (token.includes('fcm_b')) {
          return {
            ok: false,
            unconfigured: false,
            invalidToken: false,
            errorCode: 'messaging/server-unavailable',
            message: 'FCM B temporary 503',
          };
        }
        return { ok: true, unconfigured: false, invalidToken: false, messageId: 'ok-1' };
      });

      const claimed = await insertClaimedReminder('6h');
      const firstRun = await processClaimedReminder(claimed);
      expect(firstRun.webDelivered).toBe(1);
      expect(firstRun.mobileDelivered).toBe(1);
      expect(firstRun.retried).toBe(2);

      // Make the two retrying deliveries immediately due
      await query(
        `UPDATE reminder_deliveries SET next_attempt_at = NOW() - INTERVAL '1 second' WHERE reminder_id = $1 AND status = 'pending';`,
        [claimed.id]
      );

      // Attempt 2: Web B now succeeds, FCM B fails again
      webSpy.mockClear();
      fcmSpy.mockClear();
      webSpy.mockResolvedValue({ statusCode: 201 });
      fcmSpy.mockResolvedValue({
        ok: false,
        unconfigured: false,
        invalidToken: false,
        errorCode: 'messaging/server-unavailable',
        message: 'FCM B still 503',
      });

      const secondRun = await processDueDeliveries(20, { reminderId: claimed.id });
      expect(secondRun.webDelivered).toBe(1);
      expect(secondRun.retried).toBe(1);
      // Web A and FCM A were NEVER retried!
      expect(webSpy).toHaveBeenCalledTimes(1);
      expect(fcmSpy).toHaveBeenCalledTimes(1);

      // Attempt 3: FCM B exhausts MAX_ATTEMPTS = 3 and transitions to failed (token retained!)
      await query(
        `UPDATE reminder_deliveries SET next_attempt_at = NOW() - INTERVAL '1 second' WHERE reminder_id = $1 AND status = 'pending';`,
        [claimed.id]
      );
      const thirdRun = await processDueDeliveries(20, { reminderId: claimed.id });
      expect(thirdRun.failed).toBe(1);

      const finalRows = await reminderDeliveryRepository.findByReminderId(claimed.id);
      const byDest = Object.fromEntries(finalRows.map((r) => [r.destinationId, r]));
      expect(byDest[webA.id]).toMatchObject({ status: 'delivered', attempts: 1 });
      expect(byDest[webB.id]).toMatchObject({ status: 'delivered', attempts: 2 });
      expect(byDest[fcmA.id]).toMatchObject({ status: 'delivered', attempts: 1 });
      expect(byDest[fcmB.id]).toMatchObject({ status: 'failed', attempts: MAX_ATTEMPTS });

      // Transient FCM failure never pruned FCM B token
      expect(await deviceTokenRepository.findByUserId(userAId)).toHaveLength(2);
    });

    it('prunes permanent invalid web (410) and FCM tokens while isolating channels', async () => {
      await pushSubscriptionRepository.upsert({
        userId: userAId,
        endpoint: `https://push.example.com/gone_410_${ts}`,
        p256dh: 'p',
        auth: 'a',
      });
      await deviceTokenRepository.upsertToken({
        userId: userAId,
        platform: 'android',
        fcmToken: `fcm_unreg_${ts}`,
      });

      vi.spyOn(webpush, 'sendNotification').mockRejectedValueOnce(
        Object.assign(new Error('Gone'), { statusCode: 410 })
      );
      vi.spyOn(fcm, 'isConfigured').mockReturnValue(true);
      vi.spyOn(fcm, 'sendToToken').mockResolvedValueOnce({
        ok: false,
        unconfigured: false,
        invalidToken: true,
        errorCode: 'messaging/registration-token-not-registered',
        message: 'Unregistered',
      });

      const claimed = await insertClaimedReminder('24h');
      const res = await processClaimedReminder(claimed);
      expect(res.failed).toBe(2);
      expect(await pushSubscriptionRepository.findByUserId(userAId)).toHaveLength(0);
      expect(await deviceTokenRepository.findByUserId(userAId)).toHaveLength(0);
    });

    it('defers FCM without burning retries when Firebase is unconfigured and keeps Notification Centre visible', async () => {
      await deviceTokenRepository.upsertToken({
        userId: userAId,
        platform: 'android',
        fcmToken: `fcm_defer_${ts}`,
      });

      vi.spyOn(fcm, 'isConfigured').mockReturnValue(false);
      const claimed = await insertClaimedReminder('6h');
      const res = await processClaimedReminder(claimed);
      expect(res.deferred).toBe(1);
      expect(res.deliveredDevices).toBe(0);

      // Delivery stays pending with attempts = 0 (not exhausted) and token retained
      const deliveries = await reminderDeliveryRepository.findByReminderId(claimed.id);
      expect(deliveries).toHaveLength(1);
      expect(deliveries[0].status).toBe('pending');
      expect(deliveries[0].attempts).toBe(0);
      expect(deliveries[0].lastErrorCode).toBe('fcm/not-configured');
      expect(await deviceTokenRepository.findByUserId(userAId)).toHaveLength(1);

      // Parent reminder IS visible in M3.3 Notification Centre (GET /reminders)
      const feedRes = await request(app).get('/reminders').set('Cookie', [cookieA]);
      expect(feedRes.status).toBe(200);
      expect(feedRes.body.reminders.some((r) => r.id === claimed.id)).toBe(true);

      // When Firebase becomes configured and next_attempt_at is due, deferred delivery resumes!
      await query(
        `UPDATE reminder_deliveries SET next_attempt_at = NOW() - INTERVAL '1 second' WHERE id = $1;`,
        [deliveries[0].id]
      );
      vi.spyOn(fcm, 'isConfigured').mockReturnValue(true);
      vi.spyOn(fcm, 'sendToToken').mockResolvedValueOnce({
        ok: true,
        unconfigured: false,
        invalidToken: false,
        messageId: 'resumed-1',
      });
      const resumed = await processDueDeliveries(10, { reminderId: claimed.id });
      expect(resumed.mobileDelivered).toBe(1);
    });

    it('keeps Notification Centre visible with zero artificial deliveries when user has no destinations', async () => {
      const claimed = await insertClaimedReminder('48h');
      const res = await processClaimedReminder(claimed);
      expect(res.noDestinations).toBe(true);
      expect(res.deliveredDevices).toBe(0);
      expect(await reminderDeliveryRepository.findByReminderId(claimed.id)).toHaveLength(0);

      const feedRes = await request(app).get('/reminders').set('Cookie', [cookieA]);
      expect(feedRes.status).toBe(200);
      expect(feedRes.body.reminders.some((r) => r.id === claimed.id)).toBe(true);
    });

    it('prevents concurrent workers from claiming the same delivery and recovers expired leases safely', async () => {
      await deviceTokenRepository.upsertToken({
        userId: userAId,
        platform: 'android',
        fcmToken: `fcm_lease_${ts}`,
      });
      const claimed = await insertClaimedReminder('24h');
      await fanOutReminder(claimed);

      // Concurrent workers cannot double-claim the same pending delivery
      const [claim1, claim2] = await Promise.all([
        reminderDeliveryRepository.claimDueDeliveries(10, { reminderId: claimed.id }),
        reminderDeliveryRepository.claimDueDeliveries(10, { reminderId: claimed.id }),
      ]);
      expect(claim1.length + claim2.length).toBe(1);
      const deliveryId = [...claim1, ...claim2][0].id;

      // Active lease is NOT stolen prematurely
      const activeRecovery = await reminderDeliveryRepository.recoverExpiredProcessingClaims(
        MAX_ATTEMPTS
      );
      expect(activeRecovery.requeuedCount).toBe(0);

      // Simulate crashed worker whose lease expired
      await query(
        `UPDATE reminder_deliveries SET lease_expires_at = NOW() - INTERVAL '10 seconds' WHERE id = $1;`,
        [deliveryId]
      );
      const recovered = await reminderDeliveryRepository.recoverExpiredProcessingClaims(
        MAX_ATTEMPTS
      );
      expect(recovered.requeuedCount).toBe(1);

      const after = await reminderDeliveryRepository.findByReminderId(claimed.id);
      expect(after[0].status).toBe('pending');
      expect(after[0].leaseExpiresAt).toBeNull();
    });

    it('cancels pending deliveries on reminder cancellation, destination deletion, and Account A->B reassignment', async () => {
      const tokenStr = `fcm_reassign_cancel_${ts}`;
      await deviceTokenRepository.upsertToken({
        userId: userAId,
        platform: 'android',
        fcmToken: tokenStr,
      });
      const claimed1 = await insertClaimedReminder('6h');
      await fanOutReminder(claimed1);

      // Reassigning device from User A -> User B cancels User A's pending delivery
      await deviceTokenRepository.upsertToken({
        userId: userBId,
        platform: 'android',
        fcmToken: tokenStr,
      });
      const afterReassign = await reminderDeliveryRepository.findByReminderId(claimed1.id);
      expect(afterReassign[0].status).toBe('cancelled');

      // Reminder cancellation cancels pending deliveries
      await deviceTokenRepository.upsertToken({
        userId: userAId,
        platform: 'android',
        fcmToken: `fcm_rem_cancel_${ts}`,
      });
      const claimed2 = await insertClaimedReminder('48h');
      await fanOutReminder(claimed2);
      await reminderRepository.cancelPendingByDeadlineId(deadlineAId);
      const afterCancel = await reminderDeliveryRepository.findByReminderId(claimed2.id);
      expect(afterCancel[0].status).toBe('cancelled');
    });

    it('preserves atomic reminder claim and 15-minute grace window', async () => {
      const { rows: oldRows } = await query(
        `INSERT INTO reminders (deadline_id, kind, send_at, status)
         VALUES ($1, '48h', NOW() - INTERVAL '30 minutes', 'pending') RETURNING id;`,
        [deadlineAId]
      );
      const { rows: dueRows } = await query(
        `INSERT INTO reminders (deadline_id, kind, send_at, status)
         VALUES ($1, '24h', NOW() - INTERVAL '2 minutes', 'pending') RETURNING id;`,
        [deadlineAId]
      );

      await expireMissedReminders(15);
      expect(
        (await query('SELECT status FROM reminders WHERE id = $1;', [oldRows[0].id])).rows[0].status
      ).toBe('skipped');

      const [c1, c2] = await Promise.all([claimDueReminders(10, 15), claimDueReminders(10, 15)]);
      expect([...c1, ...c2].filter((r) => r.id === dueRows[0].id)).toHaveLength(1);
    });
  });

  describe('5. Audit Remediation Regression Tests (M34-M-01, M34-M-02, M34-L-01, M34-L-02)', () => {
    const db = require('../src/config/db');

    async function insertReminderRow(status = 'processing', kind = '6h') {
      const { rows } = await query(
        `INSERT INTO reminders (deadline_id, kind, send_at, status, attempts)
         VALUES ($1, $2, NOW() - INTERVAL '1 minute', $3, 1)
         RETURNING id, deadline_id, kind, send_at, attempts;`,
        [deadlineAId, kind, status]
      );
      return {
        ...rows[0],
        user_id: userAId,
        title: 'Operating Systems Assignment',
        subject: 'OS',
        due_at: new Date(Date.now() + 6 * 60 * 60 * 1000).toISOString(),
        effort_hours: 3.0,
        has_due_time: true,
      };
    }

    afterEach(async () => {
      await query('DELETE FROM device_push_tokens WHERE user_id IN ($1, $2);', [userAId, userBId]);
      await query('DELETE FROM push_subscriptions WHERE user_id IN ($1, $2);', [userAId, userBId]);
      await query('DELETE FROM reminders WHERE deadline_id = $1;', [deadlineAId]);
    });

    it('M34-M-01: fanOutReminder rolls back completely on delivery insert failure or parent update failure', async () => {
      await deviceTokenRepository.upsertToken({
        userId: userAId,
        platform: 'android',
        fcmToken: `fcm_m01_${ts}`,
      });

      // Case A: failure during createPendingDeliveries -> parent stays processing, 0 deliveries
      const remA = await insertReminderRow('processing', '6h');
      vi.spyOn(reminderDeliveryRepository, 'createPendingDeliveries').mockRejectedValueOnce(
        new Error('Simulated delivery insert failure')
      );
      await expect(fanOutReminder(remA)).rejects.toThrow('Simulated delivery insert failure');
      expect(await reminderDeliveryRepository.findByReminderId(remA.id)).toHaveLength(0);
      expect(
        (await query('SELECT status FROM reminders WHERE id = $1;', [remA.id])).rows[0].status
      ).toBe('processing');

      // Case B: failure during parent UPDATE reminders -> inserted delivery row is rolled back!
      const remB = await insertReminderRow('processing', '24h');
      const realConnect = db.pool.connect.bind(db.pool);
      vi.spyOn(db.pool, 'connect').mockImplementationOnce(async () => {
        const realClient = await realConnect();
        const origQuery = realClient.query.bind(realClient);
        realClient.query = (...args) => {
          if (typeof args[0] === 'string' && args[0].includes('UPDATE reminders SET status')) {
            realClient.query = origQuery;
            return Promise.reject(new Error('Simulated parent update failure'));
          }
          return origQuery(...args);
        };
        return realClient;
      });

      await expect(fanOutReminder(remB)).rejects.toThrow('Simulated parent update failure');
      expect(await reminderDeliveryRepository.findByReminderId(remB.id)).toHaveLength(0);
      expect(
        (await query('SELECT status FROM reminders WHERE id = $1;', [remB.id])).rows[0].status
      ).toBe('processing');

      // Case C: concurrent fanOutReminder calls produce zero duplicates and commit cleanly
      const remC = await insertReminderRow('processing', '48h');
      await Promise.all([fanOutReminder(remC), fanOutReminder(remC)]);
      expect(await reminderDeliveryRepository.findByReminderId(remC.id)).toHaveLength(1);
      expect(
        (await query('SELECT status FROM reminders WHERE id = $1;', [remC.id])).rows[0].status
      ).toBe('sent');
    });

    it('M34-M-02: failure in delivery cancellation rolls back destination reassignment and deletion', async () => {
      const tok = `fcm_m02_tx_${ts}`;
      const devA = await deviceTokenRepository.upsertToken({
        userId: userAId,
        platform: 'android',
        fcmToken: tok,
      });

      // Failure during reassignment cancellation rolls back user_id change (stays User A!)
      vi.spyOn(reminderDeliveryRepository, 'cancelDeliveriesForDestination').mockRejectedValueOnce(
        new Error('Simulated cancellation failure on reassign')
      );
      await expect(
        deviceTokenRepository.upsertToken({
          userId: userBId,
          platform: 'android',
          fcmToken: tok,
        })
      ).rejects.toThrow('Simulated cancellation failure on reassign');

      const ownerAfterRollback = (
        await query('SELECT user_id FROM device_push_tokens WHERE id = $1;', [devA.id])
      ).rows[0].user_id;
      expect(ownerAfterRollback).toBe(userAId);

      // Failure during deleteTokenForUser cancellation rolls back token deletion
      vi.spyOn(reminderDeliveryRepository, 'cancelDeliveriesForDestination').mockRejectedValueOnce(
        new Error('Simulated cancellation failure on delete')
      );
      await expect(
        deviceTokenRepository.deleteTokenForUser({ userId: userAId, fcmToken: tok })
      ).rejects.toThrow('Simulated cancellation failure on delete');
      expect(await deviceTokenRepository.countByUserId(userAId)).toBe(1);
    });

    it('M34-L-01: stale worker after lease expiry cannot overwrite delivered or newer processing claim', async () => {
      await deviceTokenRepository.upsertToken({
        userId: userAId,
        platform: 'android',
        fcmToken: `fcm_l01_${ts}`,
      });
      const rem = await insertReminderRow('processing', '6h');
      await fanOutReminder(rem);

      // Worker 1 claims delivery (attempts = 1)
      const [claim1] = await reminderDeliveryRepository.claimDueDeliveries(5, {
        reminderId: rem.id,
      });
      expect(claim1.attempts).toBe(1);

      // Worker 1 stalls; lease expires and is recovered
      await query(
        `UPDATE reminder_deliveries SET lease_expires_at = NOW() - INTERVAL '10 seconds' WHERE id = $1;`,
        [claim1.id]
      );
      await reminderDeliveryRepository.recoverExpiredProcessingClaims(MAX_ATTEMPTS);

      // Worker 2 reclaims (attempts = 2)
      const [claim2] = await reminderDeliveryRepository.claimDueDeliveries(5, {
        reminderId: rem.id,
      });
      expect(claim2.attempts).toBe(2);

      // While Worker 2 is processing (attempts = 2), Worker 1's stale transitions (attempts = 1) are fenced out!
      expect(
        await reminderDeliveryRepository.scheduleRetry(claim1.id, new Date(Date.now() + 60000), {
          errorCode: 'stale',
          expectedAttempts: claim1.attempts,
        })
      ).toBeNull();
      expect(
        await reminderDeliveryRepository.markCancelled(claim1.id, {
          errorCode: 'stale',
          expectedAttempts: claim1.attempts,
        })
      ).toBeNull();

      // Worker 2 delivers successfully
      const delivered = await reminderDeliveryRepository.markDelivered(claim2.id, {
        expectedAttempts: claim2.attempts,
      });
      expect(delivered.status).toBe('delivered');

      // Worker 1 now reports failure / retry / deferUnconfigured -> ALL fenced out; row stays delivered!
      expect(
        await reminderDeliveryRepository.scheduleRetry(claim1.id, new Date(Date.now() + 60000), {
          errorCode: 'stale-retry',
          expectedAttempts: claim1.attempts,
        })
      ).toBeNull();
      expect(
        await reminderDeliveryRepository.markFailed(claim1.id, {
          errorCode: 'stale-fail',
          expectedAttempts: claim1.attempts,
        })
      ).toBeNull();
      expect(
        await reminderDeliveryRepository.deferUnconfigured(
          claim1.id,
          new Date(Date.now() + 60000),
          { expectedAttempts: claim1.attempts }
        )
      ).toBeNull();

      const finalRow = (await reminderDeliveryRepository.findByReminderId(rem.id))[0];
      expect(finalRow.status).toBe('delivered');
      expect(finalRow.attempts).toBe(2);
    });

    it('M34-L-02: preference reschedule cancels only deliveries of cancelled reminders, preserving sent retries and delivered rows', async () => {
      const dev = await deviceTokenRepository.upsertToken({
        userId: userAId,
        platform: 'android',
        fcmToken: `fcm_l02_${ts}`,
      });

      // 1. Already-sent reminder with a pending FCM retry delivery
      const sentRem = await insertReminderRow('sent', '48h');
      const [sentPendingDelivery] = await reminderDeliveryRepository.createPendingDeliveries(
        sentRem.id,
        [{ channel: 'fcm', destinationId: dev.id }]
      );

      // 2. Two pending reminders with pending deliveries
      const pendingRem1 = await insertReminderRow('pending', '24h');
      const pendingRem2 = await insertReminderRow('pending', '6h');
      const [pDel1] = await reminderDeliveryRepository.createPendingDeliveries(pendingRem1.id, [
        { channel: 'fcm', destinationId: dev.id },
      ]);
      const [pDel2] = await reminderDeliveryRepository.createPendingDeliveries(pendingRem2.id, [
        { channel: 'fcm', destinationId: dev.id },
      ]);

      // Empty array is a safe no-op
      expect(await reminderDeliveryRepository.cancelDeliveriesForReminderIds([])).toEqual([]);

      // Run cancelPendingByDeadlineIds inside a transaction (as preferencesService does)
      const client = await db.getClient();
      try {
        await client.query('BEGIN;');
        await reminderRepository.cancelPendingByDeadlineIds([deadlineAId], client);
        await client.query('COMMIT;');
      } finally {
        client.release();
      }

      const sentCheck = (await reminderDeliveryRepository.findByReminderId(sentRem.id))[0];
      const p1Check = (await reminderDeliveryRepository.findByReminderId(pendingRem1.id))[0];
      const p2Check = (await reminderDeliveryRepository.findByReminderId(pendingRem2.id))[0];

      // Already-sent reminder's pending FCM retry MUST remain pending!
      expect(sentCheck.id).toBe(sentPendingDelivery.id);
      expect(sentCheck.status).toBe('pending');
      // Only the two cancelled pending reminders had their deliveries cancelled
      expect(p1Check.id).toBe(pDel1.id);
      expect(p1Check.status).toBe('cancelled');
      expect(p2Check.id).toBe(pDel2.id);
      expect(p2Check.status).toBe('cancelled');
    });
  });
});
