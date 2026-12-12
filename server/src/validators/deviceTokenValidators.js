const { z } = require('zod');

const registerDeviceTokenSchema = z.object({
  platform: z.enum(['android', 'ios'], {
    errorMap: () => ({ message: 'Platform must be android or ios' }),
  }),
  fcmToken: z
    .string({ required_error: 'FCM token is required' })
    .trim()
    .min(1, 'FCM token cannot be empty')
    .max(4096, 'FCM token exceeds maximum length'),
  deviceName: z
    .string()
    .trim()
    .max(120, 'Device name must not exceed 120 characters')
    .optional()
    .nullable()
    .transform((val) => (val && val.length > 0 ? val : null)),
});

const unregisterDeviceTokenSchema = z.object({
  fcmToken: z
    .string({ required_error: 'FCM token is required' })
    .trim()
    .min(1, 'FCM token cannot be empty')
    .max(4096, 'FCM token exceeds maximum length'),
});

module.exports = {
  registerDeviceTokenSchema,
  unregisterDeviceTokenSchema,
};
