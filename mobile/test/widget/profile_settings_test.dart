import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kheyal_mobile/core/network/api_exception.dart';
import 'package:kheyal_mobile/core/router/app_router.dart';
import 'package:kheyal_mobile/core/storage/secure_token_storage.dart';
import 'package:kheyal_mobile/core/theme/kheyal_theme.dart';
import 'package:kheyal_mobile/features/auth/data/auth_repository.dart';
import 'package:kheyal_mobile/features/auth/data/user_model.dart';
import 'package:kheyal_mobile/features/auth/providers/auth_controller.dart';
import 'package:kheyal_mobile/features/deadlines/data/deadline_model.dart';
import 'package:kheyal_mobile/features/deadlines/data/deadline_repository.dart';
import 'package:kheyal_mobile/features/deadlines/providers/deadlines_providers.dart';
import 'package:kheyal_mobile/features/notifications/data/device_push_repository.dart';
import 'package:kheyal_mobile/features/notifications/data/push_notification_service.dart';
import 'package:kheyal_mobile/features/notifications/providers/push_providers.dart';
import 'package:kheyal_mobile/features/preferences/data/preferences_repository.dart';
import 'package:kheyal_mobile/features/preferences/data/user_preferences_model.dart';
import 'package:kheyal_mobile/features/preferences/presentation/profile_settings_screen.dart';
import 'package:kheyal_mobile/features/preferences/providers/preferences_providers.dart';

class _WidgetFakeTokenStorage implements TokenStorage {
  @override
  Future<void> deleteToken() async {}
  @override
  Future<bool> readOnboardingCompleted() async => true;
  @override
  Future<String?> readToken() async => 'valid_tok';
  @override
  Future<void> writeOnboardingCompleted(bool completed) async {}
  @override
  Future<void> writeToken(String value) async {}
}

class _WidgetFakeAuthRepo implements AuthRepository {
  @override
  Future<UserModel> getMe({bool skipUnauthorizedHandler = false}) async =>
      UserModel(
        id: 'u-1',
        email: 'student@college.edu',
        displayName: 'Kaustav Ghosh',
        timezone: 'Asia/Kolkata',
        createdAt: DateTime.utc(2026, 12, 9),
      );
  @override
  Future<AuthSessionResult> login({
    required String email,
    required String password,
  }) =>
      throw UnimplementedError();
  @override
  Future<void> logout() async {}
  @override
  Future<AuthSessionResult> signup({
    required String email,
    required String password,
    String? displayName,
    String? timezone,
  }) =>
      throw UnimplementedError();
}

class _WidgetFakeDeadlineRepo implements DeadlineRepository {
  @override
  Future<RankedNextResponse> getNext() async =>
      const RankedNextResponse(rankedDeadlines: [], overdueCount: 0);
  @override
  Future<List<DeadlineModel>> list({
    String status = 'active',
    String? subject,
  }) async =>
      const [];
  @override
  Future<CreateDeadlineResult> create({
    required String title,
    String? subject,
    DateTime? dueAt,
    bool hasDueTime = true,
    double? effortHours,
  }) =>
      throw UnimplementedError();
  @override
  Future<void> delete(String id) async {}
  @override
  Future<DeadlineModel> getById(String id) => throw UnimplementedError();
  @override
  Future<ParsedDeadlinePreview> parse({
    required String text,
    String? timezone,
  }) =>
      throw UnimplementedError();
  @override
  Future<DeadlineModel> update(
    String id, {
    String? title,
    String? subject,
    bool clearSubject = false,
    DateTime? dueAt,
    bool clearDueAt = false,
    bool? hasDueTime,
    double? effortHours,
    bool clearEffortHours = false,
    String? status,
  }) =>
      throw UnimplementedError();
}

class _WidgetFakePreferencesRepo implements PreferencesRepository {
  UserPreferencesModel prefs = const UserPreferencesModel(
    displayName: 'Kaustav Ghosh',
    email: 'student@college.edu',
    timezone: 'Asia/Kolkata',
    startByBufferHours: 2.0,
    quietHoursStart: '23:00',
    quietHoursEnd: '07:00',
    onboardingCompleted: true,
  );
  ApiException? loadError;
  int updateCalls = 0;

  @override
  Future<UserPreferencesModel> getPreferences() async {
    if (loadError != null) throw loadError!;
    return prefs;
  }

  @override
  Future<UserPreferencesModel> updatePreferences({
    String? displayName,
    bool clearDisplayName = false,
    String? timezone,
    double? startByBufferHours,
    String? quietHoursStart,
    String? quietHoursEnd,
    bool? onboardingCompleted,
  }) async {
    updateCalls++;
    prefs = UserPreferencesModel(
      displayName: clearDisplayName ? null : (displayName ?? prefs.displayName),
      email: prefs.email,
      timezone: timezone ?? prefs.timezone,
      startByBufferHours: startByBufferHours ?? prefs.startByBufferHours,
      quietHoursStart: quietHoursStart ?? prefs.quietHoursStart,
      quietHoursEnd: quietHoursEnd ?? prefs.quietHoursEnd,
      onboardingCompleted: onboardingCompleted ?? prefs.onboardingCompleted,
    );
    return prefs;
  }
}

void _setViewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

class _SettingsFakePushService implements PushNotificationService {
  @override
  bool isAvailable = true;

  @override
  String platform = 'android';

  PushPermissionStatus permissionStatus = PushPermissionStatus.notDetermined;
  PushPermissionStatus requestResult = PushPermissionStatus.authorized;
  String? token = 'fcm_settings_tok';

  @override
  Future<void> initialize({
    required void Function(PushMessageEvent event) onForegroundMessage,
    required void Function(String route) onNotificationTap,
  }) async {}

  @override
  Future<PushPermissionStatus> getPermissionStatus() async => permissionStatus;

  @override
  Future<PushPermissionStatus> requestPermission() async {
    permissionStatus = requestResult;
    return requestResult;
  }

  @override
  Future<String?> getToken() async => token;

  @override
  Stream<String> get onTokenRefresh => const Stream<String>.empty();

  @override
  Future<bool> deleteToken() async => true;

  @override
  Future<String?> consumeInitialRoute() async => null;
}

class _SettingsFakeDevicePushRepo implements DevicePushRepository {
  int registeredCount = 0;
  int testPushCalls = 0;

  @override
  Future<DevicePushStatus> getStatus() async =>
      DevicePushStatus(configured: true, count: registeredCount);

  @override
  Future<void> registerToken({
    required String platform,
    required String fcmToken,
    String? deviceName,
  }) async {
    registeredCount++;
  }

  @override
  Future<void> unregisterToken({required String fcmToken}) async {}

  @override
  Future<TestPushSummary> sendTestPush() async {
    testPushCalls++;
    return const TestPushSummary(
      deliveredCount: 1,
      mobileConfigured: true,
      mobileDelivered: 1,
    );
  }
}

Future<ProviderContainer> _pumpSettings(
  WidgetTester tester,
  _WidgetFakePreferencesRepo prefRepo, {
  VoidCallback? onLogout,
  PushNotificationService? pushService,
  DevicePushRepository? devicePushRepo,
}) async {
  final container = ProviderContainer(
    overrides: [
      splashMinDurationProvider.overrideWithValue(Duration.zero),
      tokenStorageProvider.overrideWithValue(_WidgetFakeTokenStorage()),
      authRepositoryProvider.overrideWithValue(_WidgetFakeAuthRepo()),
      deadlineRepositoryProvider.overrideWithValue(_WidgetFakeDeadlineRepo()),
      preferencesRepositoryProvider.overrideWithValue(prefRepo),
      if (pushService != null)
        pushNotificationServiceProvider.overrideWithValue(pushService),
      if (devicePushRepo != null)
        devicePushRepositoryProvider.overrideWithValue(devicePushRepo),
    ],
  );
  addTearDown(container.dispose);
  await container.read(authControllerProvider.notifier).bootstrap();

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: KheyalTheme.light(useGoogleFonts: false),
        home: Scaffold(
          body: ProfileSettingsScreen(
            isLoggingOut: false,
            onLogout: onLogout ?? () {},
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  group('ProfileSettingsScreen (Stitch Screen 17 — M3.2)', () {
    testWidgets('renders profile, timezone, buffer, quiet hours, accurate push status, and updates preferences live', (tester) async {
      _setViewport(tester, const Size(393, 852));
      final repo = _WidgetFakePreferencesRepo();

      await _pumpSettings(tester, repo);

      expect(find.text('Profile & Settings'), findsOneWidget);
      expect(find.text('Kaustav Ghosh'), findsOneWidget);
      expect(find.text('student@college.edu'), findsOneWidget);
      expect(find.text('2h'), findsWidgets);

      // Update start-by buffer via 4h quick chip
      await tester.tap(find.byKey(const ValueKey('settings_buffer_chip_4')));
      await tester.pumpAndSettle();
      expect(repo.prefs.startByBufferHours, 4.0);
      expect(find.text('4h'), findsWidgets);

      // Disable quiet hours via toggle button
      final toggleBtn =
          find.byKey(const ValueKey('settings_toggle_quiet_hours_button'));
      await tester.ensureVisible(toggleBtn);
      await tester.pumpAndSettle();
      await tester.tap(toggleBtn);
      await tester.pumpAndSettle();
      expect(repo.prefs.isQuietHoursEnabled, isFalse);
      expect(find.text('Off'), findsOneWidget);

      // Verify push status row remains accurately 'Not configured'
      final pushRow = find.byKey(const ValueKey('settings_push_status_row'));
      await tester.ensureVisible(pushRow);
      await tester.pumpAndSettle();
      expect(find.text('Not configured'), findsOneWidget);
    });

    testWidgets('shows retryable error state and recovers on Retry tap', (tester) async {
      _setViewport(tester, const Size(393, 852));
      final repo = _WidgetFakePreferencesRepo()
        ..loadError = const ApiException(message: 'Network unreachable');

      await _pumpSettings(tester, repo);
      expect(find.text('Network unreachable'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      repo.loadError = null;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Kaustav Ghosh'), findsOneWidget);
    });

    testWidgets('renders without overflow at 320x568 with >=48dp touch targets', (tester) async {
      _setViewport(tester, const Size(320, 568));
      final repo = _WidgetFakePreferencesRepo();

      await _pumpSettings(tester, repo);
      expect(tester.takeException(), isNull);

      final tzRowSize =
          tester.getSize(find.byKey(const ValueKey('settings_timezone_row')));
      expect(tzRowSize.height, greaterThanOrEqualTo(48));

      final logoutBtn = find.byKey(const ValueKey('settings_logout_button'));
      await tester.scrollUntilVisible(logoutBtn, 200);
      expect(tester.getSize(logoutBtn).height, greaterThanOrEqualTo(48));
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'Edit Profile save with keyboard inset changes during sheet exit throws no exception',
      (tester) async {
        _setViewport(tester, const Size(393, 852));
        final repo = _WidgetFakePreferencesRepo();

        final container = await _pumpSettings(tester, repo);

        // Open Edit Profile sheet
        await tester.tap(find.byKey(const ValueKey('settings_edit_profile_button')));
        await tester.pumpAndSettle();

        // Focus text field and simulate open soft keyboard
        final input = find.byKey(const ValueKey('settings_display_name_input'));
        await tester.tap(input);
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        await tester.pump();

        await tester.enterText(input, 'Kaustav Sen');
        await tester.pump();

        // Tap Save while keyboard is still open
        await tester.tap(find.byKey(const ValueKey('settings_save_name_button')));

        // Simulate keyboard animating down across multiple frames during sheet pop
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.takeException(), isNull);
        tester.view.viewInsets = const FakeViewPadding(bottom: 180);
        await tester.pump(const Duration(milliseconds: 32));
        expect(tester.takeException(), isNull);
        tester.view.viewInsets = FakeViewPadding.zero;
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(repo.prefs.displayName, 'Kaustav Sen');
        expect(find.text('Kaustav Sen'), findsOneWidget);
        expect(
          container.read(authControllerProvider).user?.displayName,
          'Kaustav Sen',
        );
      },
    );

    testWidgets(
      'Timezone custom input apply with keyboard inset changes during sheet exit throws no exception',
      (tester) async {
        _setViewport(tester, const Size(393, 852));
        final repo = _WidgetFakePreferencesRepo();

        await _pumpSettings(tester, repo);

        // Open Timezone sheet
        await tester.tap(find.byKey(const ValueKey('settings_timezone_row')));
        await tester.pumpAndSettle();

        // Focus custom timezone field and simulate open soft keyboard
        final input = find.byKey(const ValueKey('settings_custom_tz_input'));
        await tester.tap(input);
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        await tester.pump();

        await tester.enterText(input, 'Asia/Dubai');
        await tester.pump();

        // Tap Apply while keyboard is open
        await tester.tap(find.byKey(const ValueKey('settings_apply_custom_tz')));

        // Simulate keyboard animating down during sheet exit
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.takeException(), isNull);
        tester.view.viewInsets = const FakeViewPadding(bottom: 150);
        await tester.pump(const Duration(milliseconds: 32));
        expect(tester.takeException(), isNull);
        tester.view.viewInsets = FakeViewPadding.zero;
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(repo.prefs.timezone, 'Asia/Dubai');
      },
    );

    testWidgets(
      'M3.4b: shows Off -> Enable push notifications -> Enabled -> Send test notification live',
      (tester) async {
        _setViewport(tester, const Size(393, 852));
        final repo = _WidgetFakePreferencesRepo();
        final pushService = _SettingsFakePushService()
          ..permissionStatus = PushPermissionStatus.notDetermined
          ..requestResult = PushPermissionStatus.authorized;
        final devicePushRepo = _SettingsFakeDevicePushRepo();

        await _pumpSettings(
          tester,
          repo,
          pushService: pushService,
          devicePushRepo: devicePushRepo,
        );

        final enableBtn =
            find.byKey(const ValueKey('settings_enable_push_button'));
        await tester.scrollUntilVisible(enableBtn, 200);
        await tester.pumpAndSettle();
        expect(find.text('Enable push notifications'), findsOneWidget);

        await tester.tap(enableBtn);
        await tester.pumpAndSettle();

        expect(devicePushRepo.registeredCount, 1);
        expect(find.text('Enabled'), findsOneWidget);

        final testBtn = find.byKey(const ValueKey('settings_test_push_button'));
        expect(testBtn, findsOneWidget);
        await tester.tap(testBtn);
        await tester.pumpAndSettle();

        expect(devicePushRepo.testPushCalls, 1);
        expect(find.text('Test notification sent!'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
