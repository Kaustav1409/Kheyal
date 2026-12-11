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

module.exports = {
  signupSchema,
  loginSchema,
  googleAuthSchema,
};

