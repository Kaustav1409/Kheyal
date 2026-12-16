const nodemailer = require('nodemailer');
const { renderPasswordResetOtpEmail } = require('../services/emailTemplates');

const DEFAULT_SMTP_PORT = 587;
const SMTP_CONNECTION_TIMEOUT_MS = 10_000;
const SMTP_GREETING_TIMEOUT_MS = 10_000;
const SMTP_SOCKET_TIMEOUT_MS = 15_000;

const ALLOWED_SMTP_ERROR_CODES = new Set([
  'SMTP_NOT_CONFIGURED',
  'EAUTH',
  'ECONNECTION',
  'ETIMEDOUT',
  'ECONNREFUSED',
  'SMTP_SEND_FAILED',
]);

let cachedTransporter = null;
let cachedConfigKey = null;

function readTrimmedEnv(name) {
  const raw = process.env[name];
  if (typeof raw !== 'string') {
    return '';
  }
  return raw.trim();
}

function parseSmtpPort(rawPort) {
  if (rawPort === '') {
    return DEFAULT_SMTP_PORT;
  }
  if (!/^\d+$/.test(rawPort)) {
    return null;
  }
  const parsed = Number.parseInt(rawPort, 10);
  if (!Number.isInteger(parsed) || parsed < 1 || parsed > 65535) {
    return null;
  }
  return parsed;
}

function parseSmtpSecure(rawSecure, port) {
  if (rawSecure === '') {
    return port === 465;
  }
  const lowered = rawSecure.toLowerCase();
  if (lowered === 'true') {
    return true;
  }
  if (lowered === 'false') {
    return false;
  }
  return null;
}

function resolveSmtpConfig() {
  const host = readTrimmedEnv('SMTP_HOST');
  const from = readTrimmedEnv('SMTP_FROM');
  if (!host || !from) {
    return null;
  }

  const port = parseSmtpPort(readTrimmedEnv('SMTP_PORT'));
  if (port === null) {
    return null;
  }

  const secure = parseSmtpSecure(readTrimmedEnv('SMTP_SECURE'), port);
  if (secure === null) {
    return null;
  }

  const user = readTrimmedEnv('SMTP_USER');
  const pass = readTrimmedEnv('SMTP_PASS');
  const hasUser = user.length > 0;
  const hasPass = pass.length > 0;

  // Support local unauthenticated relays (neither set), or require both user & pass together
  if (hasUser !== hasPass) {
    return null;
  }

  const transportOptions = {
    host,
    port,
    secure,
    connectionTimeout: SMTP_CONNECTION_TIMEOUT_MS,
    greetingTimeout: SMTP_GREETING_TIMEOUT_MS,
    socketTimeout: SMTP_SOCKET_TIMEOUT_MS,
  };

  if (hasUser && hasPass) {
    transportOptions.auth = { user, pass };
  }

  return {
    from,
    transportOptions,
    cacheKey: `${host}|${port}|${secure}|${hasUser ? 'auth' : 'noauth'}`,
  };
}

function isSmtpConfigured() {
  return resolveSmtpConfig() !== null;
}

function createSanitizedSmtpError(code, message) {
  const safeCode = ALLOWED_SMTP_ERROR_CODES.has(code) ? code : 'SMTP_SEND_FAILED';
  const err = new Error(message || 'SMTP email delivery failed.');
  err.code = safeCode;
  return err;
}

function sanitizeTransportError(rawErr) {
  const rawCode =
    rawErr && typeof rawErr.code === 'string' ? rawErr.code.trim().toUpperCase() : '';
  const safeCode = ALLOWED_SMTP_ERROR_CODES.has(rawCode) ? rawCode : 'SMTP_SEND_FAILED';
  return createSanitizedSmtpError(safeCode, 'SMTP email delivery failed.');
}

function getOrCreateTransporter(config, transporterFactory) {
  if (typeof transporterFactory === 'function') {
    return transporterFactory(config.transportOptions);
  }
  if (cachedTransporter && cachedConfigKey === config.cacheKey) {
    return cachedTransporter;
  }
  cachedTransporter = nodemailer.createTransport(config.transportOptions);
  cachedConfigKey = config.cacheKey;
  return cachedTransporter;
}

function createSmtpEmailSender({ transporterFactory } = {}) {
  return async function sendPasswordRecoveryEmail({ to, displayName, otp, expiresMinutes }) {
    const config = resolveSmtpConfig();
    if (!config) {
      throw createSanitizedSmtpError(
        'SMTP_NOT_CONFIGURED',
        'SMTP transport is not configured.'
      );
    }

    const { subject, text, html } = renderPasswordResetOtpEmail({
      displayName,
      otp,
      expiresMinutes,
    });

    const transporter = getOrCreateTransporter(config, transporterFactory);

    try {
      await transporter.sendMail({
        from: config.from,
        to,
        subject,
        text,
        html,
      });
    } catch (err) {
      throw sanitizeTransportError(err);
    }
  };
}

async function verifySmtpConnection({ transporterFactory } = {}) {
  const config = resolveSmtpConfig();
  if (!config) {
    throw createSanitizedSmtpError(
      'SMTP_NOT_CONFIGURED',
      'SMTP transport is not configured.'
    );
  }

  const transporter = getOrCreateTransporter(config, transporterFactory);
  try {
    await transporter.verify();
    return true;
  } catch (err) {
    throw sanitizeTransportError(err);
  }
}

function _resetTransporterForTesting() {
  cachedTransporter = null;
  cachedConfigKey = null;
}

module.exports = {
  DEFAULT_SMTP_PORT,
  SMTP_CONNECTION_TIMEOUT_MS,
  SMTP_GREETING_TIMEOUT_MS,
  SMTP_SOCKET_TIMEOUT_MS,
  ALLOWED_SMTP_ERROR_CODES,
  isSmtpConfigured,
  createSmtpEmailSender,
  verifySmtpConnection,
  _resetTransporterForTesting,
};
