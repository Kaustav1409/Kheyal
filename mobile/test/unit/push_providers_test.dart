import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kheyal_mobile/core/network/api_exception.dart';
import 'package:kheyal_mobile/core/router/route_paths.dart';
import 'package:kheyal_mobile/core/storage/secure_token_storage.dart';
import 'package:kheyal_mobile/features/auth/data/auth_repository.dart';
import 'package:kheyal_mobile/features/auth/data/user_model.dart';
import 'package:kheyal_mobile/features/auth/providers/auth_controller.dart';
import 'package:kheyal_mobile/features/notifications/data/device_push_repository.dart';
import 'package:kheyal_mobile/features/notifications/data/push_notification_service.dart';
import 'package:kheyal_mobile/features/notifications/data/reminder_feed_model.dart';
import 'package:kheyal_mobile/features/notifications/data/reminders_repository.dart';
import 'package:kheyal_mobile/features/notifications/providers/push_providers.dart';
import 'package:kheyal_mobile/features/notifications/providers/reminders_providers.dart';

class _PushFakeTokenStorage implements TokenStorage {
  String? token = 'tok_a';
  bool onboarding = true;

  @override
  Future<void> deleteToken() async => token = null;
  @override
  Future<bool> readOnboardingCompleted() async => onboarding;
  @override
  Future<String?> readToken() async => token;
  @override
  Future<void> writeOnboardingCompleted(bool completed) async =>
      onboarding = completed;
  @override
  Future<void> writeToken(String value) async => token = value;
}

class _PushFakeAuthRepository implements AuthRepository {
  UserModel activeUser = UserModel(
    id: 'user-a',
    email: 'a@college.edu',
    displayName: 'Aarav',
    timezone: 'Asia/Kolkata',
    createdAt: DateTime.utc(2026, 12, 9),
  );
  int logoutCalls = 0;

  @override
  Future<UserModel> getMe({bool skipUnauthorizedHandler = false}) async =>
      activeUser;

  @override
  Future<AuthSessionResult> login({
    required String email,
    required String password,
  }) async {
    return AuthSessionResult(
      user: activeUser,
      sessionToken: 'tok_${activeUser.id}',
      expiresAt: DateTime.utc(2026, 12, 20),
    );
  }

  @override
  Future<void> logout() async {
    logoutCalls++;
  }

  @override
  Future<AuthSessionResult> signup({
    required String email,
    required String password,
    String? displayName,
    String? timezone,
  }) =>
      throw UnimplementedError();
}

class _FakePushService implements PushNotificationService {
  @override
  bool isAvailable = true;

  @override
  String platform = 'android';

  PushPermissionStatus permissionStatus = PushPermissionStatus.notDetermined;
  PushPermissionStatus requestPermissionResult = PushPermissionStatus.authorized;
  String? token = 'fcm_token_a_1';
  bool deleteTokenResult = true;
  String? initialRoute;

  int initializeCalls = 0;
  int deleteTokenCalls = 0;
  final List<String> callLog = [];

  void Function(PushMessageEvent event)? onForegroundMessageCb;
  void Function(String route)? onNotificationTapCb;
  final StreamController<String> tokenRefreshController =
      StreamController<String>.broadcast();

  @override
  Future<void> initialize({
    required void Function(PushMessageEvent event) onForegroundMessage,
    required void Function(String route) onNotificationTap,
  }) async {
    initializeCalls++;
    onForegroundMessageCb = onForegroundMessage;
    onNotificationTapCb = onNotificationTap;
  }

  @override
  Future<PushPermissionStatus> getPermissionStatus() async => permissionStatus;

  @override
  Future<PushPermissionStatus> requestPermission() async {
    permissionStatus = requestPermissionResult;
    return requestPermissionResult;
  }

  @override
  Future<String?> getToken() async => token;

  @override
  Stream<String> get onTokenRefresh => tokenRefreshController.stream;

  @override
  Future<bool> deleteToken() async {
    deleteTokenCalls++;
    callLog.add('deleteToken');
    return deleteTokenResult;
  }

  @override
  Future<String?> consumeInitialRoute() async {
    final route = initialRoute;
    initialRoute = null;
    return route;
  }

  void dispose() {
    tokenRefreshController.close();
  }
}

class _FakeDevicePushRepository implements DevicePushRepository {
  DevicePushStatus status = const DevicePushStatus(configured: true, count: 0);
  final List<({String platform, String token})> registered = [];
  final List<String> unregistered = [];
  final List<String> callLog;
  Object? unregisterError;
  Object? registerError;

  _FakeDevicePushRepository(this.callLog);

  @override
  Future<DevicePushStatus> getStatus() async => status;

  @override
  Future<void> registerToken({
    required String platform,
    required String fcmToken,
    String? deviceName,
  }) async {
    if (registerError != null) throw registerError!;
    registered.add((platform: platform, token: fcmToken));
    callLog.add('register:$fcmToken');
    status = DevicePushStatus(configured: status.configured, count: registered.length);
  }

  @override
  Future<void> unregisterToken({required String fcmToken}) async {
    callLog.add('unregister:$fcmToken');
    if (unregisterError != null) throw unregisterError!;
    unregistered.add(fcmToken);
  }

  @override
  Future<TestPushSummary> sendTestPush() async => const TestPushSummary(
        deliveredCount: 1,
        mobileConfigured: true,
        mobileDelivered: 1,
      );
}

class _PushFakeRemindersRepo implements RemindersRepository {
  int getFeedCalls = 0;

  @override
  Future<RemindersFeedResponse> getFeed({
    int limit = 50,
    bool unreadOnly = false,
  }) async {
    getFeedCalls++;
    return RemindersFeedResponse.empty;
  }

  @override
  Future<DateTime> markOpened(String reminderId) async => DateTime.now();
}

Future<void> _flushMicrotasks() async {
  for (var i = 0; i < 6; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  group('PushNotificationController (M3.4b Lifecycle, Logout Rotation & Isolation)', () {
    test('degrades cleanly to notConfigured when Firebase is unavailable', () async {
      final service = _FakePushService()..isAvailable = false;
      addTearDown(service.dispose);
      final repo = _FakeDevicePushRepository(service.callLog);

      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(_PushFakeTokenStorage()),
          authRepositoryProvider.overrideWithValue(_PushFakeAuthRepository()),
          pushNotificationServiceProvider.overrideWithValue(service),
          devicePushRepositoryProvider.overrideWithValue(repo),
          remindersRepositoryProvider.overrideWithValue(_PushFakeRemindersRepo()),
        ],
      );
      addTearDown(container.dispose);

      await container.read(authControllerProvider.notifier).bootstrap();
      container.read(pushNotificationControllerProvider);
      await _flushMicrotasks();

      final state = container.read(pushNotificationControllerProvider);
      expect(state.status, PushRegistrationStatus.notConfigured);
      expect(repo.registered, isEmpty);
      expect(service.initializeCalls, 0);
    });

    test('auto-registers when permission is granted, never reports enabled if token is null, and handles tap/foreground events', () async {
      final service = _FakePushService()
        ..isAvailable = true
        ..permissionStatus = PushPermissionStatus.authorized
        ..token = 'fcm_tok_authorized'
        ..initialRoute = RoutePaths.notifications;
      addTearDown(service.dispose);
      final repo = _FakeDevicePushRepository(service.callLog);
      final remRepo = _PushFakeRemindersRepo();

      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(_PushFakeTokenStorage()),
          authRepositoryProvider.overrideWithValue(_PushFakeAuthRepository()),
          pushNotificationServiceProvider.overrideWithValue(service),
          devicePushRepositoryProvider.overrideWithValue(repo),
          remindersRepositoryProvider.overrideWithValue(remRepo),
        ],
      );
      addTearDown(container.dispose);

      await container.read(authControllerProvider.notifier).bootstrap();
      await container.read(remindersFeedProvider.future);
      container.read(pushNotificationControllerProvider);
      await _flushMicrotasks();

      final state = container.read(pushNotificationControllerProvider);
      expect(state.status, PushRegistrationStatus.enabled);
      expect(repo.registered.single.token, 'fcm_tok_authorized');
      expect(
        container.read(pendingNotificationRouteProvider),
        RoutePaths.notifications,
      );

      // Foreground message triggers Notification Centre refresh
      final beforeCalls = remRepo.getFeedCalls;
      service.onForegroundMessageCb?.call(
        const PushMessageEvent(
          title: 'Due in 6 hours',
          body: 'Start now',
          route: RoutePaths.notifications,
        ),
      );
      await _flushMicrotasks();
      expect(remRepo.getFeedCalls, greaterThan(beforeCalls));

      // onTokenRefresh re-registers new token cleanly
      service.tokenRefreshController.add('fcm_tok_refreshed');
      await _flushMicrotasks();
      expect(repo.registered.last.token, 'fcm_tok_refreshed');
    });

    test('never reports enabled when permission is granted but token is null', () async {
      final service = _FakePushService()
        ..isAvailable = true
        ..permissionStatus = PushPermissionStatus.authorized
        ..token = null;
      addTearDown(service.dispose);
      final repo = _FakeDevicePushRepository(service.callLog);

      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(_PushFakeTokenStorage()),
          authRepositoryProvider.overrideWithValue(_PushFakeAuthRepository()),
          pushNotificationServiceProvider.overrideWithValue(service),
          devicePushRepositoryProvider.overrideWithValue(repo),
          remindersRepositoryProvider.overrideWithValue(_PushFakeRemindersRepo()),
        ],
      );
      addTearDown(container.dispose);

      await container.read(authControllerProvider.notifier).bootstrap();
      container.read(pushNotificationControllerProvider);
      await _flushMicrotasks();

      expect(
        container.read(pushNotificationControllerProvider).status,
        PushRegistrationStatus.notRegistered,
      );
      expect(repo.registered, isEmpty);
    });

    test('logout executes DELETE /push/devices BEFORE deleteToken(), runs both independently on failure, and never blocks logout', () async {
      final service = _FakePushService()
        ..isAvailable = true
        ..permissionStatus = PushPermissionStatus.authorized
        ..token = 'fcm_tok_logout';
      addTearDown(service.dispose);
      final repo = _FakeDevicePushRepository(service.callLog)
        ..unregisterError = const ApiException(message: 'Network timeout');
      final authRepo = _PushFakeAuthRepository();
      final storage = _PushFakeTokenStorage();

      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          authRepositoryProvider.overrideWithValue(authRepo),
          pushNotificationServiceProvider.overrideWithValue(service),
          devicePushRepositoryProvider.overrideWithValue(repo),
          remindersRepositoryProvider.overrideWithValue(_PushFakeRemindersRepo()),
          beforeLogoutHookProvider.overrideWith(
            (ref) => () async {
              await ref
                  .read(pushNotificationControllerProvider.notifier)
                  .unregisterAndRotateOnLogout();
            },
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(authControllerProvider.notifier).bootstrap();
      container.read(pushNotificationControllerProvider);
      await _flushMicrotasks();

      service.callLog.clear();

      // Even though DELETE /push/devices throws, deleteToken() AND session logout MUST still execute!
      await container.read(authControllerProvider.notifier).logout();

      expect(service.callLog, ['unregister:fcm_tok_logout', 'deleteToken']);
      expect(authRepo.logoutCalls, 1);
      expect(storage.token, isNull);
      expect(
        container.read(authControllerProvider).status,
        AuthStatus.unauthenticated,
      );
    });

    test('enableNotifications handles permission denial and account switch prevents stale registration', () async {
      final service = _FakePushService()
        ..isAvailable = true
        ..permissionStatus = PushPermissionStatus.notDetermined
        ..requestPermissionResult = PushPermissionStatus.denied;
      addTearDown(service.dispose);
      final repo = _FakeDevicePushRepository(service.callLog);
      final authRepo = _PushFakeAuthRepository();

      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(_PushFakeTokenStorage()),
          authRepositoryProvider.overrideWithValue(authRepo),
          pushNotificationServiceProvider.overrideWithValue(service),
          devicePushRepositoryProvider.overrideWithValue(repo),
          remindersRepositoryProvider.overrideWithValue(_PushFakeRemindersRepo()),
        ],
      );
      addTearDown(container.dispose);

      await container.read(authControllerProvider.notifier).bootstrap();
      container.read(pushNotificationControllerProvider);
      await _flushMicrotasks();

      final err = await container
          .read(pushNotificationControllerProvider.notifier)
          .enableNotifications();
      expect(err, contains('permission denied'));
      expect(
        container.read(pushNotificationControllerProvider).status,
        PushRegistrationStatus.permissionDenied,
      );

      // Logout clears push state and ignores late token refresh
      await container.read(authControllerProvider.notifier).logout();
      await _flushMicrotasks();
      service.tokenRefreshController.add('fcm_stale_after_logout');
      await _flushMicrotasks();
      expect(repo.registered, isEmpty);
    });
  });
}
