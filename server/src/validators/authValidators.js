const { z } = require('zod');

function isValidIanaTimezone(tz) {
  try {
    Intl.DateTimeFormat(undefined, { timeZone: tz });
    return true;
  } catch {
    return false;
  }
}

const signupSchema = z.object({
  displayName: z
    .string()
    .trim()
    .min(1, 'Name cannot be empty')
    .max(120, 'Name must not exceed 120 characters')
    .optional(),
  email: z
    .string({ required_error: 'Email is required' })
    .email('Invalid email address')
    .max(255)
    .transform((val) => val.toLowerCase().trim()),
  password: z
    .string({ required_error: 'Password is required' })
    .min(8, 'Password must be at least 8 characters')
    .max(100, 'Password must not exceed 100 characters'),
  timezone: z
    .string()
    .trim()
    .min(1, 'Timezone cannot be empty')
    .max(64, 'Timezone must not exceed 64 characters')
    .refine(isValidIanaTimezone, {
      message: 'Invalid IANA timezone identifier',
    })
    .optional()
    .default('Asia/Kolkata'),
});

const loginSchema = z.object({
  email: z
    .string({ required_error: 'Email is required' })
    .email('Invalid email address')
    .transform((val) => val.toLowerCase().trim()),
  password: z
    .string({ required_error: 'Password is required' })
    .min(1, 'Password is required'),
});

const googleAuthSchema = z.object({
  idToken: z
    .string({ required_error: 'Google ID token is required' })
    .min(1, 'Google ID token is required'),
});

const forgotPasswordSchema = z.object({
  email: z
    .string({ required_error: 'Email is required' })
    .email('Invalid email address')
    .max(255)
    .transform((val) => val.toLowerCase().trim()),
});

const verifyResetOtpSchema = z.object({
  email: z
    .string({ required_error: 'Email is required' })
    .email('Invalid email address')
    .max(255)
    .transform((val) => val.toLowerCase().trim()),
  otp: z
    .string({ required_error: 'Verification code is required' })
    .trim()
    .regex(/^\d{6}$/, 'Verification code must be a 6-digit number'),
});

const resetPasswordSchema = z.object({
  resetToken: z
    .string({ required_error: 'Reset token is required' })
    .trim()
    .min(32, 'Invalid reset token')
    .max(128, 'Invalid reset token'),
  password: z
    .string({ required_error: 'Password is required' })
    .min(8, 'Password must be at least 8 characters')
    .max(100, 'Password must not exceed 100 characters'),
});

module.exports = {
  signupSchema,
  loginSchema,
  googleAuthSchema,
  forgotPasswordSchema,
  verifyResetOtpSchema,
  resetPasswordSchema,
};

