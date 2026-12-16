const authService = require('../services/authService');
const passwordRecoveryService = require('../services/passwordRecoveryService');
const { SESSION_COOKIE_NAME } = require('../middleware/auth');

const isProduction = process.env.NODE_ENV === 'production';

function isMobileClient(req) {
  return String(req.headers['x-client-platform'] || '').trim().toLowerCase() === 'mobile';
}

function setNoStoreHeaders(res) {
  res.set('Cache-Control', 'no-store');
  res.set('Pragma', 'no-cache');
}

function setSessionCookie(res, token) {
  res.cookie(SESSION_COOKIE_NAME, token, {
    httpOnly: true,
    secure: isProduction,
    sameSite: isProduction ? 'none' : 'lax',
    maxAge: authService.SESSION_DURATION_MS,
    path: '/',
  });
}

function sendAuthSuccess(req, res, { statusCode, message, user, token, expiresAt }) {
  if (isMobileClient(req)) {
    setNoStoreHeaders(res);
    return res.status(statusCode).json({
      message,
      user,
      sessionToken: token,
      expiresAt,
    });
  }

  setSessionCookie(res, token);
  return res.status(statusCode).json({
    message,
    user,
  });
}

async function signup(req, res, next) {
  try {
    const { email, displayName, password, timezone } = req.body;
    const { user, token, expiresAt } = await authService.signup({
      email,
      displayName,
      password,
      timezone,
    });

    return sendAuthSuccess(req, res, {
      statusCode: 201,
      message: 'Account created successfully',
      user,
      token,
      expiresAt,
    });
  } catch (err) {
    next(err);
  }
}

async function login(req, res, next) {
  try {
    const { email, password } = req.body;
    const { user, token, expiresAt } = await authService.login({ email, password });

    return sendAuthSuccess(req, res, {
      statusCode: 200,
      message: 'Logged in successfully',
      user,
      token,
      expiresAt,
    });
  } catch (err) {
    next(err);
  }
}

async function googleAuth(req, res, next) {
  try {
    const { idToken } = req.body;
    const { user, token, expiresAt } = await authService.googleAuth(idToken);

    return sendAuthSuccess(req, res, {
      statusCode: 200,
      message: 'Authenticated with Google successfully',
      user,
      token,
      expiresAt,
    });
  } catch (err) {
    next(err);
  }
}

async function getMe(req, res, next) {
  try {
    return res.status(200).json({
      user: req.user,
    });
  } catch (err) {
    next(err);
  }
}

async function logout(req, res, next) {
  try {
    if (req.session && req.session.id) {
      await authService.logout(req.session.id);
    }
    if (!isMobileClient(req)) {
      res.clearCookie(SESSION_COOKIE_NAME, {
        httpOnly: true,
        secure: isProduction,
        sameSite: isProduction ? 'none' : 'lax',
        path: '/',
      });
    }
    return res.status(200).json({
      message: 'Logged out successfully',
    });
  } catch (err) {
    next(err);
  }
}

async function forgotPassword(req, res, next) {
  try {
    const { email } = req.body;
    const result = await passwordRecoveryService.requestPasswordReset({ email });
    return res.status(200).json(result);
  } catch (err) {
    next(err);
  }
}

async function verifyResetOtp(req, res, next) {
  try {
    const { email, otp } = req.body;
    const { resetToken, expiresAt } = await passwordRecoveryService.verifyResetOtp({ email, otp });
    setNoStoreHeaders(res);
    return res.status(200).json({
      resetToken,
      expiresAt,
    });
  } catch (err) {
    next(err);
  }
}

async function resetPassword(req, res, next) {
  try {
    const { resetToken, password } = req.body;
    const result = await passwordRecoveryService.resetPassword({ resetToken, password });
    setNoStoreHeaders(res);
    return res.status(200).json(result);
  } catch (err) {
    next(err);
  }
}

module.exports = {
  signup,
  login,
  googleAuth,
  getMe,
  logout,
  forgotPassword,
  verifyResetOtp,
  resetPassword,
};

