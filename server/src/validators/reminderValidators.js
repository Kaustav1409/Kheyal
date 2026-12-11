const { z } = require('zod');

const listRemindersQuerySchema = z.object({
  limit: z
    .union([z.string(), z.number()])
    .optional()
    .transform((val) => {
      if (val === undefined || val === '') return 50;
      const num = Number(val);
      return num;
    })
    .refine((val) => Number.isInteger(val) && val >= 1 && val <= 100, {
      message: 'limit must be an integer between 1 and 100',
    }),
  unreadOnly: z
    .union([z.boolean(), z.string()])
    .optional()
    .transform((val) => {
      if (val === undefined || val === '') return false;
      if (typeof val === 'boolean') return val;
      if (val === 'true') return true;
      if (val === 'false') return false;
      return val;
    })
    .refine((val) => typeof val === 'boolean', {
      message: 'unreadOnly must be true or false',
    }),
});

const reminderIdParamSchema = z.object({
  id: z.string().uuid('Invalid reminder ID format'),
});

module.exports = {
  listRemindersQuerySchema,
  reminderIdParamSchema,
};
