const fs = require('fs');
const path = require('path');
const defaultFirebaseApp = require('firebase-admin/app');
const defaultFirebaseMessaging = require('firebase-admin/messaging');

const INVALID_TOKEN_ERROR_CODES = new Set([
  'messaging/registration-token-not-registered',
  'messaging/invalid-registration-token',
]);

const DEFAULT_ANDROID_CHANNEL_ID = 'kheyal_reminders';

const defaultSdk = {
  initializeApp: defaultFirebaseApp.initializeApp,
  getApps: defaultFirebaseApp.getApps,
  getApp: defaultFirebaseApp.getApp,
  cert: defaultFirebaseApp.cert,
  getMessaging: defaultFirebaseMessaging.getMessaging,
};

let sdk = defaultSdk;
let cachedApp = null;
let initAttempted = false;

function isInvalidTokenError(errorCode) {
  return typeof errorCode === 'string' && INVALID_TOKEN_ERROR_CODES.has(errorCode);
}

function loadServiceAccountFromEnv() {
  const rawPath = process.env.FIREBASE_SERVICE_ACCOUNT_PATH;
  if (typeof rawPath === 'string' && rawPath.trim().length > 0) {
    const resolved = path.isAbsolute(rawPath.trim())
      ? rawPath.trim()
      : path.resolve(process.cwd(), rawPath.trim());
    if (!fs.existsSync(resolved)) {
      return null;
    }
    const content = fs.readFileSync(resolved, 'utf8');
    const parsed = JSON.parse(content);
    if (!parsed || typeof parsed !== 'object' || !parsed.project_id || !parsed.private_key) {
      return null;
    }
    return parsed;
  }

  const rawJson = process.env.FIREBASE_SERVICE_ACCOUNT_JSON;
  if (typeof rawJson === 'string' && rawJson.trim().length > 0) {
    const parsed = JSON.parse(rawJson.trim());
    if (!parsed || typeof parsed !== 'object' || !parsed.project_id || !parsed.private_key) {
      return null;
    }
    return parsed;
  }

  return null;
}

function getFirebaseApp() {
  if (cachedApp) {
    return cachedApp;
  }
  if (initAttempted) {
    return null;
  }
  initAttempted = true;

  try {
    const serviceAccount = loadServiceAccountFromEnv();
    if (!serviceAccount) {
      return null;
    }

    const existingApps = sdk.getApps();
    if (Array.isArray(existingApps) && existingApps.length > 0) {
      cachedApp = sdk.getApp();
      return cachedApp;
    }

    cachedApp = sdk.initializeApp({
      credential: sdk.cert(serviceAccount),
    });
    return cachedApp;
  } catch (err) {
    // Log only a safe high-level message — never log credentials or private keys.
    console.warn('Firebase Admin initialization skipped:', err.message);
    cachedApp = null;
    return null;
  }
}

function isConfigured() {
  return getFirebaseApp() !== null;
}

function stringifyDataPayload(data) {
  if (!data || typeof data !== 'object') {
    return {};
  }
  const result = {};
  for (const [key, value] of Object.entries(data)) {
    if (value !== undefined && value !== null) {
      result[String(key)] = String(value);
    }
  }
  return result;
}

/**
 * Sends a single FCM notification to a mobile device token.
 *
 * Returns a structured result distinguishing unconfigured state, confirmed
 * invalid-token errors (eligible for DB pruning), and transient failures.
 * Never logs raw device tokens or credentials.
 */
async function sendToToken({
  token,
  title,
  body,
  data = {},
  channelId = DEFAULT_ANDROID_CHANNEL_ID,
}) {
  const app = getFirebaseApp();
  if (!app) {
    return {
      ok: false,
      unconfigured: true,
      invalidToken: false,
      errorCode: 'fcm/not-configured',
      message: 'Firebase messaging is not configured',
    };
  }

  const message = {
    token,
    notification: {
      title: String(title || 'Kheyal'),
      body: String(body || ''),
    },
    data: stringifyDataPayload(data),
    android: {
      priority: 'high',
      notification: {
        channelId: String(channelId || DEFAULT_ANDROID_CHANNEL_ID),
      },
    },
  };

  try {
    const messageId = await sdk.getMessaging(app).send(message);
    return {
      ok: true,
      unconfigured: false,
      invalidToken: false,
      messageId,
    };
  } catch (err) {
    const errorCode = err && typeof err.code === 'string' ? err.code : 'fcm/unknown-error';
    const invalidToken = isInvalidTokenError(errorCode);
    return {
      ok: false,
      unconfigured: false,
      invalidToken,
      errorCode,
      message: err && err.message ? err.message : 'FCM delivery failed',
    };
  }
}

function _resetForTesting() {
  cachedApp = null;
  initAttempted = false;
  sdk = defaultSdk;
}

function _setAdminForTesting(mockSdk) {
  cachedApp = null;
  initAttempted = false;
  sdk = mockSdk || defaultSdk;
}

module.exports = {
  isConfigured,
  isInvalidTokenError,
  sendToToken,
  DEFAULT_ANDROID_CHANNEL_ID,
  INVALID_TOKEN_ERROR_CODES,
  _resetForTesting,
  _setAdminForTesting,
};
