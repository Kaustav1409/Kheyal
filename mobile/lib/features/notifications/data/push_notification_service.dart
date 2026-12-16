import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../../../core/router/route_paths.dart';

/// Android notification channel matching M3.4a backend `DEFAULT_ANDROID_CHANNEL_ID`.
const String kheyalRemindersChannelId = 'kheyal_reminders';
const String kheyalRemindersChannelName = 'Deadline Reminders';
const String kheyalRemindersChannelDescription =
    'Urgent 48h, 24h, 6h, and date-only deadline reminders from Kheyal.';

enum PushPermissionStatus {
  authorized,
  provisional,
  denied,
  notDetermined,
  unavailable,
}

@immutable
class PushMessageEvent {
  const PushMessageEvent({
    required this.title,
    required this.body,
    required this.route,
    this.reminderId,
    this.deadlineId,
  });

  final String title;
  final String body;
  final String route;
  final String? reminderId;
  final String? deadlineId;
}

/// Testable abstraction over Firebase Messaging + local heads-up notifications.
///
/// Every method degrades safely when Firebase is not configured on the device
/// (e.g., builds without `google-services.json`, CI, or widget tests).
abstract class PushNotificationService {
  bool get isAvailable;

  String get platform;

  /// Registers foreground/tap handlers idempotently (at most once).
  Future<void> initialize({
    required void Function(PushMessageEvent event) onForegroundMessage,
    required void Function(String route) onNotificationTap,
  });

  Future<PushPermissionStatus> getPermissionStatus();

  Future<PushPermissionStatus> requestPermission();

  Future<String?> getToken();

  Stream<String> get onTokenRefresh;

  /// Best-effort deletion of the local Firebase Instance ID token so the next
  /// account logging in on this device receives a distinct token.
  /// Returns `true` if deletion succeeded, `false` otherwise (never throws).
  Future<bool> deleteToken();

  /// Returns the target route if the app was launched from a terminated-state
  /// notification tap, consuming it once.
  Future<String?> consumeInitialRoute();
}

/// Top-level background FCM handler required by `firebase_messaging`.
@pragma('vm:entry-point')
Future<void> kheyalFirebaseBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (_) {
    // Firebase absent or already initialized — ignore safely.
  }
}

class FirebasePushNotificationService implements PushNotificationService {
  FirebasePushNotificationService({
    FlutterLocalNotificationsPlugin? localNotifications,
    this.isAvailableOverride,
    this.deleteTokenOverride,
  }) : _localNotifications =
            localNotifications ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _localNotifications;
  @visibleForTesting
  final bool Function()? isAvailableOverride;
  @visibleForTesting
  final Future<void> Function()? deleteTokenOverride;
  bool _initialized = false;
  bool _initialMessageConsumed = false;
  void Function(PushMessageEvent event)? _onForegroundMessage;
  void Function(String route)? _onNotificationTap;
  StreamSubscription<RemoteMessage>? _foregroundSub;
  StreamSubscription<RemoteMessage>? _openedAppSub;

  @override
  bool get isAvailable {
    if (isAvailableOverride != null) {
      return isAvailableOverride!();
    }
    try {
      return Firebase.apps.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  @override
  String get platform {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return 'ios';
    }
    return 'android';
  }

  static PushPermissionStatus _mapAuthorizationStatus(
    AuthorizationStatus status,
  ) {
    switch (status) {
      case AuthorizationStatus.authorized:
        return PushPermissionStatus.authorized;
      case AuthorizationStatus.provisional:
        return PushPermissionStatus.provisional;
      case AuthorizationStatus.denied:
      case AuthorizationStatus.deniedPermanently:
        return PushPermissionStatus.denied;
      case AuthorizationStatus.notDetermined:
        return PushPermissionStatus.notDetermined;
    }
  }

  static String _routeFromData(Map<String, dynamic> data) {
    final raw = data['route'];
    if (raw is String && raw.startsWith('/')) {
      return raw;
    }
    return RoutePaths.notifications;
  }

  @override
  Future<void> initialize({
    required void Function(PushMessageEvent event) onForegroundMessage,
    required void Function(String route) onNotificationTap,
  }) async {
    // M34C-H-01: Always refresh callbacks so account switches never retain
    // stale closures from an earlier authenticated session, while keeping
    // plugin/stream listener registration strictly idempotent.
    _onForegroundMessage = onForegroundMessage;
    _onNotificationTap = onNotificationTap;

    if (_initialized || !isAvailable) return;
    _initialized = true;

    try {
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinInit = DarwinInitializationSettings();
      const initSettings = InitializationSettings(
        android: androidInit,
        iOS: darwinInit,
      );

      await _localNotifications.initialize(
        initSettings,
        onDidReceiveNotificationResponse: (response) {
          final payload = response.payload;
          final route =
              (payload != null && payload.startsWith('/'))
                  ? payload
                  : RoutePaths.notifications;
          _onNotificationTap?.call(route);
        },
      );

      const androidChannel = AndroidNotificationChannel(
        kheyalRemindersChannelId,
        kheyalRemindersChannelName,
        description: kheyalRemindersChannelDescription,
        importance: Importance.high,
      );

      await _localNotifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(androidChannel);

      _foregroundSub = FirebaseMessaging.onMessage.listen((message) async {
        final title = message.notification?.title ??
            (message.data['title'] as String?) ??
            'Kheyal Reminder';
        final body = message.notification?.body ??
            (message.data['body'] as String?) ??
            '';
        final route = _routeFromData(message.data);

        // Display foreground heads-up banner on Android/iOS.
        try {
          await _localNotifications.show(
            message.hashCode,
            title,
            body,
            const NotificationDetails(
              android: AndroidNotificationDetails(
                kheyalRemindersChannelId,
                kheyalRemindersChannelName,
                channelDescription: kheyalRemindersChannelDescription,
                importance: Importance.high,
                priority: Priority.high,
                icon: '@mipmap/ic_launcher',
              ),
              iOS: DarwinNotificationDetails(),
            ),
            payload: route,
          );
        } catch (_) {
          // Non-fatal: still notify in-app listener so Notification Centre refreshes.
        }

        _onForegroundMessage?.call(
          PushMessageEvent(
            title: title,
            body: body,
            route: route,
            reminderId: message.data['reminderId'] as String?,
            deadlineId: message.data['deadlineId'] as String?,
          ),
        );
      });

      _openedAppSub = FirebaseMessaging.onMessageOpenedApp.listen((message) {
        _onNotificationTap?.call(_routeFromData(message.data));
      });
    } catch (_) {
      // Allow re-initialization if Firebase becomes ready later.
      _initialized = false;
    }
  }

  @override
  Future<PushPermissionStatus> getPermissionStatus() async {
    if (!isAvailable) return PushPermissionStatus.unavailable;
    try {
      final settings =
          await FirebaseMessaging.instance.getNotificationSettings();
      return _mapAuthorizationStatus(settings.authorizationStatus);
    } catch (_) {
      return PushPermissionStatus.unavailable;
    }
  }

  @override
  Future<PushPermissionStatus> requestPermission() async {
    if (!isAvailable) return PushPermissionStatus.unavailable;
    try {
      final settings = await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      return _mapAuthorizationStatus(settings.authorizationStatus);
    } catch (_) {
      return PushPermissionStatus.unavailable;
    }
  }

  @override
  Future<String?> getToken() async {
    if (!isAvailable) return null;
    try {
      // ignore: deprecated_member_use
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null || token.trim().isEmpty) return null;
      return token.trim();
    } catch (_) {
      return null;
    }
  }

  @override
  Stream<String> get onTokenRefresh {
    if (!isAvailable) {
      return const Stream<String>.empty();
    }
    try {
      return FirebaseMessaging.instance.onRegistered;
    } catch (_) {
      return const Stream<String>.empty();
    }
  }

  @override
  Future<bool> deleteToken() async {
    if (!isAvailable) return false;
    try {
      if (deleteTokenOverride != null) {
        await deleteTokenOverride!();
      } else {
        // M34C-M-01: Intentionally use deleteToken() rather than unregister().
        // In firebase_messaging 17.1.0 on Android, unregister() only unregisters
        // the Firebase Installation ID (FID) and leaves the cached FCM
        // registration token returned by getToken() unchanged. deleteToken()
        // invokes FirebaseMessaging.getInstance().deleteToken() so the next
        // account receives a rotated FCM registration token.
        // ignore: deprecated_member_use
        await FirebaseMessaging.instance.deleteToken();
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<String?> consumeInitialRoute() async {
    if (!isAvailable || _initialMessageConsumed) return null;
    _initialMessageConsumed = true;
    try {
      final initial = await FirebaseMessaging.instance.getInitialMessage();
      if (initial == null) return null;
      return _routeFromData(initial.data);
    } catch (_) {
      return null;
    }
  }

  @visibleForTesting
  void debugTriggerForegroundMessage(PushMessageEvent event) {
    _onForegroundMessage?.call(event);
  }

  @visibleForTesting
  void debugTriggerNotificationTap(String route) {
    _onNotificationTap?.call(route);
  }

  void dispose() {
    _onForegroundMessage = null;
    _onNotificationTap = null;
    _foregroundSub?.cancel();
    _openedAppSub?.cancel();
    _foregroundSub = null;
    _openedAppSub = null;
    _initialized = false;
  }
}
