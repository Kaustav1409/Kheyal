const express = require('express');
const router = express.Router();
const authController = require('../controllers/authController');
const { requireAuth } = require('../middleware/auth');
const { validate } = require('../middleware/validate');
const {
  signupLimiter,
  loginLimiter,
  googleAuthLimiter,
} = require('../middleware/rateLimit');
const {
  signupSchema,
  loginSchema,
  googleAuthSchema,
} = require('../validators/authValidators');

router.post('/signup', signupLimiter, validate(signupSchema), authController.signup);
router.post('/login', loginLimiter, validate(loginSchema), authController.login);
router.post('/google', googleAuthLimiter, validate(googleAuthSchema), authController.googleAuth);
router.get('/me', requireAuth, authController.getMe);
router.post('/logout', requireAuth, authController.logout);

module.exports = router;

