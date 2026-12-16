const crypto = require('crypto');
const { query, withTransaction, close } = require('../src/config/db');
const otpCrypto = require('../src/utils/otpCrypto');
const otpRepository = require('../src/repositories/passwordResetOtpRepository');
const userRepository = require('../src/repositories/userRepository');
const sessionRepository = require('../src/repositories/sessionRepository');

const TEST_PEPPER = 'm35_test_only_otp_pepper_do_not_use_in_production_64chars_012345';

describe('Stage M3.5.1: Migration 011, OTP Cryptography & Password Reset OTP Repository', () => {
  const ts = Date.now();
  const emailA = `m351_user_a_${ts}@college.edu`;
  const emailB = `m351_user_b_${ts}@college.edu`;
  let userAId = null;
  let userBId = null;
  const originalPepper = process.env.OTP_PEPPER;

  beforeAll(async () => {
    process.env.OTP_PEPPER = TEST_PEPPER;

    const userA = await userRepository.create({
      email: emailA,
      displayName: 'M351 User A',
      passwordHash: 'initial_hash_a',
      timezone: 'Asia/Kolkata',
    });
    const userB = await userRepository.create({
      email: emailB,
      displayName: 'M351 User B',
      passwordHash: null, // Google OAuth-only account
      timezone: 'Asia/Kolkata',
    });
    userAId = userA.id;
    userBId = userB.id;
  });

  beforeEach(() => {
    process.env.OTP_PEPPER = TEST_PEPPER;
  });

  afterEach(async () => {
    vi.restoreAllMocks();
    await query('DELETE FROM password_reset_otps WHERE user_id IN ($1, $2);', [
      userAId,
      userBId,
    ]);
    await query('DELETE FROM sessions WHERE user_id IN ($1, $2);', [
      userAId,
      userBId,
    ]);
  });

  afterAll(async () => {
    if (originalPepper === undefined) {
      delete process.env.OTP_PEPPER;
    } else {
      process.env.OTP_PEPPER = originalPepper;
    }
    await query('DELETE FROM users WHERE id IN ($1, $2);', [userAId, userBId]);
    await close();
  });

  describe('1. Unit Tests — OTP Cryptography (otpCrypto.js)', () => {
    it('generates 6-digit CSPRNG OTPs in valid range and preserves leading zeroes', () => {
      for (let i = 0; i < 25; i++) {
        const otp = otpCrypto.generateOtp();
        expect(otp).toMatch(/^\d{6}$/);
        const num = Number(otp);
        expect(num).toBeGreaterThanOrEqual(0);
        expect(num).toBeLessThan(1_000_000);
      }

      const randomIntSpy = vi.spyOn(crypto, 'randomInt').mockReturnValueOnce(42);
      expect(otpCrypto.generateOtp()).toBe('000042');
      expect(randomIntSpy).toHaveBeenCalledWith(0, 1_000_000);
    });

    it('generates unique 16-byte salts, hashes with HMAC-SHA256, and verifies using timingSafeEqual', () => {
      const salt1 = otpCrypto.generateSalt();
      const salt2 = otpCrypto.generateSalt();
      expect(salt1).toMatch(/^[0-9a-f]{32}$/);
      expect(salt2).toMatch(/^[0-9a-f]{32}$/);
      expect(salt1).not.toBe(salt2);

      const hash1 = otpCrypto.computeOtpHash('048291', salt1);
      const hash2 = otpCrypto.computeOtpHash('048291', salt2);
      expect(hash1).toMatch(/^[0-9a-f]{64}$/);
      expect(hash1).not.toBe(hash2);
      expect(hash1).not.toContain('048291');

      const timingSpy = vi.spyOn(crypto, 'timingSafeEqual');
      expect(otpCrypto.verifyOtpHash('048291', salt1, hash1)).toBe(true);
      expect(otpCrypto.verifyOtpHash('999999', salt1, hash1)).toBe(false);
      expect(timingSpy).toHaveBeenCalledTimes(2);
      expect(otpCrypto.verifyOtpHash('048291', salt1, 'not-a-hex-hash')).toBe(false);
    });

    it('requires dedicated OTP_PEPPER and never silently falls back to SESSION_SECRET', () => {
      delete process.env.OTP_PEPPER;
      process.env.SESSION_SECRET = 'some_session_secret_should_never_be_used';

      expect(() => otpCrypto.getOtpPepper()).toThrow(/OTP_PEPPER/);
      expect(() => otpCrypto.computeOtpHash('123456', otpCrypto.generateSalt())).toThrow(
        /OTP_PEPPER/
      );
    });

    it('generates 256-bit reset tokens and deterministic SHA-256 hashes', () => {
      const token1 = otpCrypto.generateResetToken();
      const token2 = otpCrypto.generateResetToken();
      expect(token1).toMatch(/^[0-9a-f]{64}$/);
      expect(token2).toMatch(/^[0-9a-f]{64}$/);
      expect(token1).not.toBe(token2);

      const hash = otpCrypto.hashResetToken(token1);
      expect(hash).toMatch(/^[0-9a-f]{64}$/);
      expect(hash).not.toBe(token1);
      expect(otpCrypto.hashResetToken(token1)).toBe(hash);
    });
  });

  describe('2. PostgreSQL Integration Tests — Migration 011 & OTP Repository', () => {
    it('verifies Migration 011 ledger entry, columns, constraints, and indexes', async () => {
      const { rows: ledger } = await query(
        `SELECT name FROM schema_migrations WHERE name = '011_create_password_reset_otps.sql';`
      );
      expect(ledger).toHaveLength(1);

      const { rows: cols } = await query(
        `SELECT column_name FROM information_schema.columns WHERE table_name = 'password_reset_otps';`
      );
      const colNames = cols.map((c) => c.column_name);
      expect(colNames).toEqual(
        expect.arrayContaining([
          'id',
          'user_id',
          'otp_salt',
          'otp_hash',
          'attempts',
          'max_attempts',
          'expires_at',
          'used_at',
          'reset_token_hash',
          'reset_token_expires_at',
          'reset_completed_at',
          'created_at',
        ])
      );
      expect(colNames).not.toContain('otp');
      expect(colNames).not.toContain('raw_otp');
      expect(colNames).not.toContain('reset_token');

      const { rows: indexes } = await query(
        `SELECT indexname FROM pg_indexes WHERE tablename = 'password_reset_otps';`
      );
      expect(indexes.map((r) => r.indexname)).toEqual(
        expect.arrayContaining([
          'idx_password_reset_otps_user_active',
          'idx_password_reset_otps_reset_token_active',
          'idx_password_reset_otps_expires_at',
        ])
      );
    });

    it('creates OTP with 15m expiry, 5 max attempts, and invalidates prior active OTPs for same user only', async () => {
      const saltA1 = otpCrypto.generateSalt();
      const otpA1 = '001234';
      const recA1 = await otpRepository.createOtpRecord({
        userId: userAId,
        otpSalt: saltA1,
        otpHash: otpCrypto.computeOtpHash(otpA1, saltA1),
      });

      const saltB1 = otpCrypto.generateSalt();
      const recB1 = await otpRepository.createOtpRecord({
        userId: userBId,
        otpSalt: saltB1,
        otpHash: otpCrypto.computeOtpHash('654321', saltB1),
      });

      expect(recA1.user_id).toBe(userAId);
      expect(recA1.attempts).toBe(0);
      expect(recA1.max_attempts).toBe(5);
      const ttlMs = new Date(recA1.expires_at).getTime() - new Date(recA1.created_at).getTime();
      expect(ttlMs).toBeGreaterThanOrEqual(14.5 * 60 * 1000);
      expect(ttlMs).toBeLessThanOrEqual(15.5 * 60 * 1000);

      // Issuing a new OTP for User A invalidates User A's first OTP but keeps User B's OTP active
      const saltA2 = otpCrypto.generateSalt();
      const recA2 = await otpRepository.createOtpRecord({
        userId: userAId,
        otpSalt: saltA2,
        otpHash: otpCrypto.computeOtpHash('987654', saltA2),
      });

      const { rows: oldA } = await query(
        'SELECT used_at FROM password_reset_otps WHERE id = $1;',
        [recA1.id]
      );
      expect(oldA[0].used_at).not.toBeNull();

      const activeA = await otpRepository.findActiveOtpForUser(userAId);
      const activeB = await otpRepository.findActiveOtpForUser(userBId);
      expect(activeA.id).toBe(recA2.id);
      expect(activeB.id).toBe(recB1.id);
    });

    it('enforces max 5 failed attempts, invalidates OTP on 5th failure, and rejects expired/used OTPs', async () => {
      const salt = otpCrypto.generateSalt();
      const otp = '456789';
      await otpRepository.createOtpRecord({
        userId: userAId,
        otpSalt: salt,
        otpHash: otpCrypto.computeOtpHash(otp, salt),
      });

      for (let i = 1; i <= 4; i++) {
        const res = await otpRepository.verifyAndConsumeOtp({
          userId: userAId,
          candidateOtp: '000000',
        });
        expect(res).toMatchObject({ ok: false, reason: 'invalid', attempts: i, maxAttempts: 5 });
      }

      // 5th failure exhausts attempts and invalidates OTP
      const fifth = await otpRepository.verifyAndConsumeOtp({
        userId: userAId,
        candidateOtp: '000000',
      });
      expect(fifth).toMatchObject({ ok: false, reason: 'max_attempts', attempts: 5 });

      // Even the correct OTP is now rejected because used_at is set
      const afterLockout = await otpRepository.verifyAndConsumeOtp({
        userId: userAId,
        candidateOtp: otp,
      });
      expect(afterLockout).toMatchObject({ ok: false, reason: 'not_found' });

      // Expired OTP rejection
      const expSalt = otpCrypto.generateSalt();
      const expOtp = '112233';
      const expRec = await otpRepository.createOtpRecord({
        userId: userAId,
        otpSalt: expSalt,
        otpHash: otpCrypto.computeOtpHash(expOtp, expSalt),
      });
      await query(
        `UPDATE password_reset_otps
         SET created_at = NOW() - INTERVAL '20 minutes',
             expires_at = NOW() - INTERVAL '5 minutes'
         WHERE id = $1;`,
        [expRec.id]
      );
      const expRes = await otpRepository.verifyAndConsumeOtp({
        userId: userAId,
        candidateOtp: expOtp,
      });
      expect(expRes).toMatchObject({ ok: false, reason: 'expired' });
    });

    it('consumes OTP once, persists only hashed 10m reset token, and enforces single-use reset consumption', async () => {
      const salt = otpCrypto.generateSalt();
      const otp = '007788';
      const created = await otpRepository.createOtpRecord({
        userId: userAId,
        otpSalt: salt,
        otpHash: otpCrypto.computeOtpHash(otp, salt),
      });

      const verified = await otpRepository.verifyAndConsumeOtp({
        userId: userAId,
        candidateOtp: otp,
      });
      expect(verified.ok).toBe(true);
      expect(verified.resetToken).toMatch(/^[0-9a-f]{64}$/);

      // Verify raw reset token is NOT stored; only its SHA-256 hash is persisted
      const expectedHash = otpCrypto.hashResetToken(verified.resetToken);
      const { rows } = await query(
        'SELECT used_at, reset_token_hash, reset_token_expires_at, reset_completed_at FROM password_reset_otps WHERE id = $1;',
        [created.id]
      );
      expect(rows[0].used_at).not.toBeNull();
      expect(rows[0].reset_token_hash).toBe(expectedHash);
      expect(rows[0].reset_token_hash).not.toBe(verified.resetToken);
      expect(rows[0].reset_completed_at).toBeNull();

      const resetTtlMs =
        new Date(rows[0].reset_token_expires_at).getTime() - new Date(rows[0].used_at).getTime();
      expect(resetTtlMs).toBeGreaterThanOrEqual(9.5 * 60 * 1000);
      expect(resetTtlMs).toBeLessThanOrEqual(10.5 * 60 * 1000);

      // Reusing OTP fails
      const replayOtp = await otpRepository.verifyAndConsumeOtp({
        userId: userAId,
        candidateOtp: otp,
      });
      expect(replayOtp.ok).toBe(false);

      // Validating & consuming reset token inside transaction with password update + session revocation
      const validRow = await otpRepository.findValidResetToken(expectedHash);
      expect(validRow).not.toBeNull();
      expect(validRow.user_id).toBe(userAId);

      await sessionRepository.create({
        userId: userAId,
        tokenHash: otpCrypto.hashResetToken(otpCrypto.generateResetToken()),
        expiresAt: new Date(Date.now() + 3600 * 1000),
      });

      await withTransaction(async (client) => {
        const consumed = await otpRepository.consumeResetToken(expectedHash, client);
        expect(consumed).not.toBeNull();
        expect(consumed.user_id).toBe(userAId);
        await userRepository.updatePasswordHash(userAId, 'new_bcrypt_hash_placeholder', client);
        const revoked = await sessionRepository.revokeAllForUser(userAId, client);
        expect(revoked).toHaveLength(1);
      });

      // Second consumption fails (single-use)
      const secondConsume = await otpRepository.consumeResetToken(expectedHash);
      expect(secondConsume).toBeNull();
      expect(await otpRepository.findValidResetToken(expectedHash)).toBeNull();
    });

    it('cleans up old expired/completed records while preserving active records', async () => {
      const oldSalt = otpCrypto.generateSalt();
      const oldRec = await otpRepository.createOtpRecord({
        userId: userAId,
        otpSalt: oldSalt,
        otpHash: otpCrypto.computeOtpHash('121212', oldSalt),
      });
      await query(
        `UPDATE password_reset_otps
         SET created_at = NOW() - INTERVAL '48 hours',
             expires_at = NOW() - INTERVAL '47 hours',
             used_at = NOW() - INTERVAL '47 hours'
         WHERE id = $1;`,
        [oldRec.id]
      );

      const activeSalt = otpCrypto.generateSalt();
      const activeRec = await otpRepository.createOtpRecord({
        userId: userBId,
        otpSalt: activeSalt,
        otpHash: otpCrypto.computeOtpHash('343434', activeSalt),
      });

      const deletedCount = await otpRepository.cleanupExpiredRecords({ olderThanHours: 24 });
      expect(deletedCount).toBeGreaterThanOrEqual(1);

      const stillActive = await otpRepository.findActiveOtpForUser(userBId);
      expect(stillActive.id).toBe(activeRec.id);
    });
  });

  describe('3. Real PostgreSQL Concurrency Tests (FOR UPDATE Row Locking)', () => {
    it('prevents two simultaneous valid OTP verifications from both consuming one OTP', async () => {
      const salt = otpCrypto.generateSalt();
      const otp = '556677';
      await otpRepository.createOtpRecord({
        userId: userAId,
        otpSalt: salt,
        otpHash: otpCrypto.computeOtpHash(otp, salt),
      });

      const [r1, r2] = await Promise.all([
        otpRepository.verifyAndConsumeOtp({ userId: userAId, candidateOtp: otp }),
        otpRepository.verifyAndConsumeOtp({ userId: userAId, candidateOtp: otp }),
      ]);

      const successes = [r1, r2].filter((r) => r.ok);
      const failures = [r1, r2].filter((r) => !r.ok);
      expect(successes).toHaveLength(1);
      expect(failures).toHaveLength(1);
    });

    it('serializes concurrent failed OTP attempts without losing increments', async () => {
      const salt = otpCrypto.generateSalt();
      const created = await otpRepository.createOtpRecord({
        userId: userAId,
        otpSalt: salt,
        otpHash: otpCrypto.computeOtpHash('889900', salt),
      });

      const results = await Promise.all([
        otpRepository.verifyAndConsumeOtp({ userId: userAId, candidateOtp: '111111' }),
        otpRepository.verifyAndConsumeOtp({ userId: userAId, candidateOtp: '222222' }),
        otpRepository.verifyAndConsumeOtp({ userId: userAId, candidateOtp: '333333' }),
        otpRepository.verifyAndConsumeOtp({ userId: userAId, candidateOtp: '444444' }),
      ]);

      expect(results.every((r) => !r.ok)).toBe(true);
      const { rows } = await query(
        'SELECT attempts, used_at FROM password_reset_otps WHERE id = $1;',
        [created.id]
      );
      expect(rows[0].attempts).toBe(4);
      expect(rows[0].used_at).toBeNull();
    });

    it('prevents two simultaneous consumeResetToken calls from both succeeding', async () => {
      const salt = otpCrypto.generateSalt();
      const otp = '334455';
      await otpRepository.createOtpRecord({
        userId: userAId,
        otpSalt: salt,
        otpHash: otpCrypto.computeOtpHash(otp, salt),
      });

      const verified = await otpRepository.verifyAndConsumeOtp({
        userId: userAId,
        candidateOtp: otp,
      });
      const resetHash = otpCrypto.hashResetToken(verified.resetToken);

      const [c1, c2] = await Promise.all([
        otpRepository.consumeResetToken(resetHash),
        otpRepository.consumeResetToken(resetHash),
      ]);

      const successes = [c1, c2].filter(Boolean);
      expect(successes).toHaveLength(1);
    });

    it('enforces atomic resend cooldown under concurrent createOtpRecordWithCooldown calls without invalidating the winner', async () => {
      const salt1 = otpCrypto.generateSalt();
      const salt2 = otpCrypto.generateSalt();
      const hash1 = otpCrypto.computeOtpHash('111222', salt1);
      const hash2 = otpCrypto.computeOtpHash('333444', salt2);

      const [r1, r2] = await Promise.all([
        otpRepository.createOtpRecordWithCooldown({
          userId: userAId,
          otpSalt: salt1,
          otpHash: hash1,
          cooldownMs: 60 * 1000,
        }),
        otpRepository.createOtpRecordWithCooldown({
          userId: userAId,
          otpSalt: salt2,
          otpHash: hash2,
          cooldownMs: 60 * 1000,
        }),
      ]);

      const createdResults = [r1, r2].filter((r) => r.created);
      const cooledResults = [r1, r2].filter((r) => !r.created && r.cooldownActive);
      expect(createdResults).toHaveLength(1);
      expect(cooledResults).toHaveLength(1);
      expect(cooledResults[0].record).toBeNull();

      // Only 1 active OTP row exists and the winning OTP was NOT invalidated
      const { rows } = await query(
        'SELECT id, used_at FROM password_reset_otps WHERE user_id = $1;',
        [userAId]
      );
      expect(rows).toHaveLength(1);
      expect(rows[0].id).toBe(createdResults[0].record.id);
      expect(rows[0].used_at).toBeNull();

      // Once created_at is older than cooldownMs, a new OTP is issued and the old one is invalidated
      await query(
        `UPDATE password_reset_otps
         SET created_at = NOW() - INTERVAL '65 seconds'
         WHERE id = $1;`,
        [createdResults[0].record.id]
      );

      const salt3 = otpCrypto.generateSalt();
      const afterCooldown = await otpRepository.createOtpRecordWithCooldown({
        userId: userAId,
        otpSalt: salt3,
        otpHash: otpCrypto.computeOtpHash('555666', salt3),
        cooldownMs: 60 * 1000,
      });
      expect(afterCooldown.created).toBe(true);
      expect(afterCooldown.cooldownActive).toBe(false);
      expect(afterCooldown.record.id).not.toBe(createdResults[0].record.id);

      const { rows: oldRows } = await query(
        'SELECT used_at FROM password_reset_otps WHERE id = $1;',
        [createdResults[0].record.id]
      );
      expect(oldRows[0].used_at).not.toBeNull();
    });
  });
});
