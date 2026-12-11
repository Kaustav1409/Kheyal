import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kheyal_mobile/app.dart';
import 'package:kheyal_mobile/core/network/api_exception.dart';
import 'package:kheyal_mobile/core/router/app_router.dart';
import 'package:kheyal_mobile/core/storage/secure_token_storage.dart';
import 'package:kheyal_mobile/features/auth/data/auth_repository.dart';
import 'package:kheyal_mobile/features/auth/data/user_model.dart';
import 'package:kheyal_mobile/features/auth/presentation/login_screen.dart';
import 'package:kheyal_mobile/features/auth/presentation/onboarding_screen.dart';
import 'package:kheyal_mobile/features/auth/presentation/signup_screen.dart';
import 'package:kheyal_mobile/features/auth/providers/auth_controller.dart';
import 'package:kheyal_mobile/features/dashboard/presentation/home_shell_screen.dart';
import 'package:kheyal_mobile/features/deadlines/data/deadline_model.dart';
import 'package:kheyal_mobile/features/deadlines/data/deadline_repository.dart';
import 'package:kheyal_mobile/features/deadlines/providers/deadlines_providers.dart';
import 'package:kheyal_mobile/features/preferences/data/preferences_repository.dart';
import 'package:kheyal_mobile/features/preferences/data/user_preferences_model.dart';
import 'package:kheyal_mobile/features/preferences/providers/preferences_providers.dart';

class _FakeSettingsPreferencesRepository implements PreferencesRepository {
  UserPreferencesModel _prefs = const UserPreferencesModel(
    displayName: 'Kaustav Ghosh',
    email: 'student@college.edu',
    timezone: 'Asia/Kolkata',
    startByBufferHours: 2.0,
    quietHoursStart: '23:00',
    quietHoursEnd: '07:00',
    onboardingCompleted: true,
  );

  @override
  Future<UserPreferencesModel> getPreferences() async => _prefs;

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
    _prefs = UserPreferencesModel(
      displayName: clearDisplayName ? null : (displayName ?? _prefs.displayName),
      email: _prefs.email,
      timezone: timezone ?? _prefs.timezone,
      startByBufferHours: startByBufferHours ?? _prefs.startByBufferHours,
      quietHoursStart: quietHoursStart ?? _prefs.quietHoursStart,
      quietHoursEnd: quietHoursEnd ?? _prefs.quietHoursEnd,
      onboardingCompleted: onboardingCompleted ?? _prefs.onboardingCompleted,
    );
    return _prefs;
  }
}

class _EmptyDeadlineRepository implements DeadlineRepository {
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
  }) async =>
      throw UnimplementedError();

  @override
  Future<void> delete(String id) async {}

  @override
  Future<DeadlineModel> getById(String id) async => throw UnimplementedError();

  @override
  Future<ParsedDeadlinePreview> parse({
    required String text,
    String? timezone,
  }) async =>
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
  }) async =>
      throw UnimplementedError();
}

class _UiFakeTokenStorage implements TokenStorage {
  _UiFakeTokenStorage({this.token, this.onboarding = false});

  String? token;
  bool onboarding;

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

class _UiFakeAuthRepository implements AuthRepository {
  ApiException? loginError;
  ApiException? signupError;
  Completer<AuthSessionResult>? loginCompleter;
  bool logoutCalled = false;

  final _user = UserModel(
    id: 'u-ui-1',
    email: 'student@college.edu',
    displayName: 'Kaustav Ghosh',
    timezone: 'Asia/Kolkata',
    createdAt: DateTime.utc(2026, 12, 9),
  );

  @override
  Future<UserModel> getMe({bool skipUnauthorizedHandler = false}) async => _user;

  @override
  Future<AuthSessionResult> login({
    required String email,
    required String password,
  }) async {
    if (loginCompleter != null) return loginCompleter!.future;
    if (loginError != null) throw loginError!;
    return AuthSessionResult(
      user: UserModel(
        id: 'u-ui-1',
        email: email,
        timezone: 'Asia/Kolkata',
        createdAt: DateTime.utc(2026, 12, 9),
      ),
      sessionToken: 'ui_login_token',
      expiresAt: DateTime.utc(2026, 12, 16),
    );
  }

  @override
  Future<AuthSessionResult> signup({
    required String email,
    required String password,
    String? displayName,
    String? timezone,
  }) async {
    if (signupError != null) throw signupError!;
    return AuthSessionResult(
      user: UserModel(
        id: 'u-ui-2',
        email: email,
        displayName: displayName,
        timezone: timezone ?? 'Asia/Kolkata',
        createdAt: DateTime.utc(2026, 12, 9),
      ),
      sessionToken: 'ui_signup_token',
      expiresAt: DateTime.utc(2026, 12, 16),
    );
  }

  @override
  Future<void> logout() async {
    logoutCalled = true;
  }
}

void _setViewport(WidgetTester tester, Size size, {double keyboardInset = 0}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  tester.view.viewInsets = FakeViewPadding(bottom: keyboardInset);
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    tester.view.resetViewInsets();
  });
}

void main() {
  group('M1 Stage 4: Auth & Home Shell UI Screens', () {
    testWidgets('SplashScreen fills full viewport width and centers brand content', (tester) async {
      _setViewport(tester, const Size(393, 852));

      await tester.pumpWidget(
        const ProviderScope(
          child: KheyalApp(useGoogleFonts: false, autoBootstrap: false),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      final titleCenter = tester.getCenter(find.text('Kheyal'));
      expect((titleCenter.dx - 393 / 2).abs(), lessThan(2.0));
      final bgSize = tester.getSize(find.byType(Stack).first);
      expect(bgSize.width, 393.0);
      expect(bgSize.height, 852.0);
    });

    testWidgets('Onboarding navigates to Sign Up on Get Started and persists flag', (tester) async {
      _setViewport(tester, const Size(393, 852));
      final storage = _UiFakeTokenStorage(onboarding: false);
      final repo = _UiFakeAuthRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            splashMinDurationProvider.overrideWithValue(Duration.zero),
            tokenStorageProvider.overrideWithValue(storage),
            authRepositoryProvider.overrideWithValue(repo),
          ],
          child: const KheyalApp(useGoogleFonts: false),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(OnboardingScreen), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.text('Continue'));
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(storage.onboarding, isTrue);
      expect(find.byType(SignupScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('LoginScreen validates inputs, shows loading & 401/429 error banners, and Google placeholder', (tester) async {
      _setViewport(tester, const Size(393, 852));
      final storage = _UiFakeTokenStorage(onboarding: true);
      final repo = _UiFakeAuthRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            splashMinDurationProvider.overrideWithValue(Duration.zero),
            tokenStorageProvider.overrideWithValue(storage),
            authRepositoryProvider.overrideWithValue(repo),
          ],
          child: const KheyalApp(useGoogleFonts: false),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);

      // 1. Client validation on empty form.
      await tester.tap(find.text('Log in'));
      await tester.pump();
      expect(find.text('Email is required.'), findsOneWidget);
      expect(find.text('Password is required.'), findsOneWidget);

      // 2. Google placeholder CTA shows coming-soon SnackBar.
      await tester.ensureVisible(find.text('Continue with Google'));
      await tester.tap(find.text('Continue with Google'));
      await tester.pump();
      expect(find.textContaining('Google Sign-In is coming soon'), findsOneWidget);

      // 3. Loading state (03b) while login request is in flight.
      final completer = Completer<AuthSessionResult>();
      repo.loginCompleter = completer;

      await tester.enterText(
        find.byType(TextFormField).at(0),
        'student@college.edu',
      );
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'Password123!',
      );
      await tester.tap(find.text('Log in'));
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      // 4. Reject with 401 -> shows inline error banner (03b).
      completer.completeError(
        const ApiException(
          message: 'Invalid email or password.',
          statusCode: 401,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Invalid email or password.'), findsOneWidget);

      // 5. Reject with 429 rate-limit error -> shows rate-limit banner.
      repo.loginCompleter = null;
      repo.loginError = const ApiException(
        message: 'Too many login attempts. Please try again later.',
        statusCode: 429,
      );
      await tester.tap(find.text('Log in'));
      await tester.pumpAndSettle();
      expect(
        find.text('Too many login attempts. Please try again later.'),
        findsOneWidget,
      );
    });

    testWidgets('SignupScreen enforces Email+Password only, validates password rules, and navigates to Home', (tester) async {
      _setViewport(tester, const Size(393, 852));
      final storage = _UiFakeTokenStorage(onboarding: true);
      final repo = _UiFakeAuthRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            splashMinDurationProvider.overrideWithValue(Duration.zero),
            tokenStorageProvider.overrideWithValue(storage),
            authRepositoryProvider.overrideWithValue(repo),
            deadlineRepositoryProvider.overrideWithValue(_EmptyDeadlineRepository()),
            preferencesRepositoryProvider
                .overrideWithValue(_FakeSettingsPreferencesRepository()),
          ],
          child: const KheyalApp(useGoogleFonts: false),
        ),
      );
      await tester.pumpAndSettle();

      // Navigate from Login -> Sign Up.
      await tester.ensureVisible(find.text('Create an account.'));
      await tester.tap(find.text('Create an account.'));
      await tester.pumpAndSettle();
      expect(find.byType(SignupScreen), findsOneWidget);

      // Verify Full name + Email + Password + Confirm Password order (Stitch 04).
      expect(find.byType(TextFormField), findsNWidgets(4));
      expect(find.text('Full name'), findsOneWidget);

      // Mismatched / short password & missing full name validation (04b).
      await tester.enterText(find.byType(TextFormField).at(1), 'new@college.edu');
      await tester.enterText(find.byType(TextFormField).at(2), 'short');
      await tester.enterText(find.byType(TextFormField).at(3), 'mismatch');
      await tester.ensureVisible(find.text('Create account'));
      await tester.tap(find.text('Create account'));
      await tester.pump();

      expect(find.text('Full name is required.'), findsOneWidget);
      expect(find.text('Password must be at least 8 characters.'), findsOneWidget);
      expect(find.text('Passwords do not match.'), findsOneWidget);

      // Valid signup with two-part Full name -> Home shows first name only, no email!
      await tester.enterText(find.byType(TextFormField).at(0), 'Kaustav Ghosh');
      await tester.enterText(find.byType(TextFormField).at(2), 'StrongPass123!');
      await tester.enterText(find.byType(TextFormField).at(3), 'StrongPass123!');
      await tester.ensureVisible(find.text('Create account'));
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();

      expect(find.byType(HomeShellScreen), findsOneWidget);
      expect(find.textContaining('Kaustav.'), findsOneWidget);
      expect(find.textContaining('new@college.edu'), findsNothing);
    });

    testWidgets('HomeShellScreen marks Planner (M2) and Settings (M3) as upcoming and logs out cleanly', (tester) async {
      _setViewport(tester, const Size(393, 852));
      final storage = _UiFakeTokenStorage(token: 'valid_token', onboarding: true);
      final repo = _UiFakeAuthRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            splashMinDurationProvider.overrideWithValue(Duration.zero),
            tokenStorageProvider.overrideWithValue(storage),
            authRepositoryProvider.overrideWithValue(repo),
            deadlineRepositoryProvider.overrideWithValue(_EmptyDeadlineRepository()),
            preferencesRepositoryProvider
                .overrideWithValue(_FakeSettingsPreferencesRepository()),
          ],
          child: const KheyalApp(useGoogleFonts: false),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(HomeShellScreen), findsOneWidget);
      expect(find.textContaining('Kaustav.'), findsOneWidget);
      expect(find.text('Ready to make today count?'), findsOneWidget);
      expect(find.textContaining('student@college.edu'), findsNothing);

      // Switch to Planner tab -> renders live M2.4 Study Planner.
      await tester.tap(find.text('Planner'));
      await tester.pumpAndSettle();
      expect(find.text('Study Planner'), findsOneWidget);
      expect(find.text('Upcoming'), findsOneWidget);
      expect(find.text('Overdue'), findsOneWidget);
      expect(find.text('Completed'), findsOneWidget);

      // Switch to Settings tab -> renders live M3.2 Profile & Settings.
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Profile & Settings'), findsOneWidget);
      expect(find.text('PLANNING PREFERENCES'), findsOneWidget);
      expect(find.text('Not configured'), findsOneWidget);

      // Tap Log Out -> revokes session and returns to LoginScreen.
      final logoutButton = find.byKey(const ValueKey('settings_logout_button'));
      await tester.scrollUntilVisible(
        logoutButton,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(logoutButton);
      await tester.pumpAndSettle();

      expect(repo.logoutCalled, isTrue);
      expect(storage.token, isNull);
      expect(find.byType(LoginScreen), findsOneWidget);
    });

    testWidgets('LoginScreen and SignupScreen render without overflow at 320x568 with keyboard open', (tester) async {
      _setViewport(tester, const Size(320, 568), keyboardInset: 260);
      final storage = _UiFakeTokenStorage(onboarding: true);
      final repo = _UiFakeAuthRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            splashMinDurationProvider.overrideWithValue(Duration.zero),
            tokenStorageProvider.overrideWithValue(storage),
            authRepositoryProvider.overrideWithValue(repo),
          ],
          child: const KheyalApp(useGoogleFonts: false),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.text('Create an account.'));
      await tester.tap(find.text('Create an account.'));
      await tester.pumpAndSettle();

      expect(find.byType(SignupScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('OnboardingScreen and HomeShellScreen render without overflow at 320x568', (tester) async {
      _setViewport(tester, const Size(320, 568));
      final storage = _UiFakeTokenStorage(onboarding: false);
      final repo = _UiFakeAuthRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            splashMinDurationProvider.overrideWithValue(Duration.zero),
            tokenStorageProvider.overrideWithValue(storage),
            authRepositoryProvider.overrideWithValue(repo),
          ],
          child: const KheyalApp(useGoogleFonts: false),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(OnboardingScreen), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Authenticated HomeShell at 320x568.
      final authedStorage =
          _UiFakeTokenStorage(token: 'valid_token', onboarding: true);
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            splashMinDurationProvider.overrideWithValue(Duration.zero),
            tokenStorageProvider.overrideWithValue(authedStorage),
            authRepositoryProvider.overrideWithValue(repo),
            deadlineRepositoryProvider.overrideWithValue(_EmptyDeadlineRepository()),
          ],
          child: const KheyalApp(useGoogleFonts: false),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(HomeShellScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
