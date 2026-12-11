const request = require('supertest');
const app = require('../src/app');
const { query, close } = require('../src/config/db');
const { SESSION_COOKIE_NAME } = require('../src/middleware/auth');
const {
  applyQuietHours,
  calculateReminders,
} = require('../src/services/reminderScheduleService');
const { claimDueReminders } = require('../src/jobs/reminderWorker');
const { getZonedWallClockParts, zonedWallClockToUtc } = require('../src/services/parsingService');

describe('Milestone M3.1: Preferences, Dynamic Buffer, Reminders Feed & DST-Safe Quiet Hours', () => {
  const ts = Date.now();
  const userA = {
    email: `m31_user_a_${ts}@college.edu`,
    password: 'Password123!',
    displayName: 'Aarav Sharma',
    timezone: 'Asia/Kolkata',
  };
  const userB = {
    email: `m31_user_b_${ts}@college.edu`,
    password: 'Password123!',
    displayName: 'Meera Nair',
    timezone: 'America/New_York',
  };

  let cookieA = null;
  let cookieB = null;
  let userAId = null;
  let userBId = null;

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
  });

  afterAll(async () => {
    await query('DELETE FROM users WHERE email IN ($1, $2);', [
      userA.email.toLowerCase(),
      userB.email.toLowerCase(),
    ]);
    await close();
  });

  describe('1. Preferences API (/me/preferences & /auth/me)', () => {
    it('rejects unauthenticated GET and PATCH requests with 401', async () => {
      const getRes = await request(app).get('/me/preferences');
      expect(getRes.status).toBe(401);

      const patchRes = await request(app)
        .patch('/me/preferences')
        .send({ startByBufferHours: 3 });
      expect(patchRes.status).toBe(401);
    });

    it('returns default preferences for authenticated user', async () => {
      const res = await request(app).get('/me/preferences').set('Cookie', [cookieA]);
      expect(res.status).toBe(200);
      expect(res.body).toEqual({
        displayName: 'Aarav Sharma',
        email: userA.email.toLowerCase(),
        timezone: 'Asia/Kolkata',
        startByBufferHours: 2,
        quietHoursStart: '23:00',
        quietHoursEnd: '07:00',
        onboardingCompleted: false,
      });
    });

    it('supports partial PATCH updates while preserving omitted fields and reflects displayName in /auth/me', async () => {
      const patchRes = await request(app)
        .patch('/me/preferences')
        .set('Cookie', [cookieA])
        .send({
          displayName: 'Aarav K.',
          startByBufferHours: 3.5,
          quietHoursStart: '22:30',
          quietHoursEnd: '06:30',
          onboardingCompleted: true,
        });

      expect(patchRes.status).toBe(200);
      expect(patchRes.body).toEqual({
        displayName: 'Aarav K.',
        email: userA.email.toLowerCase(),
        timezone: 'Asia/Kolkata',
        startByBufferHours: 3.5,
        quietHoursStart: '22:30',
        quietHoursEnd: '06:30',
        onboardingCompleted: true,
      });

      const meRes = await request(app).get('/auth/me').set('Cookie', [cookieA]);
      expect(meRes.status).toBe(200);
      expect(meRes.body.user.displayName).toBe('Aarav K.');
    });

    it('allows clearing displayName with null and rejects names over 120 characters', async () => {
      const clearRes = await request(app)
        .patch('/me/preferences')
        .set('Cookie', [cookieA])
        .send({ displayName: null });
      expect(clearRes.status).toBe(200);
      expect(clearRes.body.displayName).toBeNull();

      const tooLongRes = await request(app)
        .patch('/me/preferences')
        .set('Cookie', [cookieA])
        .send({ displayName: 'A'.repeat(121) });
      expect(tooLongRes.status).toBe(400);
    });

    it('rejects empty PATCH body, invalid timezone, invalid buffer, invalid HH:MM, and unknown keys', async () => {
      const emptyRes = await request(app)
        .patch('/me/preferences')
        .set('Cookie', [cookieA])
        .send({});
      expect(emptyRes.status).toBe(400);

      const badTz = await request(app)
        .patch('/me/preferences')
        .set('Cookie', [cookieA])
        .send({ timezone: 'Mars/Olympus' });
      expect(badTz.status).toBe(400);

      const negBuf = await request(app)
        .patch('/me/preferences')
        .set('Cookie', [cookieA])
        .send({ startByBufferHours: -0.5 });
      expect(negBuf.status).toBe(400);

      const hugeBuf = await request(app)
        .patch('/me/preferences')
        .set('Cookie', [cookieA])
        .send({ startByBufferHours: 24.5 });
      expect(hugeBuf.status).toBe(400);

      const badTime1 = await request(app)
        .patch('/me/preferences')
        .set('Cookie', [cookieA])
        .send({ quietHoursStart: '24:00' });
      expect(badTime1.status).toBe(400);

      const badTime2 = await request(app)
        .patch('/me/preferences')
        .set('Cookie', [cookieA])
        .send({ quietHoursEnd: '7:00' });
      expect(badTime2.status).toBe(400);

      const spoofUser = await request(app)
        .patch('/me/preferences')
        .set('Cookie', [cookieA])
        .send({ id: userBId, startByBufferHours: 1 });
      expect(spoofUser.status).toBe(400);
    });

    it('enforces two-user preference isolation', async () => {
      const resB = await request(app).get('/me/preferences').set('Cookie', [cookieB]);
      expect(resB.status).toBe(200);
      expect(resB.body.displayName).toBe('Meera Nair');
      expect(resB.body.timezone).toBe('America/New_York');
      expect(resB.body.startByBufferHours).toBe(2);
      expect(resB.body.quietHoursStart).toBe('23:00');
      expect(resB.body.quietHoursEnd).toBe('07:00');
      expect(resB.body.onboardingCompleted).toBe(false);

      // Restore userA defaults for subsequent tests
      await request(app)
        .patch('/me/preferences')
        .set('Cookie', [cookieA])
        .send({
          displayName: 'Aarav Sharma',
          startByBufferHours: 2,
          quietHoursStart: '23:00',
          quietHoursEnd: '07:00',
        });
    });
  });

  describe('2. Dynamic Start-By Buffer in GET /deadlines/next', () => {
    const dueAtIso = new Date(Date.now() + 72 * 60 * 60 * 1000).toISOString();
    let deadlineAId = null;
    let deadlineBId = null;

    beforeAll(async () => {
      const resA = await request(app)
        .post('/deadlines')
        .set('Cookie', [cookieA])
        .send({
          title: 'Buffer Test Task A',
          subject: 'OS',
          dueAt: dueAtIso,
          hasDueTime: true,
          effortHours: 2,
        });
      deadlineAId = resA.body.deadline.id;

      const resB = await request(app)
        .post('/deadlines')
        .set('Cookie', [cookieB])
        .send({
          title: 'Buffer Test Task B',
          subject: 'OS',
          dueAt: dueAtIso,
          hasDueTime: true,
          effortHours: 2,
        });
      deadlineBId = resB.body.deadline.id;
    });

    afterAll(async () => {
      if (deadlineAId) {
        await query('DELETE FROM deadlines WHERE id = $1;', [deadlineAId]);
      }
      if (deadlineBId) {
        await query('DELETE FROM deadlines WHERE id = $1;', [deadlineBId]);
      }
    });

    it('uses default 2h buffer, 0h buffer, and custom buffer independently per user', async () => {
      const dueMs = new Date(dueAtIso).getTime();

      // Default 2h buffer for User A -> dueAt - (2h effort + 2h buffer) = dueAt - 4h
      const nextDefault = await request(app).get('/deadlines/next').set('Cookie', [cookieA]);
      expect(nextDefault.status).toBe(200);
      const itemA1 = nextDefault.body.rankedDeadlines.find((d) => d.id === deadlineAId);
      expect(new Date(itemA1.suggestedStartBy).getTime()).toBe(dueMs - 4 * 3600 * 1000);

      // Update User A buffer to 0h -> dueAt - (2h effort + 0h buffer) = dueAt - 2h
      await request(app)
        .patch('/me/preferences')
        .set('Cookie', [cookieA])
        .send({ startByBufferHours: 0 });
      const nextZero = await request(app).get('/deadlines/next').set('Cookie', [cookieA]);
      const itemA2 = nextZero.body.rankedDeadlines.find((d) => d.id === deadlineAId);
      expect(new Date(itemA2.suggestedStartBy).getTime()).toBe(dueMs - 2 * 3600 * 1000);

      // Update User B buffer to 5h -> dueAt - (2h effort + 5h buffer) = dueAt - 7h
      await request(app)
        .patch('/me/preferences')
        .set('Cookie', [cookieB])
        .send({ startByBufferHours: 5 });
      const nextCustomB = await request(app).get('/deadlines/next').set('Cookie', [cookieB]);
      const itemB = nextCustomB.body.rankedDeadlines.find((d) => d.id === deadlineBId);
      expect(new Date(itemB.suggestedStartBy).getTime()).toBe(dueMs - 7 * 3600 * 1000);

      // Confirm User A is still unaffected (0h buffer -> -2h)
      const nextCheckA = await request(app).get('/deadlines/next').set('Cookie', [cookieA]);
      const itemA3 = nextCheckA.body.rankedDeadlines.find((d) => d.id === deadlineAId);
      expect(new Date(itemA3.suggestedStartBy).getTime()).toBe(dueMs - 2 * 3600 * 1000);
    });
  });

  describe('3. Reminders Feed (GET /reminders) & Mark Open (PATCH /reminders/:id/open)', () => {
    let deadlineAId = null;
    let deadlineBId = null;
    let remA1Id = null;
    let remA2Id = null;
    let remB1Id = null;

    beforeAll(async () => {
      const dueIso = new Date(Date.now() + 96 * 3600 * 1000).toISOString();

      const resA = await request(app)
        .post('/deadlines')
        .set('Cookie', [cookieA])
        .send({
          title: 'DBMS ER Schema',
          subject: 'DBMS',
          dueAt: dueIso,
          effortHours: 3,
        });
      deadlineAId = resA.body.deadline.id;

      const resB = await request(app)
        .post('/deadlines')
        .set('Cookie', [cookieB])
        .send({
          title: 'User B Secret Paper',
          subject: 'AI',
          dueAt: dueIso,
          effortHours: 4,
        });
      deadlineBId = resB.body.deadline.id;

      // Seed sent reminders for User A (two) and User B (one)
      const now = Date.now();
      const r1 = await query(
        `INSERT INTO reminders (deadline_id, kind, send_at, status, sent_at)
         VALUES ($1, '48h', $2, 'sent', $2) RETURNING id;`,
        [deadlineAId, new Date(now - 3600 * 1000).toISOString()]
      );
      remA1Id = r1.rows[0].id;

      const r2 = await query(
        `INSERT INTO reminders (deadline_id, kind, send_at, status, sent_at)
         VALUES ($1, '24h', $2, 'sent', $2) RETURNING id;`,
        [deadlineAId, new Date(now - 600 * 1000).toISOString()]
      );
      remA2Id = r2.rows[0].id;

      const rB = await query(
        `INSERT INTO reminders (deadline_id, kind, send_at, status, sent_at)
         VALUES ($1, '6h', $2, 'sent', $2) RETURNING id;`,
        [deadlineBId, new Date(now - 300 * 1000).toISOString()]
      );
      remB1Id = rB.rows[0].id;
    });

    afterAll(async () => {
      if (deadlineAId) await query('DELETE FROM deadlines WHERE id = $1;', [deadlineAId]);
      if (deadlineBId) await query('DELETE FROM deadlines WHERE id = $1;', [deadlineBId]);
    });

    it('returns reminders sorted newest-first with deadline metadata, English copy, and unreadCount', async () => {
      const res = await request(app).get('/reminders').set('Cookie', [cookieA]);
      expect(res.status).toBe(200);
      expect(res.body.unreadCount).toBe(2);
      expect(res.body.reminders).toHaveLength(2);

      // Newest first (remA2 was sent 10m ago; remA1 was sent 60m ago)
      expect(res.body.reminders[0].id).toBe(remA2Id);
      expect(res.body.reminders[1].id).toBe(remA1Id);
      expect(res.body.reminders[0].openedAt).toBeNull();
      expect(res.body.reminders[0].title).toContain('Due tomorrow: DBMS ER Schema');
      expect(res.body.reminders[0].deadline).toMatchObject({
        id: deadlineAId,
        title: 'DBMS ER Schema',
        subject: 'DBMS',
      });
      // Must never include User B's reminder
      expect(res.body.reminders.some((r) => r.id === remB1Id)).toBe(false);
    });

    it('supports limit and unreadOnly filters and rejects invalid query params', async () => {
      const limited = await request(app)
        .get('/reminders?limit=1')
        .set('Cookie', [cookieA]);
      expect(limited.status).toBe(200);
      expect(limited.body.reminders).toHaveLength(1);
      expect(limited.body.reminders[0].id).toBe(remA2Id);
      expect(limited.body.unreadCount).toBe(2);

      const badLimit = await request(app)
        .get('/reminders?limit=0')
        .set('Cookie', [cookieA]);
      expect(badLimit.status).toBe(400);

      const badUnread = await request(app)
        .get('/reminders?unreadOnly=maybe')
        .set('Cookie', [cookieA]);
      expect(badUnread.status).toBe(400);
    });

    it('marks reminder opened idempotently, updates unreadOnly/unreadCount, and returns 404 for cross-user IDs', async () => {
      const open1 = await request(app)
        .patch(`/reminders/${remA2Id}/open`)
        .set('Cookie', [cookieA]);
      expect(open1.status).toBe(200);
      expect(open1.body.reminder.id).toBe(remA2Id);
      expect(open1.body.reminder.openedAt).toBeTruthy();
      const firstOpenedAt = open1.body.reminder.openedAt;

      // Idempotent second call keeps original openedAt
      const open2 = await request(app)
        .patch(`/reminders/${remA2Id}/open`)
        .set('Cookie', [cookieA]);
      expect(open2.status).toBe(200);
      expect(open2.body.reminder.openedAt).toBe(firstOpenedAt);

      // unreadOnly=true now returns only remA1Id and unreadCount=1
      const unreadFeed = await request(app)
        .get('/reminders?unreadOnly=true')
        .set('Cookie', [cookieA]);
      expect(unreadFeed.status).toBe(200);
      expect(unreadFeed.body.unreadCount).toBe(1);
      expect(unreadFeed.body.reminders).toHaveLength(1);
      expect(unreadFeed.body.reminders[0].id).toBe(remA1Id);

      // Cross-user open attempt returns 404
      const crossUser = await request(app)
        .patch(`/reminders/${remB1Id}/open`)
        .set('Cookie', [cookieA]);
      expect(crossUser.status).toBe(404);

      // Nonexistent UUID returns 404; malformed ID returns 400
      const missingRes = await request(app)
        .patch('/reminders/00000000-0000-4000-8000-000000000000/open')
        .set('Cookie', [cookieA]);
      expect(missingRes.status).toBe(404);

      const badIdRes = await request(app)
        .patch('/reminders/not-a-uuid/open')
        .set('Cookie', [cookieA]);
      expect(badIdRes.status).toBe(400);
    });
  });

  describe('4. DST-Safe Quiet Hours (Unit & Rescheduling/Undo Regression)', () => {
    it('handles before, at-start, inside overnight, at-end, and after quiet hours in Asia/Kolkata', () => {
      const opts = {
        timezone: 'Asia/Kolkata',
        quietHoursStart: '23:00',
        quietHoursEnd: '07:00',
      };

      // 22:59 IST -> unchanged
      const before = zonedWallClockToUtc(
        { year: 2026, month: 10, day: 15, hour: 22, minute: 59 },
        'Asia/Kolkata'
      );
      expect(applyQuietHours(before, opts).toISOString()).toBe(before.toISOString());

      // 23:00 IST -> held until 07:00 IST next day (Oct 16)
      const atStart = zonedWallClockToUtc(
        { year: 2026, month: 10, day: 15, hour: 23, minute: 0 },
        'Asia/Kolkata'
      );
      const heldStart = applyQuietHours(atStart, opts);
      expect(getZonedWallClockParts(heldStart, 'Asia/Kolkata')).toMatchObject({
        year: 2026,
        month: 10,
        day: 16,
        hour: 7,
        minute: 0,
      });

      // 01:30 IST -> held until 07:00 IST same day (Oct 16)
      const inside = zonedWallClockToUtc(
        { year: 2026, month: 10, day: 16, hour: 1, minute: 30 },
        'Asia/Kolkata'
      );
      const heldInside = applyQuietHours(inside, opts);
      expect(getZonedWallClockParts(heldInside, 'Asia/Kolkata')).toMatchObject({
        year: 2026,
        month: 10,
        day: 16,
        hour: 7,
        minute: 0,
      });

      // 07:00 IST -> at end (not quiet), unchanged
      const atEnd = zonedWallClockToUtc(
        { year: 2026, month: 10, day: 16, hour: 7, minute: 0 },
        'Asia/Kolkata'
      );
      expect(applyQuietHours(atEnd, opts).toISOString()).toBe(atEnd.toISOString());

      // 08:00 IST -> after quiet hours, unchanged
      const after = zonedWallClockToUtc(
        { year: 2026, month: 10, day: 16, hour: 8, minute: 0 },
        'Asia/Kolkata'
      );
      expect(applyQuietHours(after, opts).toISOString()).toBe(after.toISOString());
    });

    it('skips reminder when quiet-hours-adjusted send time is at or after dueAt', () => {
      // Deadline due at 06:00 IST on Oct 16; 6h offset is 00:00 IST -> held to 07:00 IST >= 06:00 IST -> skipped!
      const dueAt = zonedWallClockToUtc(
        { year: 2026, month: 10, day: 16, hour: 6, minute: 0 },
        'Asia/Kolkata'
      );
      const now = zonedWallClockToUtc(
        { year: 2026, month: 10, day: 15, hour: 12, minute: 0 },
        'Asia/Kolkata'
      );

      const scheduled = calculateReminders(
        { id: 'd-skip', dueAt: dueAt.toISOString(), hasDueTime: true },
        { now, timezone: 'Asia/Kolkata', quietHoursStart: '23:00', quietHoursEnd: '07:00' }
      );

      expect(scheduled.some((r) => r.kind === '6h')).toBe(false);
    });

    it('handles DST spring-forward and fall-back transitions safely in America/New_York', () => {
      // Spring-forward: 2026-03-08 02:00 jumps to 03:00 EDT.
      // 1) 2026-03-07 23:30 EST held to 2026-03-08 07:00 EDT (11:00:00Z, not 12:00:00Z).
      const preSpring = zonedWallClockToUtc(
        { year: 2026, month: 3, day: 7, hour: 23, minute: 30 },
        'America/New_York'
      );
      const heldSpring = applyQuietHours(preSpring, {
        timezone: 'America/New_York',
        quietHoursStart: '23:00',
        quietHoursEnd: '07:00',
      });
      expect(heldSpring.toISOString()).toBe('2026-03-08T11:00:00.000Z');

      // 2) Quiet hours ending at nonexistent 02:30 on spring-forward advances to 03:30 EDT (07:30:00Z).
      const heldNonexistent = applyQuietHours(preSpring, {
        timezone: 'America/New_York',
        quietHoursStart: '23:00',
        quietHoursEnd: '02:30',
      });
      expect(heldNonexistent.toISOString()).toBe('2026-03-08T07:30:00.000Z');

      // Fall-back: 2026-11-01 01:30 EDT held to 2026-11-01 07:00 EST (12:00:00Z).
      const fallBack = zonedWallClockToUtc(
        { year: 2026, month: 11, day: 1, hour: 1, minute: 30 },
        'America/New_York'
      );
      const heldFall = applyQuietHours(fallBack, {
        timezone: 'America/New_York',
        quietHoursStart: '23:00',
        quietHoursEnd: '07:00',
      });
      expect(heldFall.toISOString()).toBe('2026-11-01T12:00:00.000Z');
    });

    it('treats equal quietHoursStart and quietHoursEnd as disabled (no-op) and supports UTC & same-day windows', () => {
      const midnightUtc = new Date('2026-10-16T01:30:00.000Z');
      expect(
        applyQuietHours(midnightUtc, {
          timezone: 'UTC',
          quietHoursStart: '00:00',
          quietHoursEnd: '00:00',
        }).toISOString()
      ).toBe('2026-10-16T01:30:00.000Z');

      // Same-day quiet window 13:00 -> 15:00 UTC
      const afternoonUtc = new Date('2026-10-16T13:45:00.000Z');
      expect(
        applyQuietHours(afternoonUtc, {
          timezone: 'UTC',
          quietHoursStart: '13:00',
          quietHoursEnd: '15:00',
        }).toISOString()
      ).toBe('2026-10-16T15:00:00.000Z');
    });

    it('preserves Undo / rescheduling without duplicating pending reminders', async () => {
      const dueIso = new Date(Date.now() + 72 * 3600 * 1000).toISOString();
      const createRes = await request(app)
        .post('/deadlines')
        .set('Cookie', [cookieA])
        .send({
          title: 'Undo Quiet Regression',
          dueAt: dueIso,
          hasDueTime: true,
        });
      const id = createRes.body.deadline.id;

      try {
        // Complete -> cancels pending
        await request(app)
          .patch(`/deadlines/${id}`)
          .set('Cookie', [cookieA])
          .send({ status: 'completed' });

        // Repeated Undo (active) -> cancels old pending before scheduling new, never duplicates
        await request(app)
          .patch(`/deadlines/${id}`)
          .set('Cookie', [cookieA])
          .send({ status: 'active' });
        await request(app)
          .patch(`/deadlines/${id}`)
          .set('Cookie', [cookieA])
          .send({ status: 'active' });

        const { rows } = await query(
          `SELECT id, kind, status FROM reminders WHERE deadline_id = $1 AND status = 'pending';`,
          [id]
        );
        const kinds = rows.map((r) => r.kind);
        expect(new Set(kinds).size).toBe(kinds.length);
        expect(rows.length).toBeLessThanOrEqual(3);
      } finally {
        await query('DELETE FROM deadlines WHERE id = $1;', [id]);
      }
    });
  });

  describe('5. Retroactive Pending-Reminder Rescheduling on Preference Changes', () => {
    it('reschedules pending reminders on quiet-hours change, releases on disable, and skips when adjusted >= dueAt', async () => {
      // Set User A to Asia/Kolkata, quiet hours 23:00-07:00
      await request(app)
        .patch('/me/preferences')
        .set('Cookie', [cookieA])
        .send({
          timezone: 'Asia/Kolkata',
          quietHoursStart: '23:00',
          quietHoursEnd: '07:00',
        });

      // Create a future deadline due 4 days from now at 08:30 IST:
      // 48h -> 08:30 IST, 24h -> 08:30 IST, 6h -> 02:30 IST (inside 23:00-07:00 -> held to 07:00 IST)
      const future = new Date(Date.now() + 4 * 24 * 3600 * 1000);
      const fp = getZonedWallClockParts(future, 'Asia/Kolkata');
      const dueAt = zonedWallClockToUtc(
        { year: fp.year, month: fp.month, day: fp.day, hour: 8, minute: 30 },
        'Asia/Kolkata'
      );

      const createRes = await request(app)
        .post('/deadlines')
        .set('Cookie', [cookieA])
        .send({
          title: 'Retroactive Quiet Hours Task',
          dueAt: dueAt.toISOString(),
          hasDueTime: true,
        });
      const deadlineId = createRes.body.deadline.id;

      try {
        let { rows: pending } = await query(
          `SELECT id, kind, send_at FROM reminders WHERE deadline_id = $1 AND status = 'pending' ORDER BY kind;`,
          [deadlineId]
        );
        const rem6hBefore = pending.find((r) => r.kind === '6h');
        expect(rem6hBefore).toBeDefined();
        expect(getZonedWallClockParts(new Date(rem6hBefore.send_at), 'Asia/Kolkata')).toMatchObject({
          hour: 7,
          minute: 0,
        });

        // Change quiet hours to 22:00-09:00 IST:
        // 6h (02:30 -> held to 09:00 >= 08:30 dueAt) must be SKIPPED!
        // 48h & 24h (08:30 -> inside 22:00-09:00 -> held to 09:00 IST)
        await request(app)
          .patch('/me/preferences')
          .set('Cookie', [cookieA])
          .send({ quietHoursStart: '22:00', quietHoursEnd: '09:00' });

        ({ rows: pending } = await query(
          `SELECT id, kind, send_at FROM reminders WHERE deadline_id = $1 AND status = 'pending' ORDER BY kind;`,
          [deadlineId]
        ));
        expect(pending.some((r) => r.kind === '6h')).toBe(false);
        const rem24hAfter = pending.find((r) => r.kind === '24h');
        expect(rem24hAfter).toBeDefined();
        expect(getZonedWallClockParts(new Date(rem24hAfter.send_at), 'Asia/Kolkata')).toMatchObject({
          hour: 9,
          minute: 0,
        });

        // Disable quiet hours (07:00-07:00) -> 6h returns to unshifted 02:30 IST, 24h returns to 08:30 IST
        await request(app)
          .patch('/me/preferences')
          .set('Cookie', [cookieA])
          .send({ quietHoursStart: '07:00', quietHoursEnd: '07:00' });

        ({ rows: pending } = await query(
          `SELECT id, kind, send_at FROM reminders WHERE deadline_id = $1 AND status = 'pending' ORDER BY kind;`,
          [deadlineId]
        ));
        const rem6hReleased = pending.find((r) => r.kind === '6h');
        const rem24hReleased = pending.find((r) => r.kind === '24h');
        expect(getZonedWallClockParts(new Date(rem6hReleased.send_at), 'Asia/Kolkata')).toMatchObject({
          hour: 2,
          minute: 30,
        });
        expect(getZonedWallClockParts(new Date(rem24hReleased.send_at), 'Asia/Kolkata')).toMatchObject({
          hour: 8,
          minute: 30,
        });
      } finally {
        await query('DELETE FROM deadlines WHERE id = $1;', [deadlineId]);
      }
    });

    it('recalculates pending reminders on timezone change including date-only and DST boundaries', async () => {
      await request(app)
        .patch('/me/preferences')
        .set('Cookie', [cookieA])
        .send({
          timezone: 'Asia/Kolkata',
          quietHoursStart: '23:00',
          quietHoursEnd: '07:00',
        });

      // Future date-only deadline (5 days ahead)
      const future = new Date(Date.now() + 5 * 24 * 3600 * 1000);
      const fp = getZonedWallClockParts(future, 'America/New_York');
      const dueAt = zonedWallClockToUtc(
        { year: fp.year, month: fp.month, day: fp.day, hour: 23, minute: 59 },
        'America/New_York'
      );

      const createRes = await request(app)
        .post('/deadlines')
        .set('Cookie', [cookieA])
        .send({
          title: 'Timezone Shift Date-Only Task',
          dueAt: dueAt.toISOString(),
          hasDueTime: false,
        });
      const deadlineId = createRes.body.deadline.id;

      try {
        // Switch User A timezone to America/New_York -> morning_of must now be 07:00 America/New_York
        await request(app)
          .patch('/me/preferences')
          .set('Cookie', [cookieA])
          .send({ timezone: 'America/New_York' });

        const { rows: pending } = await query(
          `SELECT kind, send_at FROM reminders WHERE deadline_id = $1 AND status = 'pending';`,
          [deadlineId]
        );
        const morning = pending.find((r) => r.kind === 'morning_of');
        expect(morning).toBeDefined();
        expect(getZonedWallClockParts(new Date(morning.send_at), 'America/New_York')).toMatchObject({
          hour: 7,
          minute: 0,
        });
      } finally {
        await query('DELETE FROM deadlines WHERE id = $1;', [deadlineId]);
        await request(app)
          .patch('/me/preferences')
          .set('Cookie', [cookieA])
          .send({ timezone: 'Asia/Kolkata' });
      }
    });

    it('never alters or duplicates sent/processing reminders, ignores completed/overdue/undated, and ignores non-scheduling updates', async () => {
      await request(app)
        .patch('/me/preferences')
        .set('Cookie', [cookieA])
        .send({
          timezone: 'Asia/Kolkata',
          quietHoursStart: '23:00',
          quietHoursEnd: '07:00',
        });

      const futureIso = new Date(Date.now() + 96 * 3600 * 1000).toISOString();
      const pastIso = new Date(Date.now() - 24 * 3600 * 1000).toISOString();

      const activeRes = await request(app)
        .post('/deadlines')
        .set('Cookie', [cookieA])
        .send({ title: 'Active Protected Task', dueAt: futureIso, hasDueTime: true });
      const activeId = activeRes.body.deadline.id;

      const completedRes = await request(app)
        .post('/deadlines')
        .set('Cookie', [cookieA])
        .send({ title: 'Completed Task', dueAt: futureIso, hasDueTime: true });
      const completedId = completedRes.body.deadline.id;
      await request(app)
        .patch(`/deadlines/${completedId}`)
        .set('Cookie', [cookieA])
        .send({ status: 'completed' });

      const overdueRes = await request(app)
        .post('/deadlines')
        .set('Cookie', [cookieA])
        .send({ title: 'Overdue Task', dueAt: pastIso, hasDueTime: true });
      const overdueId = overdueRes.body.deadline.id;

      const undatedRes = await request(app)
        .post('/deadlines')
        .set('Cookie', [cookieA])
        .send({ title: 'Undated Task' });
      const undatedId = undatedRes.body.deadline.id;

      const userBRes = await request(app)
        .post('/deadlines')
        .set('Cookie', [cookieB])
        .send({ title: 'User B Isolated Task', dueAt: futureIso, hasDueTime: true });
      const userBDeadlineId = userBRes.body.deadline.id;

      try {
        // Mark 48h as 'sent' and 24h as 'processing' on activeId
        await query(
          `UPDATE reminders SET status = 'sent', sent_at = NOW() WHERE deadline_id = $1 AND kind = '48h';`,
          [activeId]
        );
        await query(
          `UPDATE reminders SET status = 'processing' WHERE deadline_id = $1 AND kind = '24h';`,
          [activeId]
        );

        const { rows: beforeNonSched } = await query(
          `SELECT id FROM reminders WHERE deadline_id = $1 AND status = 'pending';`,
          [activeId]
        );
        const { rows: userBBefore } = await query(
          `SELECT id FROM reminders WHERE deadline_id = $1 AND status = 'pending' ORDER BY id;`,
          [userBDeadlineId]
        );

        // Non-scheduling preference update -> pending reminder IDs must NOT change
        await request(app)
          .patch('/me/preferences')
          .set('Cookie', [cookieA])
          .send({ displayName: 'No Reschedule Name', startByBufferHours: 4, onboardingCompleted: true });

        const { rows: afterNonSched } = await query(
          `SELECT id FROM reminders WHERE deadline_id = $1 AND status = 'pending';`,
          [activeId]
        );
        expect(afterNonSched.map((r) => r.id)).toEqual(beforeNonSched.map((r) => r.id));

        // Scheduling preference update -> must NOT duplicate '48h' (sent) or '24h' (processing)
        await request(app)
          .patch('/me/preferences')
          .set('Cookie', [cookieA])
          .send({ quietHoursStart: '22:00', quietHoursEnd: '06:00' });

        const { rows: activeRems } = await query(
          `SELECT kind, status FROM reminders WHERE deadline_id = $1;`,
          [activeId]
        );
        const pendingKinds = activeRems.filter((r) => r.status === 'pending').map((r) => r.kind);
        expect(pendingKinds).not.toContain('48h');
        expect(pendingKinds).not.toContain('24h');
        expect(activeRems.filter((r) => r.kind === '48h' && r.status === 'sent')).toHaveLength(1);
        expect(activeRems.filter((r) => r.kind === '24h' && r.status === 'processing')).toHaveLength(1);

        // Completed, overdue, undated have 0 pending reminders
        const { rows: excludedPending } = await query(
          `SELECT id FROM reminders WHERE deadline_id = ANY($1::uuid[]) AND status = 'pending';`,
          [[completedId, overdueId, undatedId]]
        );
        expect(excludedPending).toHaveLength(0);

        // User B's pending reminders are completely untouched
        const { rows: userBAfter } = await query(
          `SELECT id FROM reminders WHERE deadline_id = $1 AND status = 'pending' ORDER BY id;`,
          [userBDeadlineId]
        );
        expect(userBAfter.map((r) => r.id)).toEqual(userBBefore.map((r) => r.id));
      } finally {
        await query('DELETE FROM deadlines WHERE id = ANY($1::uuid[]);', [
          [activeId, completedId, overdueId, undatedId, userBDeadlineId],
        ]);
      }
    });

    it('serializes concurrent PATCH /me/preferences and races with worker claimDueReminders without duplicates', async () => {
      await request(app)
        .patch('/me/preferences')
        .set('Cookie', [cookieA])
        .send({
          timezone: 'Asia/Kolkata',
          quietHoursStart: '23:00',
          quietHoursEnd: '07:00',
        });

      const futureIso = new Date(Date.now() + 96 * 3600 * 1000).toISOString();
      const createRes = await request(app)
        .post('/deadlines')
        .set('Cookie', [cookieA])
        .send({ title: 'Concurrent Race Task', dueAt: futureIso, hasDueTime: true });
      const deadlineId = createRes.body.deadline.id;

      try {
        // Make the 48h reminder immediately claimable by worker (within grace window)
        await query(
          `UPDATE reminders SET send_at = NOW() - INTERVAL '1 minute' WHERE deadline_id = $1 AND kind = '48h';`,
          [deadlineId]
        );

        // Fire concurrent preference updates + worker claim simultaneously
        const [p1, p2, claimed] = await Promise.all([
          request(app)
            .patch('/me/preferences')
            .set('Cookie', [cookieA])
            .send({ quietHoursStart: '22:00', quietHoursEnd: '06:30' }),
          request(app)
            .patch('/me/preferences')
            .set('Cookie', [cookieA])
            .send({ quietHoursStart: '23:30', quietHoursEnd: '07:30' }),
          claimDueReminders(20, 15),
        ]);

        expect(p1.status).toBe(200);
        expect(p2.status).toBe(200);
        expect(Array.isArray(claimed)).toBe(true);

        // Verify zero duplicate pending reminders per kind AND no pending duplicate of any processing kind
        const { rows: finalRows } = await query(
          `SELECT kind, status FROM reminders WHERE deadline_id = $1 AND status IN ('pending', 'processing');`,
          [deadlineId]
        );
        const activeKinds = finalRows.map((r) => r.kind);
        expect(new Set(activeKinds).size).toBe(activeKinds.length);
      } finally {
        await query('DELETE FROM deadlines WHERE id = $1;', [deadlineId]);
      }
    });

    it('converges without deadlocks or stale schedules when PATCH /me/preferences races with deadline edit, Undo, and create', async () => {
      // Baseline: Asia/Kolkata, quiet hours 23:00-07:00
      await request(app)
        .patch('/me/preferences')
        .set('Cookie', [cookieA])
        .send({
          timezone: 'Asia/Kolkata',
          quietHoursStart: '23:00',
          quietHoursEnd: '07:00',
        });

      // Future date 5 days ahead at 08:30 IST (6h offset = 02:30 IST)
      const future = new Date(Date.now() + 5 * 24 * 3600 * 1000);
      const fp = getZonedWallClockParts(future, 'Asia/Kolkata');
      const dueAt1 = zonedWallClockToUtc(
        { year: fp.year, month: fp.month, day: fp.day, hour: 8, minute: 30 },
        'Asia/Kolkata'
      );
      const dueAt2 = zonedWallClockToUtc(
        { year: fp.year, month: fp.month, day: fp.day, hour: 9, minute: 30 },
        'Asia/Kolkata'
      );

      // 1. Seed a deadline to edit and a completed deadline to reactivate (Undo)
      const editCreate = await request(app)
        .post('/deadlines')
        .set('Cookie', [cookieA])
        .send({ title: 'Concurrent Edit Task', dueAt: dueAt1.toISOString(), hasDueTime: true });
      const editId = editCreate.body.deadline.id;

      const undoCreate = await request(app)
        .post('/deadlines')
        .set('Cookie', [cookieA])
        .send({ title: 'Concurrent Undo Task', dueAt: dueAt2.toISOString(), hasDueTime: true });
      const undoId = undoCreate.body.deadline.id;
      await request(app)
        .patch(`/deadlines/${undoId}`)
        .set('Cookie', [cookieA])
        .send({ status: 'completed' });

      let createdConcurrentId = null;

      try {
        // Fire preference update (quietHoursEnd -> 08:00 IST) concurrently with:
        // - editing editId's dueAt to 09:30 IST (6h offset = 03:30 IST -> must be held to 08:00 IST, NOT stale 07:00 IST)
        // - reactivating (Undo) undoId (6h offset = 03:30 IST -> must be held to 08:00 IST)
        // - creating a brand-new deadline due at 09:30 IST (6h offset = 03:30 IST -> must be held to 08:00 IST)
        const [prefRes, editRes, undoRes, createRes] = await Promise.all([
          request(app)
            .patch('/me/preferences')
            .set('Cookie', [cookieA])
            .send({ quietHoursStart: '22:00', quietHoursEnd: '08:00' }),
          request(app)
            .patch(`/deadlines/${editId}`)
            .set('Cookie', [cookieA])
            .send({ dueAt: dueAt2.toISOString(), hasDueTime: true }),
          request(app)
            .patch(`/deadlines/${undoId}`)
            .set('Cookie', [cookieA])
            .send({ status: 'active' }),
          request(app)
            .post('/deadlines')
            .set('Cookie', [cookieA])
            .send({ title: 'Concurrent Create Task', dueAt: dueAt2.toISOString(), hasDueTime: true }),
        ]);

        expect(prefRes.status).toBe(200);
        expect(editRes.status).toBe(200);
        expect(undoRes.status).toBe(200);
        expect(createRes.status).toBe(201);
        createdConcurrentId = createRes.body.deadline.id;

        // Every single one of the 3 deadlines must have its 6h reminder held to
        // the NEW 08:00 IST quietHoursEnd (never stale 07:00 IST) and zero duplicates!
        for (const targetId of [editId, undoId, createdConcurrentId]) {
          const { rows } = await query(
            `SELECT kind, send_at FROM reminders WHERE deadline_id = $1 AND status = 'pending';`,
            [targetId]
          );
          const kinds = rows.map((r) => r.kind);
          expect(new Set(kinds).size).toBe(kinds.length);

          const rem6h = rows.find((r) => r.kind === '6h');
          expect(rem6h).toBeDefined();
          expect(getZonedWallClockParts(new Date(rem6h.send_at), 'Asia/Kolkata')).toMatchObject({
            hour: 8,
            minute: 0,
          });
        }
      } finally {
        const toDelete = [editId, undoId, createdConcurrentId].filter(Boolean);
        if (toDelete.length > 0) {
          await query('DELETE FROM deadlines WHERE id = ANY($1::uuid[]);', [toDelete]);
        }
      }
    });
  });
});
