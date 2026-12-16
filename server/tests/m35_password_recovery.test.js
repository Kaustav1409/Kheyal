const request = require('supertest');
const app = require('../src/app');
const { query, close } = require('../src/config/db');
const passwordRecoveryService = require('../src/services/passwordRecoveryService');
const deviceTokenRepository = require('../src/repositories/deviceTokenRepository');
const userRepository = require('../src/repositories/userRepository');
const sessionRepository = require('../src/repositories/sessionRepository');
const { resetAuthRateLimiters } = require('../src/middleware/rateLimit');

const TEST_PEPPER = 'm352_test_only_otp_pepper_do_not_use_in_production_64chars_98765';

describe('Stage M3.5.2: Password Recovery APIs, Validation, Rate Limiting & Security', () => {
  const ts = Date.now();
  const userEmail = `m352_user_${ts}@college.edu`;
  const googleEmail = `m352_google_${ts}@college.edu`;
  const unknownEmail = `m352_unknown_${ts}@college.edu`;
  const initialPassword = 'OldPassword123!';
  const newPassword = 'NewPassword456!';

  let userId = null;
  let googleUserId = null;
  let userMobileToken = null;
  const sentEmails = [];
  const originalPepper = process.env.OTP_PEPPER;

  beforeAll(async () => {
    process.env.OTP_PEPPER = TEST_PEPPER;
    resetAuthRateLimiters();

    const signupRes = await request(app)
      .post('/auth/signup')
      .set('X-Client-Platform', 'mobile')
      .send({
        displayName: 'Recovery Student',
        email: userEmail,
        password: initialPassword,
      });
    expect(signupRes.status).toBe(201);
    userId = signupRes.body.user.id;
    userMobileToken = signupRes.body.sessionToken;

    const googleRes = await request(app)
      .post('/auth/google')
      .set('X-Client-Platform', 'mobile')
      .send({ idToken: `mock_test_token_${googleEmail}` });
    expect(googleRes.status).toBe(200);
    googleUserId = googleRes.body.user.id;
  });

  beforeEach(() => {
    process.env.OTP_PEPPER = TEST_PEPPER;
    resetAuthRateLimiters();
    sentEmails.length = 0;
    passwordRecoveryService.setEmailSender(async (payload) => {
      sentEmails.push(payload);
    });
  });

  afterEach(async () => {
    vi.restoreAllMocks();
    passwordRecoveryService._resetEmailSenderForTesting();
    await query('DELETE FROM password_reset_otps WHERE user_id IN ($1, $2);', [
      userId,
      googleUserId,
    ]);
  });

  afterAll(async () => {
    if (originalPepper === undefined) {
      delete process.env.OTP_PEPPER;
    } else {
      process.env.OTP_PEPPER = originalPepper;
    }
    await query('DELETE FROM users WHERE id IN ($1, $2);', [userId, googleUserId]);
    await close();
  });

  describe('1. POST /auth/forgot-password (Enumeration Resistance, Cooldown & Failure Resilience)', () => {
    it('returns identical generic 200 for registered and unregistered emails without leaking existence', async () => {
      const regRes = await request(app)
        .post('/auth/forgot-password')
        .send({ email: userEmail });
      const unregRes = await request(app)
        .post('/auth/forgot-password')
        .send({ email: unknownEmail });

      expect(regRes.status).toBe(200);
      expect(unregRes.status).toBe(200);
      expect(regRes.body).toEqual(unregRes.body);
      expect(regRes.body.message).toBe(passwordRecoveryService.GENERIC_FORGOT_PASSWORD_MESSAGE);
      expect(sentEmails).toHaveLength(1);
      expect(sentEmails[0].to).toBe(userEmail);
      expect(sentEmails[0].otp).toMatch(/^\d{6}$/);
      expect(sentEmails[0].expiresMinutes).toBe(15);
    });

    it('rejects invalid email format with 400 and enforces 60-second resend cooldown silently', async () => {
      const badRes = await request(app)
        .post('/auth/forgot-password')
        .send({ email: 'not-an-email' });
      expect(badRes.status).toBe(400);

      const first = await request(app)
        .post('/auth/forgot-password')
        .send({ email: userEmail });
      expect(first.status).toBe(200);
      expect(sentEmails).toHaveLength(1);

      // Second request within 60s returns same generic 200 without dispatching a duplicate email
      const second = await request(app)
        .post('/auth/forgot-password')
        .send({ email: userEmail });
      expect(second.status).toBe(200);
      expect(second.body.message).toBe(passwordRecoveryService.GENERIC_FORGOT_PASSWORD_MESSAGE);
      expect(sentEmails).toHaveLength(1);
    });

    it('handles email dispatch failure safely without leaking account existence or OTP', async () => {
      const warnSpy = vi.spyOn(console, 'warn').mockImplementation(() => {});
      passwordRecoveryService.setEmailSender(async () => {
        const err = new Error('SMTP connection refused');
        err.code = 'ECONNREFUSED';
        throw err;
      });

      const res = await request(app)
        .post('/auth/forgot-password')
        .send({ email: userEmail });

      expect(res.status).toBe(200);
      expect(res.body.message).toBe(passwordRecoveryService.GENERIC_FORGOT_PASSWORD_MESSAGE);
      expect(warnSpy).toHaveBeenCalledTimes(1);
      const loggedText = warnSpy.mock.calls.flat().join(' ');
      expect(loggedText).not.toContain(userEmail);
      expect(loggedText).not.toMatch(/\b\d{6}\b/);
    });
  });

  describe('2. POST /auth/verify-reset-otp & POST /auth/reset-password (Full Lifecycle & Security)', () => {
    it('completes OTP verification -> password reset -> revokes all sessions -> preserves device_push_tokens', async () => {
      // Register a device push token for the user (Decision 4: must be preserved on ordinary reset)
      await deviceTokenRepository.upsertToken({
        userId,
        platform: 'android',
        fcmToken: `m352_fcm_device_${ts}`,
      });

      // Confirm old session works before reset
      const meBefore = await request(app)
        .get('/auth/me')
        .set('Authorization', `Bearer ${userMobileToken}`);
      expect(meBefore.status).toBe(200);

      // Step 1: Request OTP
      const forgotRes = await request(app)
        .post('/auth/forgot-password')
        .send({ email: userEmail });
      expect(forgotRes.status).toBe(200);
      expect(sentEmails).toHaveLength(1);
      const otp = sentEmails[0].otp;

      // Step 2: Verify OTP -> receives 256-bit resetToken with Cache-Control: no-store
      const verifyRes = await request(app)
        .post('/auth/verify-reset-otp')
        .send({ email: userEmail, otp });
      expect(verifyRes.status).toBe(200);
      expect(verifyRes.headers['cache-control']).toBe('no-store');
      expect(verifyRes.body.resetToken).toMatch(/^[0-9a-f]{64}$/);
      expect(verifyRes.body.expiresAt).toBeTruthy();

      // Replaying the same OTP fails
      const replayOtp = await request(app)
        .post('/auth/verify-reset-otp')
        .send({ email: userEmail, otp });
      expect(replayOtp.status).toBe(400);

      // Weak password (< 8 chars) rejected with 400 without consuming resetToken
      const weakRes = await request(app)
        .post('/auth/reset-password')
        .send({ resetToken: verifyRes.body.resetToken, password: 'short' });
      expect(weakRes.status).toBe(400);

      // Step 3: Reset password
      const resetRes = await request(app)
        .post('/auth/reset-password')
        .send({ resetToken: verifyRes.body.resetToken, password: newPassword });
      expect(resetRes.status).toBe(200);
      expect(resetRes.body.message).toMatch(/Password updated successfully/i);

      // Replaying resetToken fails (single-use)
      const replayReset = await request(app)
        .post('/auth/reset-password')
        .send({ resetToken: verifyRes.body.resetToken, password: 'AnotherPassword789!' });
      expect(replayReset.status).toBe(400);

      // Old session is revoked (401)
      const meAfter = await request(app)
        .get('/auth/me')
        .set('Authorization', `Bearer ${userMobileToken}`);
      expect(meAfter.status).toBe(401);

      // Decision 4: device_push_tokens preserved after ordinary password reset
      const tokensAfter = await deviceTokenRepository.findByUserId(userId);
      expect(tokensAfter).toHaveLength(1);

      // Old password rejected, new password accepted
      const oldLogin = await request(app)
        .post('/auth/login')
        .set('X-Client-Platform', 'mobile')
        .send({ email: userEmail, password: initialPassword });
      expect(oldLogin.status).toBe(401);

      const newLogin = await request(app)
        .post('/auth/login')
        .set('X-Client-Platform', 'mobile')
        .send({ email: userEmail, password: newPassword });
      expect(newLogin.status).toBe(200);
      userMobileToken = newLogin.body.sessionToken;
    });

    it('enforces 5-attempt OTP lockout with uniform generic 400 response (no account enumeration)', async () => {
      const unregVerify = await request(app)
        .post('/auth/verify-reset-otp')
        .send({ email: unknownEmail, otp: '123456' });
      expect(unregVerify.status).toBe(400);
      expect(unregVerify.body.error).toBe('Invalid or expired verification code.');

      await request(app).post('/auth/forgot-password').send({ email: userEmail });
      expect(sentEmails).toHaveLength(1);
      const validOtp = sentEmails[0].otp;
      const wrongOtp = validOtp === '000000' ? '111111' : '000000';

      for (let i = 0; i < 4; i++) {
        const res = await request(app)
          .post('/auth/verify-reset-otp')
          .send({ email: userEmail, otp: wrongOtp });
        expect(res.status).toBe(400);
        expect(res.body.error).toBe(unregVerify.body.error);
      }

      // 5th failed attempt locks out the OTP in PostgreSQL while returning the same generic 400
      const fifth = await request(app)
        .post('/auth/verify-reset-otp')
        .send({ email: userEmail, otp: wrongOtp });
      expect(fifth.status).toBe(400);
      expect(fifth.body.error).toBe(unregVerify.body.error);

      // Even the valid OTP is now rejected because the 5-attempt lockout invalidated the row
      const validAfterLockout = await request(app)
        .post('/auth/verify-reset-otp')
        .send({ email: userEmail, otp: validOtp });
      expect(validAfterLockout.status).toBe(400);
      expect(validAfterLockout.body.error).toBe(unregVerify.body.error);

      const { rows } = await query(
        'SELECT attempts, used_at FROM password_reset_otps WHERE user_id = $1;',
        [userId]
      );
      expect(rows).toHaveLength(1);
      expect(rows[0].attempts).toBe(5);
      expect(rows[0].used_at).not.toBeNull();
    });

    it('allows Google OAuth-only account to establish a local password while preserving Google sign-in and single user row', async () => {
      await request(app).post('/auth/forgot-password').send({ email: googleEmail });
      expect(sentEmails).toHaveLength(1);

      const verifyRes = await request(app)
        .post('/auth/verify-reset-otp')
        .send({ email: googleEmail, otp: sentEmails[0].otp });
      expect(verifyRes.status).toBe(200);

      const resetRes = await request(app)
        .post('/auth/reset-password')
        .send({ resetToken: verifyRes.body.resetToken, password: 'GoogleNowHasPassword1!' });
      expect(resetRes.status).toBe(200);

      // Can now log in with email + password
      const localLogin = await request(app)
        .post('/auth/login')
        .set('X-Client-Platform', 'mobile')
        .send({ email: googleEmail, password: 'GoogleNowHasPassword1!' });
      expect(localLogin.status).toBe(200);
      expect(localLogin.body.user.id).toBe(googleUserId);

      // Google OAuth still works on the exact same user row (no duplicates)
      const googleLogin = await request(app)
        .post('/auth/google')
        .set('X-Client-Platform', 'mobile')
        .send({ idToken: `mock_test_token_${googleEmail}` });
      expect(googleLogin.status).toBe(200);
      expect(googleLogin.body.user.id).toBe(googleUserId);

      const { rows } = await query('SELECT id FROM users WHERE email = $1;', [googleEmail]);
      expect(rows).toHaveLength(1);
    });

    it('enforces per-IP rate limiting (429) on POST /auth/forgot-password', async () => {
      for (let i = 0; i < 5; i++) {
        const res = await request(app)
          .post('/auth/forgot-password')
          .send({ email: unknownEmail });
        expect(res.status).toBe(200);
      }

      const sixth = await request(app)
        .post('/auth/forgot-password')
        .send({ email: unknownEmail });
      expect(sixth.status).toBe(429);
      expect(sixth.body.error).toMatch(/Too many password recovery requests/i);
    });
  });

  describe('3. M3.5.2-H Hardening: Concurrency, Rollback, Expiry, Config Safety, Rate Limits & Validation', () => {
    it('enforces atomic resend cooldown across simultaneous POST /auth/forgot-password requests', async () => {
      const [res1, res2] = await Promise.all([
        request(app).post('/auth/forgot-password').send({ email: userEmail }),
        request(app).post('/auth/forgot-password').send({ email: userEmail }),
      ]);

      expect(res1.status).toBe(200);
      expect(res2.status).toBe(200);
      expect(res1.body.message).toBe(passwordRecoveryService.GENERIC_FORGOT_PASSWORD_MESSAGE);
      expect(res2.body.message).toBe(passwordRecoveryService.GENERIC_FORGOT_PASSWORD_MESSAGE);
      expect(sentEmails).toHaveLength(1);

      const { rows } = await query(
        'SELECT id, used_at FROM password_reset_otps WHERE user_id = $1;',
        [userId]
      );
      expect(rows).toHaveLength(1);
      expect(rows[0].used_at).toBeNull();

      // Winning OTP was NOT invalidated by the losing concurrent request
      const verifyRes = await request(app)
        .post('/auth/verify-reset-otp')
        .send({ email: userEmail, otp: sentEmails[0].otp });
      expect(verifyRes.status).toBe(200);
      expect(verifyRes.body.resetToken).toMatch(/^[0-9a-f]{64}$/);
    });

    it('prevents two simultaneous POST /auth/reset-password requests from both consuming one reset token', async () => {
      await request(app).post('/auth/forgot-password').send({ email: userEmail });
      const verifyRes = await request(app)
        .post('/auth/verify-reset-otp')
        .send({ email: userEmail, otp: sentEmails[0].otp });
      expect(verifyRes.status).toBe(200);

      const token = verifyRes.body.resetToken;
      const [r1, r2] = await Promise.all([
        request(app)
          .post('/auth/reset-password')
          .send({ resetToken: token, password: 'ConcurrentPasswordA1!' }),
        request(app)
          .post('/auth/reset-password')
          .send({ resetToken: token, password: 'ConcurrentPasswordB2!' }),
      ]);

      const statuses = [r1.status, r2.status].sort((a, b) => a - b);
      expect(statuses).toEqual([200, 400]);

      // Restore known password and active mobile session for subsequent tests
      const winningPassword = r1.status === 200 ? 'ConcurrentPasswordA1!' : 'ConcurrentPasswordB2!';
      const loginRes = await request(app)
        .post('/auth/login')
        .set('X-Client-Platform', 'mobile')
        .send({ email: userEmail, password: winningPassword });
      expect(loginRes.status).toBe(200);
      userMobileToken = loginRes.body.sessionToken;
    });

    it('rolls back reset_completed_at and preserves active sessions when updatePasswordHash fails mid-transaction', async () => {
      const errSpy = vi.spyOn(console, 'error').mockImplementation(() => {});

      await request(app).post('/auth/forgot-password').send({ email: userEmail });
      const verifyRes = await request(app)
        .post('/auth/verify-reset-otp')
        .send({ email: userEmail, otp: sentEmails[0].otp });
      expect(verifyRes.status).toBe(200);

      const updateSpy = vi
        .spyOn(userRepository, 'updatePasswordHash')
        .mockRejectedValueOnce(new Error('Simulated DB failure in updatePasswordHash'));

      const failedReset = await request(app)
        .post('/auth/reset-password')
        .send({ resetToken: verifyRes.body.resetToken, password: 'ShouldRollBack123!' });
      expect(failedReset.status).toBe(500);
      expect(updateSpy).toHaveBeenCalledTimes(1);
      expect(errSpy).toHaveBeenCalled();

      // Transaction rolled back: reset_completed_at is still NULL
      const { rows } = await query(
        'SELECT reset_completed_at FROM password_reset_otps WHERE user_id = $1;',
        [userId]
      );
      expect(rows).toHaveLength(1);
      expect(rows[0].reset_completed_at).toBeNull();

      // Existing session was NOT revoked
      const meRes = await request(app)
        .get('/auth/me')
        .set('Authorization', `Bearer ${userMobileToken}`);
      expect(meRes.status).toBe(200);
    });

    it('rolls back password_hash and reset_completed_at when revokeAllForUser fails mid-transaction', async () => {
      const errSpy = vi.spyOn(console, 'error').mockImplementation(() => {});

      // Capture current password_hash before the failed reset attempt
      const beforeUser = await userRepository.findByEmail(userEmail);
      const originalHash = beforeUser.password_hash;

      await request(app).post('/auth/forgot-password').send({ email: userEmail });
      const verifyRes = await request(app)
        .post('/auth/verify-reset-otp')
        .send({ email: userEmail, otp: sentEmails[0].otp });
      expect(verifyRes.status).toBe(200);

      const revokeSpy = vi
        .spyOn(sessionRepository, 'revokeAllForUser')
        .mockRejectedValueOnce(new Error('Simulated DB failure in revokeAllForUser'));

      const failedReset = await request(app)
        .post('/auth/reset-password')
        .send({ resetToken: verifyRes.body.resetToken, password: 'ShouldAlsoRollBack1!' });
      expect(failedReset.status).toBe(500);
      expect(revokeSpy).toHaveBeenCalledTimes(1);
      expect(errSpy).toHaveBeenCalled();

      // Both password_hash update and reset_completed_at rolled back
      const afterUser = await userRepository.findByEmail(userEmail);
      expect(afterUser.password_hash).toBe(originalHash);

      const { rows } = await query(
        'SELECT reset_completed_at FROM password_reset_otps WHERE user_id = $1;',
        [userId]
      );
      expect(rows).toHaveLength(1);
      expect(rows[0].reset_completed_at).toBeNull();

      // Attempted rolled-back password does NOT work
      const badLogin = await request(app)
        .post('/auth/login')
        .set('X-Client-Platform', 'mobile')
        .send({ email: userEmail, password: 'ShouldAlsoRollBack1!' });
      expect(badLogin.status).toBe(401);
    });

    it('rejects expired reset tokens with 400 and leaves password and sessions intact', async () => {
      await request(app).post('/auth/forgot-password').send({ email: userEmail });
      const verifyRes = await request(app)
        .post('/auth/verify-reset-otp')
        .send({ email: userEmail, otp: sentEmails[0].otp });
      expect(verifyRes.status).toBe(200);

      // Backdate reset_token_expires_at in PostgreSQL to simulate expiry
      await query(
        `UPDATE password_reset_otps
         SET reset_token_expires_at = NOW() - INTERVAL '1 minute'
         WHERE user_id = $1;`,
        [userId]
      );

      const expiredReset = await request(app)
        .post('/auth/reset-password')
        .send({ resetToken: verifyRes.body.resetToken, password: 'ExpiredTokenPass1!' });
      expect(expiredReset.status).toBe(400);
      expect(expiredReset.body.error).toMatch(/invalid or has expired/i);

      const { rows } = await query(
        'SELECT reset_completed_at FROM password_reset_otps WHERE user_id = $1;',
        [userId]
      );
      expect(rows[0].reset_completed_at).toBeNull();

      const meRes = await request(app)
        .get('/auth/me')
        .set('Authorization', `Bearer ${userMobileToken}`);
      expect(meRes.status).toBe(200);
    });

    it('fails uniformly when OTP_PEPPER is missing without leaking account existence or creating OTPs', async () => {
      const errSpy = vi.spyOn(console, 'error').mockImplementation(() => {});
      delete process.env.OTP_PEPPER;

      const regForgot = await request(app)
        .post('/auth/forgot-password')
        .send({ email: userEmail });
      const unregForgot = await request(app)
        .post('/auth/forgot-password')
        .send({ email: unknownEmail });

      expect(regForgot.status).toBe(500);
      expect(unregForgot.status).toBe(500);
      expect(regForgot.body.error).toBe(unregForgot.body.error);
      expect(sentEmails).toHaveLength(0);

      const { rows } = await query(
        'SELECT id FROM password_reset_otps WHERE user_id = $1;',
        [userId]
      );
      expect(rows).toHaveLength(0);

      const regVerify = await request(app)
        .post('/auth/verify-reset-otp')
        .send({ email: userEmail, otp: '123456' });
      const unregVerify = await request(app)
        .post('/auth/verify-reset-otp')
        .send({ email: unknownEmail, otp: '123456' });

      expect(regVerify.status).toBe(500);
      expect(unregVerify.status).toBe(500);
      expect(regVerify.body.error).toBe(unregVerify.body.error);
      expect(errSpy).toHaveBeenCalled();
    });

    it('enforces per-IP rate limiting (429) on POST /auth/verify-reset-otp and POST /auth/reset-password', async () => {
      // /auth/verify-reset-otp allows 10 requests per 15 minutes
      for (let i = 0; i < 10; i++) {
        const res = await request(app)
          .post('/auth/verify-reset-otp')
          .send({ email: unknownEmail, otp: '123456' });
        expect(res.status).toBe(400);
      }
      const eleventhVerify = await request(app)
        .post('/auth/verify-reset-otp')
        .send({ email: unknownEmail, otp: '123456' });
      expect(eleventhVerify.status).toBe(429);
      expect(eleventhVerify.body.error).toMatch(/Too many verification attempts/i);

      // /auth/reset-password allows 10 requests per 15 minutes
      const fakeToken = 'a'.repeat(64);
      for (let i = 0; i < 10; i++) {
        const res = await request(app)
          .post('/auth/reset-password')
          .send({ resetToken: fakeToken, password: 'ValidPassword123!' });
        expect(res.status).toBe(400);
      }
      const eleventhReset = await request(app)
        .post('/auth/reset-password')
        .send({ resetToken: fakeToken, password: 'ValidPassword123!' });
      expect(eleventhReset.status).toBe(429);
      expect(eleventhReset.body.error).toMatch(/Too many password reset attempts/i);

      // Resetting limiters restores normal handling
      resetAuthRateLimiters();
      const afterReset = await request(app)
        .post('/auth/verify-reset-otp')
        .send({ email: unknownEmail, otp: '123456' });
      expect(afterReset.status).toBe(400);
    });

    it('rejects malformed inputs, out-of-bounds passwords, and oversized request bodies', async () => {
      // Missing / invalid email
      const missingEmail = await request(app).post('/auth/forgot-password').send({});
      expect(missingEmail.status).toBe(400);

      // Malformed OTPs (5 digits, 7 digits, letters, numeric type)
      for (const badOtp of ['12345', '1234567', 'abcdef', 123456]) {
        const res = await request(app)
          .post('/auth/verify-reset-otp')
          .send({ email: userEmail, otp: badOtp });
        expect(res.status).toBe(400);
      }

      // Malformed reset tokens
      for (const badToken of ['short', 'z'.repeat(64), '']) {
        const res = await request(app)
          .post('/auth/reset-password')
          .send({ resetToken: badToken, password: 'ValidPassword123!' });
        expect(res.status).toBe(400);
      }

      // Password length boundaries (< 8 and > 100)
      const validHexToken = 'b'.repeat(64);
      const tooShort = await request(app)
        .post('/auth/reset-password')
        .send({ resetToken: validHexToken, password: '1234567' });
      expect(tooShort.status).toBe(400);

      const tooLong = await request(app)
        .post('/auth/reset-password')
        .send({ resetToken: validHexToken, password: 'A'.repeat(101) });
      expect(tooLong.status).toBe(400);

      // Oversized JSON payload (> 100kb express.json default limit)
      const errSpy = vi.spyOn(console, 'error').mockImplementation(() => {});
      const oversized = await request(app)
        .post('/auth/forgot-password')
        .send({ email: userEmail, padding: 'x'.repeat(150 * 1024) });
      expect([400, 413]).toContain(oversized.status);
      errSpy.mockRestore();
    });
  });
});
