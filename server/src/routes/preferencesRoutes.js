const express = require('express');
const { requireAuth } = require('../middleware/auth');
const { validate } = require('../middleware/validate');
const { updatePreferencesSchema } = require('../validators/preferencesValidators');
const preferencesController = require('../controllers/preferencesController');

const router = express.Router();

router.use(requireAuth);

router.get('/preferences', preferencesController.getPreferences);
router.patch('/preferences', validate(updatePreferencesSchema), preferencesController.updatePreferences);

module.exports = router;
