const { getPublicKey, webpush } = require('../config/push');
const fcm = require('../config/fcm');
const pushSubscriptionRepository = require('../repositories/pushSubscriptionRepository');
const deviceTokenRepository = require('../repositories/deviceTokenRepository');

function getVapidKey(req, res) {
  return res.status(200).json({
    publicKey: getPublicKey(),
  });
}

async function subscribe(req, res, next) {
  try {
    const { endpoint, keys } = req.body;
    const subscription = await pushSubscriptionRepository.upsert({
      userId: req.user.id,
      endpoint,
      p256dh: keys.p256dh,
      auth: keys.auth,
    });

    return res.status(201).json({
      success: true,
      message: 'Push subscription registered successfully',
      subscriptionId: subscription.id,
    });
  } catch (err) {
    next(err);
  }
}

async function unsubscribe(req, res, next) {
  try {
    const { endpoint } = req.body;
    await pushSubscriptionRepository.deleteByEndpointAndUser({
      endpoint,
      userId: req.user.id,
    });

    return res.status(200).json({
      success: true,
      message: 'Push subscription removed successfully',
    });
  } catch (err) {
    next(err);
  }
}

async function getDeviceStatus(req, res, next) {
  try {
    const count = await deviceTokenRepository.countByUserId(req.user.id);
    return res.status(200).json({
      configured: fcm.isConfigured(),
      count,
    });
  } catch (err) {
    next(err);
  }
}

async function registerDevice(req, res, next) {
  try {
    const { platform, fcmToken, deviceName } = req.body;
    const device = await deviceTokenRepository.upsertToken({
      userId: req.user.id,
      platform,
      fcmToken,
      deviceName: deviceName || null,
    });

    return res.status(201).json({
      success: true,
      message: 'Device push token registered successfully',
      device: {
        id: device.id,
        platform: device.platform,
        deviceName: device.deviceName,
        lastSeenAt: device.lastSeenAt,
      },
    });
  } catch (err) {
    next(err);
  }
}

async function unregisterDevice(req, res, next) {
  try {
    const { fcmToken } = req.body;
    const deleted = await deviceTokenRepository.deleteTokenForUser({
      userId: req.user.id,
      fcmToken,
    });

    return res.status(200).json({
      success: true,
      removed: Boolean(deleted),
      message: 'Device push token unregistered successfully',
    });
  } catch (err) {
    next(err);
  }
}

async function sendTestNotification(req, res, next) {
  try {
    const [subscriptions, mobileDevices] = await Promise.all([
      pushSubscriptionRepository.findByUserId(req.user.id),
      deviceTokenRepository.findByUserId(req.user.id),
    ]);

    if (subscriptions.length === 0 && mobileDevices.length === 0) {
      return res.status(400).json({
        error: 'No active push subscriptions found. Please enable push notifications on this device first.',
      });
    }

    const testTitle = 'Kheyal — Notification Test';
    const testBody = 'Your Kheyal push notifications are working properly.';

    const webPayload = JSON.stringify({
      title: testTitle,
      body: testBody,
      tag: 'kheyal-test',
      data: {
        url: '/settings',
      },
    });

    // Channel 1: Web Push (isolated)
    let webDelivered = 0;
    for (const sub of subscriptions) {
      const pushConfig = {
        endpoint: sub.endpoint,
        keys: {
          p256dh: sub.p256dh,
          auth: sub.auth,
        },
      };

      try {
        await webpush.sendNotification(pushConfig, webPayload);
        webDelivered++;
      } catch (err) {
        if (err.statusCode === 404 || err.statusCode === 410) {
          await pushSubscriptionRepository.deleteByEndpoint(sub.endpoint);
        } else {
          console.warn('Failed to send test web push:', err.message);
        }
      }
    }

    // Channel 2: Mobile FCM (isolated)
    let mobileDelivered = 0;
    const fcmConfigured = fcm.isConfigured();
    if (mobileDevices.length > 0 && fcmConfigured) {
      for (const device of mobileDevices) {
        try {
          const result = await fcm.sendToToken({
            token: device.fcmToken,
            title: testTitle,
            body: testBody,
            data: {
              kind: 'test',
              route: '/notifications',
            },
          });

          if (result.ok) {
            mobileDelivered++;
          } else if (result.invalidToken) {
            await deviceTokenRepository.deleteByToken(device.fcmToken);
          }
        } catch (err) {
          console.warn('Failed to send test FCM notification:', err.message);
        }
      }
    }

    const deliveredCount = webDelivered + mobileDelivered;
    const totalSubscriptions = subscriptions.length + mobileDevices.length;

    return res.status(200).json({
      success: true,
      message: 'Test notification sent successfully',
      deliveredCount,
      totalSubscriptions,
      web: {
        attempted: subscriptions.length,
        delivered: webDelivered,
      },
      mobile: {
        configured: fcmConfigured,
        attempted: fcmConfigured ? mobileDevices.length : 0,
        registered: mobileDevices.length,
        delivered: mobileDelivered,
      },
    });
  } catch (err) {
    next(err);
  }
}

module.exports = {
  getVapidKey,
  subscribe,
  unsubscribe,
  getDeviceStatus,
  registerDevice,
  unregisterDevice,
  sendTestNotification,
};
