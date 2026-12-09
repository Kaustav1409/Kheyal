const { rateLimit, MemoryStore } = require('express-rate-limit');

const DEFAULT_SIGNUP_WINDOW_MS = 60 * 60 * 1000; // 1 hour
const DEFAULT_SIGNUP_MAX = 10;

const DEFAULT_LOGIN_WINDOW_MS = 15 * 60 * 1000; // 15 minutes
const DEFAULT_LOGIN_MAX = 10;

const DEFAULT_GOOGLE_WINDOW_MS = 15 * 60 * 1000; // 15 minutes
const DEFAULT_GOOGLE_MAX = 15;

function parsePositiveInt(value, fallback) {
  const parsed = Number.parseInt(value, 10);
  return Number.isFinite(parsed) && parsed > 0 ? parsed : fallback;
}

const activeStores = [];

function createAuthRateLimiter({ windowMs, limit, message, store } = {}) {
  const limiterStore = store || new MemoryStore();
  activeStores.push(limiterStore);

  return rateLimit({
    windowMs,
    limit,
    store: limiterStore,
    standardHeaders: 'draft-7',
    legacyHeaders: false,
    handler: (req, res) => {
      res.status(429).json({
        error: message || 'Too many authentication attempts. Please try again later.',
      });
    },
  });
}

const signupLimiter = createAuthRateLimiter({
  windowMs: parsePositiveInt(process.env.RATE_LIMIT_SIGNUP_WINDOW_MS, DEFAULT_SIGNUP_WINDOW_MS),
  limit: parsePositiveInt(process.env.RATE_LIMIT_SIGNUP_MAX, DEFAULT_SIGNUP_MAX),
  message: 'Too many signup attempts. Please try again later.',
});

const loginLimiter = createAuthRateLimiter({
  windowMs: parsePositiveInt(process.env.RATE_LIMIT_LOGIN_WINDOW_MS, DEFAULT_LOGIN_WINDOW_MS),
  limit: parsePositiveInt(process.env.RATE_LIMIT_LOGIN_MAX, DEFAULT_LOGIN_MAX),
  message: 'Too many login attempts. Please try again later.',
});

const googleAuthLimiter = createAuthRateLimiter({
  windowMs: parsePositiveInt(process.env.RATE_LIMIT_GOOGLE_WINDOW_MS, DEFAULT_GOOGLE_WINDOW_MS),
  limit: parsePositiveInt(process.env.RATE_LIMIT_GOOGLE_MAX, DEFAULT_GOOGLE_MAX),
  message: 'Too many Google authentication attempts. Please try again later.',
});

function resetAuthRateLimiters() {
  for (const store of activeStores) {
    if (typeof store.resetAll === 'function') {
      store.resetAll();
    }
  }
}

module.exports = {
  createAuthRateLimiter,
  signupLimiter,
  loginLimiter,
  googleAuthLimiter,
  resetAuthRateLimiters,
};
