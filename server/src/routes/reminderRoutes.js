const express = require('express');
const { requireAuth } = require('../middleware/auth');
const { validate } = require('../middleware/validate');
const {
  listRemindersQuerySchema,
  reminderIdParamSchema,
} = require('../validators/reminderValidators');
const reminderController = require('../controllers/reminderController');

const router = express.Router();

router.use(requireAuth);

router.get('/', validate(listRemindersQuerySchema, 'query'), reminderController.list);
router.patch('/:id/open', validate(reminderIdParamSchema, 'params'), reminderController.markOpened);

module.exports = router;
