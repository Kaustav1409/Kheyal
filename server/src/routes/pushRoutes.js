const express = require('express');
const router = express.Router();
const pushController = require('../controllers/pushController');
const { requireAuth } = require('../middleware/auth');
const { validate } = require('../middleware/validate');
const {
  subscribeSchema,
  unsubscribeSchema,
} = require('../validators/pushValidators');
const {
  registerDeviceTokenSchema,
  unregisterDeviceTokenSchema,
} = require('../validators/deviceTokenValidators');

// Public endpoint for frontend Service Worker to fetch VAPID key
router.get('/vapid-public-key', pushController.getVapidKey);

// Authenticated web-push subscription management
router.post('/subscribe', requireAuth, validate(subscribeSchema), pushController.subscribe);
router.delete('/subscribe', requireAuth, validate(unsubscribeSchema), pushController.unsubscribe);

// Authenticated mobile FCM device push token management (M3.4a)
router.get('/devices', requireAuth, pushController.getDeviceStatus);
router.post('/devices', requireAuth, validate(registerDeviceTokenSchema), pushController.registerDevice);
router.delete('/devices', requireAuth, validate(unregisterDeviceTokenSchema), pushController.unregisterDevice);

// Authenticated test push notification trigger (web + mobile FCM)
router.post('/test', requireAuth, pushController.sendTestNotification);

module.exports = router;
