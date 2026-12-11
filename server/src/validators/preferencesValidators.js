const { z } = require('zod');

function isValidIanaTimezone(tz) {
  try {
    Intl.DateTimeFormat(undefined, { timeZone: tz });
    return true;
  } catch {
    return false;
  }
}

const HH_MM_24H_REGEX = /^([01]\d|2[0-3]):([0-5]\d)$/;

const updatePreferencesSchema = z
  .object({
    displayName: z
      .union([
        z
          .string()
          .trim()
          .max(120, 'Display name must not exceed 120 characters')
          .transform((val) => (val.length === 0 ? null : val)),
        z.null(),
      ])
      .optional(),
    timezone: z
      .string()
      .trim()
      .min(1, 'Timezone cannot be empty')
      .max(64, 'Timezone must not exceed 64 characters')
      .refine(isValidIanaTimezone, {
        message: 'Invalid IANA timezone identifier',
      })
      .optional(),
    startByBufferHours: z
      .number({ invalid_type_error: 'startByBufferHours must be a number' })
      .finite('startByBufferHours must be a finite number')
      .min(0, 'startByBufferHours must be at least 0')
      .max(24, 'startByBufferHours must not exceed 24')
      .optional(),
    quietHoursStart: z
      .string()
      .regex(HH_MM_24H_REGEX, 'quietHoursStart must be in 24-hour HH:MM format')
      .optional(),
    quietHoursEnd: z
      .string()
      .regex(HH_MM_24H_REGEX, 'quietHoursEnd must be in 24-hour HH:MM format')
      .optional(),
    onboardingCompleted: z.boolean().optional(),
  })
  .strict()
  .refine(
    (data) => Object.values(data).some((value) => value !== undefined),
    {
      message: 'At least one preference field must be provided',
    }
  );

module.exports = {
  updatePreferencesSchema,
  isValidIanaTimezone,
  HH_MM_24H_REGEX,
};
