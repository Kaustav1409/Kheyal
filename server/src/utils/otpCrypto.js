const crypto = require('crypto');

const OTP_LENGTH = 6;
const OTP_TTL_MS = 15 * 60 * 1000; // 15 minutes
const OTP_MAX_ATTEMPTS = 5;
const RESET_TOKEN_TTL_MS = 10 * 60 * 1000; // 10 minutes
const HEX_64_REGEX = /^[0-9a-f]{64}$/i;

/**
 * Returns the dedicated OTP_PEPPER secret from environment variables.
 * Never silently falls back to SESSION_SECRET and never logs the secret value.
 */
function getOtpPepper() {
  const raw = process.env.OTP_PEPPER;
  if (typeof raw !== 'string' || raw.trim().length === 0) {
    const err = new Error('OTP_PEPPER environment variable is required for password recovery.');
    err.code = 'OTP_PEPPER_MISSING';
    throw err;
  }
  return raw.trim();
}

/**
 * Generates a cryptographically secure 6-digit decimal OTP, preserving leading zeroes.
 */
function generateOtp() {
  return crypto.randomInt(0, 1_000_000).toString().padStart(OTP_LENGTH, '0');
}

/**
 * Generates a unique 16-byte cryptographically random salt encoded as 32 hex chars.
 */
function generateSalt() {
  return crypto.randomBytes(16).toString('hex');
}

/**
 * Computes HMAC-SHA256(OTP_PEPPER, `${salt}:${otp}`) using UTF-8 canonical encoding.
 */
function computeOtpHash(otp, salt, pepper = getOtpPepper()) {
  if (typeof otp !== 'string' || typeof salt !== 'string' || salt.length === 0) {
    throw new TypeError('OTP and non-empty salt strings are required.');
  }
  return crypto
    .createHmac('sha256', pepper)
    .update(`${salt}:${otp}`, 'utf8')
    .digest('hex');
}

/**
 * Constant-time verification of a candidate OTP against a stored salted HMAC-SHA256 hash.
 */
function verifyOtpHash(otp, salt, expectedHash, pepper = getOtpPepper()) {
  if (
    typeof otp !== 'string' ||
    typeof salt !== 'string' ||
    salt.length === 0 ||
    typeof expectedHash !== 'string' ||
    !HEX_64_REGEX.test(expectedHash)
  ) {
    return false;
  }

  const candidateHex = computeOtpHash(otp, salt, pepper);
  const candidateBuf = Buffer.from(candidateHex, 'hex');
  const expectedBuf = Buffer.from(expectedHash, 'hex');

  if (candidateBuf.length !== expectedBuf.length) {
    return false;
  }

  return crypto.timingSafeEqual(candidateBuf, expectedBuf);
}

/**
 * Generates a 256-bit cryptographically random single-use reset handoff token (64 hex chars).
 */
function generateResetToken() {
  return crypto.randomBytes(32).toString('hex');
}

/**
 * Computes the SHA-256 hex digest of a raw 256-bit reset token for at-rest storage.
 */
function hashResetToken(rawToken) {
  if (typeof rawToken !== 'string' || rawToken.length === 0) {
    throw new TypeError('Reset token string is required.');
  }
  return crypto.createHash('sha256').update(rawToken, 'utf8').digest('hex');
}

module.exports = {
  OTP_LENGTH,
  OTP_TTL_MS,
  OTP_MAX_ATTEMPTS,
  RESET_TOKEN_TTL_MS,
  getOtpPepper,
  generateOtp,
  generateSalt,
  computeOtpHash,
  verifyOtpHash,
  generateResetToken,
  hashResetToken,
};
