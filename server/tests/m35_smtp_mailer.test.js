const request = require('supertest');
const nodemailer = require('nodemailer');
const app = require('../src/app');
const { query, close } = require('../src/config/db');
const {
  BRAND_PRIMARY,
  renderPasswordResetOtpEmail,
} = require('../src/services/emailTemplates');
const {
  SMTP_CONNECTION_TIMEOUT_MS,
  SMTP_GREETING_TIMEOUT_MS,
  SMTP_SOCKET_TIMEOUT_MS,
  isSmtpConfigured,
  createSmtpEmailSender,
  verifySmtpConnection,
  _resetTransporterForTesting,
} = require('../src/config/mailer');
const passwordRecoveryService = require('../src/services/passwordRecoveryService');
const { resetAuthRateLimiters } = require('../src/middleware/rateLimit');

const TEST_PEPPER = 'm353_test_only_otp_pepper_do_not_use_in_production_64chars_54321';
const SMTP_ENV_KEYS = [
  'SMTP_HOST',
  'SMTP_PORT',
  'SMTP_SECURE',
  'SMTP_USER',
  'SMTP_PASS',
  'SMTP_FROM',
];

function snapshotEnv(keys) {
  const snap = {};
  for (const key of keys) {
    snap[key] = process.env[key];
  }
  return snap;
}

function restoreEnv(snap) {
  for (const [key, val] of Object.entries(snap)) {
    if (val === undefined) {
      delete process.env[key];
    } else {
      process.env[key] = val;
    }
  }
}

function clearSmtpEnv() {
  for (const key of SMTP_ENV_KEYS) {
    delete process.env[key];
  }
}

describe('Stage M3.5.3: Nodemailer SMTP Adapter, Email Templates & Logging Hygiene', () => {
  const originalEnv = snapshotEnv([...SMTP_ENV_KEYS, 'OTP_PEPPER']);
  const ts = Date.now();
  const e2eEmail = `m353_smtp_user_${ts}@college.edu`;
  let e2eUserId = null;

  beforeAll(async () => {
    process.env.OTP_PEPPER = TEST_PEPPER;
    resetAuthRateLimiters();

    const signupRes = await request(app)
      .post('/auth/signup')
      .set('X-Client-Platform', 'mobile')
      .send({
        displayName: 'SMTP Test Student',
        email: e2eEmail,
        password: 'InitialPassword123!',
      });
    expect(signupRes.status).toBe(201);
    e2eUserId = signupRes.body.user.id;
  });

  beforeEach(() => {
    clearSmtpEnv();
    process.env.OTP_PEPPER = TEST_PEPPER;
    _resetTransporterForTesting();
    passwordRecoveryService._resetEmailSenderForTesting();
    resetAuthRateLimiters();
  });

  afterEach(async () => {
    vi.restoreAllMocks();
    clearSmtpEnv();
    _resetTransporterForTesting();
    passwordRecoveryService._resetEmailSenderForTesting();
    await query('DELETE FROM password_reset_otps WHERE user_id = $1;', [e2eUserId]);
  });

  afterAll(async () => {
    restoreEnv(originalEnv);
    await query('DELETE FROM users WHERE id = $1;', [e2eUserId]);
    await close();
  });

  describe('1. Password Recovery Email Templates (emailTemplates.js)', () => {
    it('renders subject, prominent OTP, dynamic expiry, personalized greeting, branding, and ignore notice', () => {
      const rendered = renderPasswordResetOtpEmail({
        displayName: 'Kaustav Ghosh',
        otp: '048291',
        expiresMinutes: 15,
      });

      expect(rendered.subject).toBe('Your Kheyal password reset code');
      expect(rendered.text).toContain('Hi Kaustav Ghosh,');
      expect(rendered.text).toContain('048291');
      expect(rendered.text).toContain('15 minutes');
      expect(rendered.text).toMatch(/did not request a password reset/i);

      expect(rendered.html).toContain('Hi Kaustav Ghosh,');
      expect(rendered.html).toContain('048291');
      expect(rendered.html).toContain('15 minutes');
      expect(rendered.html).toContain(BRAND_PRIMARY);
      expect(rendered.html).toContain('#00426B');
      expect(rendered.html).toMatch(/did not request a password reset/i);

      // Uses supplied expiresMinutes rather than hardcoding 15
      const customExpiry = renderPasswordResetOtpEmail({
        displayName: 'Asha',
        otp: '112233',
        expiresMinutes: 1,
      });
      expect(customExpiry.text).toContain('1 minute ');
      expect(customExpiry.html).toContain('1 minute');
      expect(customExpiry.text).not.toContain('15 minutes');
    });

    it('uses a safe fallback greeting when displayName is missing or blank', () => {
      for (const emptyName of [null, undefined, '', '   ']) {
        const rendered = renderPasswordResetOtpEmail({
          displayName: emptyName,
          otp: '654321',
          expiresMinutes: 15,
        });
        expect(rendered.text).toContain('Hi there,');
        expect(rendered.html).toContain('Hi there,');
      }
    });

    it('escapes HTML metacharacters in malicious display names to prevent HTML injection', () => {
      const maliciousName = `<script>alert("xss")</script> & 'Bob'`;
      const rendered = renderPasswordResetOtpEmail({
        displayName: maliciousName,
        otp: '998877',
        expiresMinutes: 15,
      });

      expect(rendered.html).not.toContain('<script>');
      expect(rendered.html).not.toContain('</script>');
      expect(rendered.html).toContain(
        '&lt;script&gt;alert(&quot;xss&quot;)&lt;/script&gt; &amp; &#39;Bob&#39;'
      );
    });
  });

  describe('2. SMTP Configuration Validation (config/mailer.js)', () => {
    it('rejects missing required SMTP_HOST or SMTP_FROM', () => {
      expect(isSmtpConfigured()).toBe(false);

      process.env.SMTP_HOST = 'smtp.example.com';
      expect(isSmtpConfigured()).toBe(false);

      delete process.env.SMTP_HOST;
      process.env.SMTP_FROM = '"Kheyal" <no-reply@kheyal.app>';
      expect(isSmtpConfigured()).toBe(false);
    });

    it('supports unauthenticated local SMTP relays and defaults port to 587 with secure=false', async () => {
      process.env.SMTP_HOST = '127.0.0.1';
      process.env.SMTP_FROM = '"Kheyal" <no-reply@kheyal.app>';
      expect(isSmtpConfigured()).toBe(true);

      let capturedOptions = null;
      const sendMail = vi.fn().mockResolvedValue({ messageId: 'local-1' });
      const sender = createSmtpEmailSender({
        transporterFactory: (opts) => {
          capturedOptions = opts;
          return { sendMail };
        },
      });

      await sender({
        to: 'student@college.edu',
        displayName: 'Student',
        otp: '123456',
        expiresMinutes: 15,
      });

      expect(capturedOptions).toEqual({
        host: '127.0.0.1',
        port: 587,
        secure: false,
        connectionTimeout: SMTP_CONNECTION_TIMEOUT_MS,
        greetingTimeout: SMTP_GREETING_TIMEOUT_MS,
        socketTimeout: SMTP_SOCKET_TIMEOUT_MS,
      });
      expect(capturedOptions.auth).toBeUndefined();
    });

    it('derives secure=true for port 465 and respects explicit SMTP_SECURE overrides', async () => {
      process.env.SMTP_HOST = 'smtp.example.com';
      process.env.SMTP_FROM = '"Kheyal" <no-reply@kheyal.app>';
      process.env.SMTP_PORT = '465';

      const captured = [];
      const makeSender = () =>
        createSmtpEmailSender({
          transporterFactory: (opts) => {
            captured.push(opts);
            return { sendMail: vi.fn().mockResolvedValue({ messageId: 'ok' }) };
          },
        });

      await makeSender()({
        to: 'a@college.edu',
        displayName: null,
        otp: '111111',
        expiresMinutes: 15,
      });
      expect(captured[0].port).toBe(465);
      expect(captured[0].secure).toBe(true);

      // Explicit override false on 465
      process.env.SMTP_SECURE = 'false';
      await makeSender()({
        to: 'a@college.edu',
        displayName: null,
        otp: '222222',
        expiresMinutes: 15,
      });
      expect(captured[1].secure).toBe(false);

      // Explicit override true on 587
      process.env.SMTP_PORT = '587';
      process.env.SMTP_SECURE = 'true';
      await makeSender()({
        to: 'a@college.edu',
        displayName: null,
        otp: '333333',
        expiresMinutes: 15,
      });
      expect(captured[2].port).toBe(587);
      expect(captured[2].secure).toBe(true);
    });

    it('rejects invalid ports, invalid SMTP_SECURE values, and partial auth credentials', () => {
      process.env.SMTP_HOST = 'smtp.example.com';
      process.env.SMTP_FROM = '"Kheyal" <no-reply@kheyal.app>';

      for (const badPort of ['abc', '0', '-10', '65536', '587.5']) {
        process.env.SMTP_PORT = badPort;
        expect(isSmtpConfigured()).toBe(false);
      }
      process.env.SMTP_PORT = '587';

      process.env.SMTP_SECURE = 'yes';
      expect(isSmtpConfigured()).toBe(false);
      delete process.env.SMTP_SECURE;

      // Partial auth rejected
      process.env.SMTP_USER = 'smtp-user';
      expect(isSmtpConfigured()).toBe(false);

      delete process.env.SMTP_USER;
      process.env.SMTP_PASS = 'smtp-pass';
      expect(isSmtpConfigured()).toBe(false);

      // Paired auth accepted
      process.env.SMTP_USER = 'smtp-user';
      process.env.SMTP_PASS = 'smtp-pass';
      expect(isSmtpConfigured()).toBe(true);
    });
  });

  describe('3. SMTP Adapter Lifecycle, Timeouts & Error Sanitization', () => {
    it('initializes transporter lazily, passes full mail payload & auth, and reuses default transporter', async () => {
      process.env.SMTP_HOST = 'smtp.example.com';
      process.env.SMTP_PORT = '587';
      process.env.SMTP_USER = 'mailer-user';
      process.env.SMTP_PASS = 'mailer-pass';
      process.env.SMTP_FROM = '"Kheyal" <no-reply@kheyal.app>';

      const factorySpy = vi.fn().mockReturnValue({
        sendMail: vi.fn().mockResolvedValue({ messageId: 'msg-1' }),
      });

      // Creating the sender must NOT construct the transporter eagerly
      const injectedSender = createSmtpEmailSender({ transporterFactory: factorySpy });
      expect(factorySpy).not.toHaveBeenCalled();

      await injectedSender({
        to: 'student@college.edu',
        displayName: 'Riya',
        otp: '405912',
        expiresMinutes: 15,
      });

      expect(factorySpy).toHaveBeenCalledTimes(1);
      expect(factorySpy).toHaveBeenCalledWith({
        host: 'smtp.example.com',
        port: 587,
        secure: false,
        auth: { user: 'mailer-user', pass: 'mailer-pass' },
        connectionTimeout: 10_000,
        greetingTimeout: 10_000,
        socketTimeout: 15_000,
      });

      const sendMailMock = factorySpy.mock.results[0].value.sendMail;
      expect(sendMailMock).toHaveBeenCalledTimes(1);
      const mailArg = sendMailMock.mock.calls[0][0];
      expect(mailArg.from).toBe('"Kheyal" <no-reply@kheyal.app>');
      expect(mailArg.to).toBe('student@college.edu');
      expect(mailArg.subject).toBe('Your Kheyal password reset code');
      expect(mailArg.text).toContain('405912');
      expect(mailArg.html).toContain('405912');

      // Default nodemailer.createTransport path reuses cached transporter until reset
      const defaultSendMail = vi.fn().mockResolvedValue({ messageId: 'msg-2' });
      const createTransportSpy = vi
        .spyOn(nodemailer, 'createTransport')
        .mockReturnValue({ sendMail: defaultSendMail, verify: vi.fn().mockResolvedValue(true) });

      const defaultSender = createSmtpEmailSender();
      expect(createTransportSpy).not.toHaveBeenCalled();

      await defaultSender({
        to: 'student@college.edu',
        displayName: 'Riya',
        otp: '101010',
        expiresMinutes: 15,
      });
      await defaultSender({
        to: 'student@college.edu',
        displayName: 'Riya',
        otp: '202020',
        expiresMinutes: 15,
      });
      expect(createTransportSpy).toHaveBeenCalledTimes(1);
      expect(defaultSendMail).toHaveBeenCalledTimes(2);

      // verifySmtpConnection succeeds cleanly
      expect(await verifySmtpConnection()).toBe(true);
    });

    it('throws SMTP_NOT_CONFIGURED when SMTP env vars are missing and sanitizes transport errors', async () => {
      const sender = createSmtpEmailSender();
      await expect(
        sender({
          to: 'student@college.edu',
          displayName: 'Student',
          otp: '123456',
          expiresMinutes: 15,
        })
      ).rejects.toMatchObject({ code: 'SMTP_NOT_CONFIGURED' });

      await expect(verifySmtpConnection()).rejects.toMatchObject({
        code: 'SMTP_NOT_CONFIGURED',
      });

      // Configure SMTP and test allowlisted vs unknown error codes
      process.env.SMTP_HOST = 'smtp.example.com';
      process.env.SMTP_FROM = '"Kheyal" <no-reply@kheyal.app>';

      const cases = [
        { rawCode: 'EAUTH', expectedCode: 'EAUTH' },
        { rawCode: 'ECONNREFUSED', expectedCode: 'ECONNREFUSED' },
        { rawCode: 'ETIMEDOUT', expectedCode: 'ETIMEDOUT' },
        { rawCode: 'ECONNECTION', expectedCode: 'ECONNECTION' },
        { rawCode: 'E_UNEXPECTED_PROVIDER_DETAIL', expectedCode: 'SMTP_SEND_FAILED' },
        { rawCode: undefined, expectedCode: 'SMTP_SEND_FAILED' },
      ];

      for (const testCase of cases) {
        const rawErr = new Error(
          '535 5.7.8 Authentication failed for secret-user with secret-pass and OTP 739204'
        );
        if (testCase.rawCode !== undefined) {
          rawErr.code = testCase.rawCode;
        }
        rawErr.response = '535 sensitive server banner secret-pass';

        const failingSender = createSmtpEmailSender({
          transporterFactory: () => ({
            sendMail: vi.fn().mockRejectedValue(rawErr),
          }),
        });

        let caught = null;
        try {
          await failingSender({
            to: 'victim@college.edu',
            displayName: 'Victim',
            otp: '739204',
            expiresMinutes: 15,
          });
        } catch (err) {
          caught = err;
        }

        expect(caught).toBeInstanceOf(Error);
        expect(caught.code).toBe(testCase.expectedCode);
        expect(caught.message).toBe('SMTP email delivery failed.');
        expect(caught.response).toBeUndefined();
      }
    });
  });

  describe('4. Strict Logging Hygiene (Zero Credentials, Recipient Email, or OTP in Logs)', () => {
    it('never emits SMTP credentials, recipient email, raw OTP, or raw SMTP responses in any console output', async () => {
      const SENTINEL_USER = 'sentinel_smtp_user_991';
      const SENTINEL_PASS = 'SuperSecretSmtpPass_882!';
      const SENTINEL_OTP = '739204';

      process.env.SMTP_HOST = 'smtp.sentinel.invalid';
      process.env.SMTP_PORT = '587';
      process.env.SMTP_USER = SENTINEL_USER;
      process.env.SMTP_PASS = SENTINEL_PASS;
      process.env.SMTP_FROM = '"Kheyal" <no-reply@kheyal.app>';

      const logSpy = vi.spyOn(console, 'log').mockImplementation(() => {});
      const warnSpy = vi.spyOn(console, 'warn').mockImplementation(() => {});
      const errorSpy = vi.spyOn(console, 'error').mockImplementation(() => {});

      // 1) Success path
      const okSender = createSmtpEmailSender({
        transporterFactory: () => ({
          sendMail: vi.fn().mockResolvedValue({ messageId: 'ok-hygiene' }),
        }),
      });
      await okSender({
        to: e2eEmail,
        displayName: 'Sentinel Student',
        otp: SENTINEL_OTP,
        expiresMinutes: 15,
      });

      // 2) Failure path wired through passwordRecoveryService with a leaky raw SMTP error
      const leakyRawError = new Error(
        `Auth failed user=${SENTINEL_USER} pass=${SENTINEL_PASS} to=${e2eEmail} otp=${SENTINEL_OTP}`
      );
      leakyRawError.code = 'EAUTH';
      leakyRawError.response = `535 Rejected ${SENTINEL_PASS} for ${e2eEmail}`;

      passwordRecoveryService.setEmailSender(
        createSmtpEmailSender({
          transporterFactory: () => ({
            sendMail: vi.fn().mockRejectedValue(leakyRawError),
          }),
        })
      );

      const res = await request(app)
        .post('/auth/forgot-password')
        .send({ email: e2eEmail });
      expect(res.status).toBe(200);
      expect(res.body.message).toBe(passwordRecoveryService.GENERIC_FORGOT_PASSWORD_MESSAGE);

      // 3) Unconfigured SMTP path wired through passwordRecoveryService
      clearSmtpEnv();
      await query('DELETE FROM password_reset_otps WHERE user_id = $1;', [e2eUserId]);
      passwordRecoveryService.setEmailSender(createSmtpEmailSender());

      const unconfRes = await request(app)
        .post('/auth/forgot-password')
        .send({ email: e2eEmail });
      expect(unconfRes.status).toBe(200);

      const allLogs = [
        ...logSpy.mock.calls.flat(),
        ...warnSpy.mock.calls.flat(),
        ...errorSpy.mock.calls.flat(),
      ]
        .map((v) => String(v))
        .join(' ');

      expect(warnSpy).toHaveBeenCalledWith('Password recovery email dispatch failed:', 'EAUTH');
      expect(warnSpy).toHaveBeenCalledWith(
        'Password recovery email dispatch failed:',
        'SMTP_NOT_CONFIGURED'
      );

      expect(allLogs).not.toContain(SENTINEL_USER);
      expect(allLogs).not.toContain(SENTINEL_PASS);
      expect(allLogs).not.toContain(e2eEmail);
      expect(allLogs).not.toContain(SENTINEL_OTP);
      expect(allLogs).not.toContain('535 Rejected');
      expect(allLogs).not.toMatch(/\b\d{6}\b/);
    });
  });

  describe('5. End-to-End Password Recovery Wiring with Injected SMTP Adapter', () => {
    it('delivers 6-digit OTP through SMTP adapter on POST /auth/forgot-password and verifies via POST /auth/verify-reset-otp', async () => {
      process.env.SMTP_HOST = 'smtp.example.com';
      process.env.SMTP_PORT = '587';
      process.env.SMTP_USER = 'kheyal-bot';
      process.env.SMTP_PASS = 'kheyal-secret';
      process.env.SMTP_FROM = '"Kheyal" <no-reply@kheyal.app>';

      const sendMailMock = vi.fn().mockResolvedValue({ messageId: 'e2e-msg-1' });
      const smtpSender = createSmtpEmailSender({
        transporterFactory: () => ({ sendMail: sendMailMock }),
      });

      passwordRecoveryService.setEmailSender(smtpSender);

      const forgotRes = await request(app)
        .post('/auth/forgot-password')
        .send({ email: e2eEmail });
      expect(forgotRes.status).toBe(200);
      expect(forgotRes.body.message).toBe(passwordRecoveryService.GENERIC_FORGOT_PASSWORD_MESSAGE);
      expect(sendMailMock).toHaveBeenCalledTimes(1);

      const sentPayload = sendMailMock.mock.calls[0][0];
      expect(sentPayload.to).toBe(e2eEmail);
      expect(sentPayload.from).toBe('"Kheyal" <no-reply@kheyal.app>');
      expect(sentPayload.subject).toBe('Your Kheyal password reset code');

      const otpMatch = sentPayload.text.match(/\b(\d{6})\b/);
      expect(otpMatch).not.toBeNull();
      const capturedOtp = otpMatch[1];
      expect(capturedOtp).toMatch(/^\d{6}$/);
      expect(sentPayload.html).toContain(capturedOtp);

      const verifyRes = await request(app)
        .post('/auth/verify-reset-otp')
        .send({ email: e2eEmail, otp: capturedOtp });
      expect(verifyRes.status).toBe(200);
      expect(verifyRes.headers['cache-control']).toBe('no-store');
      expect(verifyRes.body.resetToken).toMatch(/^[0-9a-f]{64}$/);
      expect(verifyRes.body.expiresAt).toBeTruthy();
    });
  });
});
