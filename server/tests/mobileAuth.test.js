const request = require('supertest');
const app = require('../src/app');
const { query, close } = require('../src/config/db');
const authService = require('../src/services/authService');
const { resetAuthRateLimiters } = require('../src/middleware/rateLimit');

describe('Milestone M1 Stage 1: Mobile Auth, Rate Limiting & Timezone Validation', () => {
  const uniqueSuffix = Date.now();
  const mobileUser = {
    email: `mobile_student_${uniqueSuffix}@college.edu`,
    password: 'Password123!',
    timezone: 'America/New_York',
  };
  const defaultTzUser = {
    email: `default_tz_${uniqueSuffix}@college.edu`,
    password: 'Password123!',
  };
  const webRegressionUser = {
    email: `web_reg_${uniqueSuffix}@college.edu`,
    password: 'Password123!',
  };

  let activeMobileToken = null;

  beforeEach(() => {
    resetAuthRateLimiters();
  });

  afterAll(async () => {
    resetAuthRateLimiters();
    await query('DELETE FROM users WHERE email IN ($1, $2, $3);', [
      mobileUser.email.toLowerCase(),
      defaultTzUser.email.toLowerCase(),
      webRegressionUser.email.toLowerCase(),
    ]);
    await close();
  });

  describe('1. Mobile Authentication & Bearer Session Lifecycle', () => {
    it('mobile signup returns sessionToken, expiresAt, user, Cache-Control: no-store, and no cookie', async () => {
      const logSpies = [
        vi.spyOn(console, 'log').mockImplementation(() => {}),
        vi.spyOn(console, 'info').mockImplementation(() => {}),
        vi.spyOn(console, 'warn').mockImplementation(() => {}),
        vi.spyOn(console, 'error').mockImplementation(() => {}),
      ];

      try {
        const res = await request(app)
          .post('/auth/signup')
          .set('X-Client-Platform', 'mobile')
          .send(mobileUser);

        expect(res.status).toBe(201);
        expect(res.body.message).toBe('Account created successfully');
        expect(res.body.user.email).toBe(mobileUser.email.toLowerCase());
        expect(res.body.user.timezone).toBe('America/New_York');
        expect(res.body.user).not.toHaveProperty('password_hash');
        expect(typeof res.body.sessionToken).toBe('string');
        expect(res.body.sessionToken.length).toBe(64);
        expect(res.body.expiresAt).toBeDefined();

        // No browser cookie set for mobile responses
        expect(res.headers['set-cookie']).toBeUndefined();

        // Cache-Control: no-store required on mobile auth responses
        expect(res.headers['cache-control']).toContain('no-store');
        expect(res.headers['pragma']).toBe('no-cache');

        activeMobileToken = res.body.sessionToken;

        // Verify raw token is NOT stored in PostgreSQL; only SHA-256 hash is stored
        const { rows: rawMatch } = await query('SELECT id FROM sessions WHERE token_hash = $1;', [
          activeMobileToken,
        ]);
        expect(rawMatch).toHaveLength(0);

        const expectedHash = authService.hashToken(activeMobileToken);
        const { rows: hashMatch } = await query('SELECT id FROM sessions WHERE token_hash = $1;', [
          expectedHash,
        ]);
        expect(hashMatch).toHaveLength(1);

        // Verify raw token was never logged
        for (const spy of logSpies) {
          const allOutput = spy.mock.calls.flat().map(String).join(' ');
          expect(allOutput).not.toContain(activeMobileToken);
        }
      } finally {
        logSpies.forEach((spy) => spy.mockRestore());
      }
    });

    it('returned Bearer token accesses GET /auth/me', async () => {
      const res = await request(app)
        .get('/auth/me')
        .set('Authorization', `Bearer ${activeMobileToken}`);

      expect(res.status).toBe(200);
      expect(res.body.user.email).toBe(mobileUser.email.toLowerCase());
      expect(res.body.user.timezone).toBe('America/New_York');
    });

    it('mobile login returns fresh sessionToken, Cache-Control: no-store, and no cookie', async () => {
      const res = await request(app)
        .post('/auth/login')
        .set('X-Client-Platform', 'mobile')
        .send({ email: mobileUser.email, password: mobileUser.password });

      expect(res.status).toBe(200);
      expect(res.body.message).toBe('Logged in successfully');
      expect(res.body.user.email).toBe(mobileUser.email.toLowerCase());
      expect(typeof res.body.sessionToken).toBe('string');
      expect(res.body.sessionToken.length).toBe(64);
      expect(res.body.sessionToken).not.toBe(activeMobileToken);
      expect(res.body.expiresAt).toBeDefined();
      expect(res.headers['set-cookie']).toBeUndefined();
      expect(res.headers['cache-control']).toContain('no-store');

      activeMobileToken = res.body.sessionToken;
    });

    it('mobile logout revokes the Bearer session and subsequent /auth/me fails with 401', async () => {
      const logoutRes = await request(app)
        .post('/auth/logout')
        .set('X-Client-Platform', 'mobile')
        .set('Authorization', `Bearer ${activeMobileToken}`);

      expect(logoutRes.status).toBe(200);
      expect(logoutRes.body.message).toBe('Logged out successfully');
      expect(logoutRes.headers['set-cookie']).toBeUndefined();

      const meRes = await request(app)
        .get('/auth/me')
        .set('Authorization', `Bearer ${activeMobileToken}`);

      expect(meRes.status).toBe(401);
      expect(meRes.body.error).toContain('expired or is invalid');
    });

    it('expired Bearer token cannot access protected routes', async () => {
      const loginRes = await request(app)
        .post('/auth/login')
        .set('X-Client-Platform', 'mobile')
        .send({ email: mobileUser.email, password: mobileUser.password });

      const token = loginRes.body.sessionToken;
      const tokenHash = authService.hashToken(token);

      // Force session expiry in PostgreSQL
      await query("UPDATE sessions SET expires_at = NOW() - INTERVAL '5 minutes' WHERE token_hash = $1;", [
        tokenHash,
      ]);

      const meRes = await request(app)
        .get('/auth/me')
        .set('Authorization', `Bearer ${token}`);

      expect(meRes.status).toBe(401);
      expect(meRes.body.error).toContain('expired or is invalid');
    });
  });

  describe('2. Signup Timezone Validation', () => {
    it('rejects invalid IANA timezone with 400 Bad Request', async () => {
      const res = await request(app)
        .post('/auth/signup')
        .set('X-Client-Platform', 'mobile')
        .send({
          email: `invalid_tz_${uniqueSuffix}@college.edu`,
          password: 'Password123!',
          timezone: 'Not/A_Real_Timezone',
        });

      expect(res.status).toBe(400);
      expect(res.body.error).toBe('Validation failed');
    });

    it('uses default Asia/Kolkata when timezone is omitted', async () => {
      const res = await request(app)
        .post('/auth/signup')
        .set('X-Client-Platform', 'mobile')
        .send(defaultTzUser);

      expect(res.status).toBe(201);
      expect(res.body.user.timezone).toBe('Asia/Kolkata');
    });

    it('preserves web signup cookie behavior without exposing sessionToken', async () => {
      const res = await request(app)
        .post('/auth/signup')
        .send(webRegressionUser);

      expect(res.status).toBe(201);
      expect(res.body.user.timezone).toBe('Asia/Kolkata');
      expect(res.body).not.toHaveProperty('sessionToken');
      expect(res.headers['set-cookie']).toBeDefined();
    });
  });

  describe('3. Auth Endpoint Rate Limiting', () => {
    it('allows requests below login limit and returns 429 JSON when limit is exceeded', async () => {
      // Default login limit is 10 per window; send 10 requests (below/at limit)
      for (let i = 0; i < 10; i++) {
        const res = await request(app)
          .post('/auth/login')
          .send({ email: 'rate_limit_check@college.edu', password: 'WrongPassword123!' });
        expect(res.status).toBe(401);
      }

      // 11th request must be rate-limited with 429 JSON
      const blockedRes = await request(app)
        .post('/auth/login')
        .send({ email: 'rate_limit_check@college.edu', password: 'WrongPassword123!' });

      expect(blockedRes.status).toBe(429);
      expect(blockedRes.body).toHaveProperty('error');
      expect(blockedRes.body.error).toMatch(/too many login attempts/i);

      // Unrelated endpoints (/health) must remain completely unaffected
      const healthRes = await request(app).get('/health');
      expect(healthRes.status).toBe(200);
      expect(healthRes.body.status).toBe('ok');
    });

    it('rate limits POST /auth/signup independently of login', async () => {
      for (let i = 0; i < 10; i++) {
        const res = await request(app)
          .post('/auth/signup')
          .send({ email: 'not-an-email', password: 'short' });
        expect(res.status).toBe(400);
      }

      const blockedRes = await request(app)
        .post('/auth/signup')
        .send({ email: 'not-an-email', password: 'short' });

      expect(blockedRes.status).toBe(429);
      expect(blockedRes.body.error).toMatch(/too many signup attempts/i);
    });

    it('rate limits POST /auth/google independently after exceeding its configured limit', async () => {
      // Default googleAuthLimiter limit is 15 per 15-minute window
      for (let i = 0; i < 15; i++) {
        const res = await request(app)
          .post('/auth/google')
          .send({ idToken: '' });
        expect(res.status).toBe(400);
      }

      const blockedRes = await request(app)
        .post('/auth/google')
        .send({ idToken: '' });

      expect(blockedRes.status).toBe(429);
      expect(blockedRes.body).toHaveProperty('error');
      expect(blockedRes.body.error).toMatch(/too many google authentication attempts/i);
    });
  });
});
