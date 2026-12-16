const bcrypt = require('bcrypt');
const { withTransaction } = require('../config/db');
const otpCrypto = require('../utils/otpCrypto');
const otpRepository = require('../repositories/passwordResetOtpRepository');
const userRepository = require('../repositories/userRepository');
const sessionRepository = require('../repositories/sessionRepository');

const SALT_ROUNDS = 10;
const RESEND_COOLDOWN_MS = 60 * 1000; // 60 seconds per account
const GENERIC_FORGOT_PASSWORD_MESSAGE =
  'If an account exists for that email, a 6-digit recovery code has been sent.';

// Default provider-independent email hook (wired to Nodemailer SMTP adapter in M3.5.3).
// Never logs raw OTPs or credentials.
let emailSender = async () => {};

function setEmailSender(senderFn) {
  if (typeof senderFn !== 'function') {
    throw new TypeError('Email sender must be a function.');
  }
  emailSender = senderFn;
}

function _resetEmailSenderForTesting() {
  emailSender = async () => {};
}

async function requestPasswordReset({ email }) {
  // Validate OTP_PEPPER before user lookup so misconfiguration fails uniformly
  // for registered and unregistered emails without leaking account existence.
  const otpPepper = otpCrypto.getOtpPepper();

  const normalizedEmail = email.toLowerCase().trim();
  const user = await userRepository.findByEmail(normalizedEmail);

  // Return identical generic response for unregistered emails (enumeration resistance)
  if (!user) {
    return { message: GENERIC_FORGOT_PASSWORD_MESSAGE };
  }

  const rawOtp = otpCrypto.generateOtp();
  const otpSalt = otpCrypto.generateSalt();
  const otpHash = otpCrypto.computeOtpHash(rawOtp, otpSalt, otpPepper);

  // Enforce 60-second per-account resend cooldown atomically under a user row lock
  const issuance = await otpRepository.createOtpRecordWithCooldown({
    userId: user.id,
    otpSalt,
    otpHash,
    cooldownMs: RESEND_COOLDOWN_MS,
  });

  if (!issuance.created) {
    return { message: GENERIC_FORGOT_PASSWORD_MESSAGE };
  }

  try {
    await emailSender({
      to: user.email,
      displayName: user.display_name || null,
      otp: rawOtp,
      expiresMinutes: Math.round(otpCrypto.OTP_TTL_MS / 60000),
    });
  } catch (err) {
    // Log only a safe high-level warning — never log raw OTP, email, or SMTP credentials.
    console.warn('Password recovery email dispatch failed:', err && err.code ? err.code : 'SEND_ERROR');
  }

  return { message: GENERIC_FORGOT_PASSWORD_MESSAGE };
}

async function verifyResetOtp({ email, otp }) {
  // Validate OTP_PEPPER before user lookup so misconfiguration fails uniformly
  otpCrypto.getOtpPepper();

  const normalizedEmail = email.toLowerCase().trim();
  const user = await userRepository.findByEmail(normalizedEmail);

  if (!user) {
    const error = new Error('Invalid or expired verification code.');
    error.status = 400;
    throw error;
  }

  const result = await otpRepository.verifyAndConsumeOtp({
    userId: user.id,
    candidateOtp: otp,
  });

  if (!result.ok) {
    // Keep all account-specific failure responses identical (HTTP 400) so
    // lockout never reveals whether an email is registered. IP-level rate
    // limiting remains HTTP 429 via verifyOtpLimiter.
    const error = new Error('Invalid or expired verification code.');
    error.status = 400;
    throw error;
  }

  return {
    resetToken: result.resetToken,
    expiresAt: result.resetTokenExpiresAt,
  };
}

async function resetPassword({ resetToken, password }) {
  const resetTokenHash = otpCrypto.hashResetToken(resetToken);

  // Hash new password outside the PostgreSQL transaction so row locks are never held during bcrypt
  const newPasswordHash = await bcrypt.hash(password, SALT_ROUNDS);

  await withTransaction(async (client) => {
    const consumed = await otpRepository.consumeResetToken(resetTokenHash, client);
    if (!consumed) {
      const error = new Error('Reset session is invalid or has expired.');
      error.status = 400;
      throw error;
    }

    // Works for both email/password accounts and Google OAuth-only accounts (password_hash = NULL)
    await userRepository.updatePasswordHash(consumed.user_id, newPasswordHash, client);

    // Revoke all active sessions atomically; device_push_tokens are intentionally preserved (Decision 4)
    await sessionRepository.revokeAllForUser(consumed.user_id, client);
  });

  return {
    message: 'Password updated successfully. Please log in.',
  };
}

module.exports = {
  RESEND_COOLDOWN_MS,
  GENERIC_FORGOT_PASSWORD_MESSAGE,
  requestPasswordReset,
  verifyResetOtp,
  resetPassword,
  setEmailSender,
  _resetEmailSenderForTesting,
};
