import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kheyal_mobile/app.dart';
import 'package:kheyal_mobile/core/network/api_exception.dart';
import 'package:kheyal_mobile/core/router/app_router.dart';
import 'package:kheyal_mobile/core/router/route_paths.dart';
import 'package:kheyal_mobile/core/storage/secure_token_storage.dart';
import 'package:kheyal_mobile/features/auth/data/auth_repository.dart';
import 'package:kheyal_mobile/features/auth/data/user_model.dart';
import 'package:kheyal_mobile/features/auth/presentation/login_screen.dart';
import 'package:kheyal_mobile/features/auth/presentation/onboarding_screen.dart';
import 'package:kheyal_mobile/features/auth/presentation/splash_screen.dart';
import 'package:kheyal_mobile/features/auth/providers/auth_controller.dart';
import 'package:kheyal_mobile/features/dashboard/presentation/home_shell_screen.dart';
import 'package:kheyal_mobile/features/deadlines/data/deadline_model.dart';
import 'package:kheyal_mobile/features/deadlines/data/deadline_repository.dart';
import 'package:kheyal_mobile/features/deadlines/providers/deadlines_providers.dart';
import 'package:kheyal_mobile/features/notifications/data/reminder_feed_model.dart';
import 'package:kheyal_mobile/features/notifications/data/reminders_repository.dart';
import 'package:kheyal_mobile/features/notifications/presentation/notification_centre_screen.dart';
import 'package:kheyal_mobile/features/notifications/providers/push_providers.dart';
import 'package:kheyal_mobile/features/notifications/providers/reminders_providers.dart';

class _RouterEmptyRemindersRepository implements RemindersRepository {
  @override
  Future<RemindersFeedResponse> getFeed({
    int limit = 50,
    bool unreadOnly = false,
  }) async =>
      const RemindersFeedResponse(reminders: [], unreadCount: 0);

  @override
  Future<DateTime> markOpened(String reminderId) async =>
      DateTime.utc(2026, 12, 12);
}

class _RouterEmptyDeadlineRepository implements DeadlineRepository {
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

class _RouterFakeTokenStorage implements TokenStorage {
  _RouterFakeTokenStorage({this.token, this.onboarding = false});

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

class _RouterFakeAuthRepository implements AuthRepository {
  _RouterFakeAuthRepository({this.meError, this.meCompleter});

  ApiException? meError;
  Completer<UserModel>? meCompleter;
  int getMeCalls = 0;

  final _user = UserModel(
    id: 'u-router-1',
    email: 'student@college.edu',
    timezone: 'Asia/Kolkata',
    createdAt: DateTime.utc(2026, 12, 9),
  );

  @override
  Future<UserModel> getMe({bool skipUnauthorizedHandler = false}) async {
    getMeCalls++;
    if (meCompleter != null) return meCompleter!.future;
    if (meError != null) throw meError!;
    return _user;
  }

  @override
  Future<AuthSessionResult> login({
    required String email,
    required String password,
  }) async {
    return AuthSessionResult(
      user: _user,
      sessionToken: 'router_token',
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
    return AuthSessionResult(
      user: _user,
      sessionToken: 'router_signup_token',
      expiresAt: DateTime.utc(2026, 12, 16),
    );
  }

  @override
  Future<void> logout() async {}
}

void main() {
  group('GoRouter Auth Redirect Guard (pure function)', () {
    final user = UserModel(
      id: 'u-1',
      email: 'student@college.edu',
      timezone: 'Asia/Kolkata',
      createdAt: DateTime.utc(2026, 12, 9),
    );

    test('holds on /splash while AuthStatus.initial or AuthStatus.bootstrapError', () {
      for (final status in [AuthStatus.initial, AuthStatus.bootstrapError]) {
        final state = AuthState(status: status);
        expect(
          resolveAuthRedirect(authState: state, currentLocation: RoutePaths.splash),
          isNull,
        );
        expect(
          resolveAuthRedirect(authState: state, currentLocation: RoutePaths.home),
          RoutePaths.splash,
        );
      }
    });

    test('redirects unauthenticated new user from /home to /onboarding', () {
      const unauthNew = AuthState(
        status: AuthStatus.unauthenticated,
        onboardingCompleted: false,
      );

      expect(
        resolveAuthRedirect(authState: unauthNew, currentLocation: RoutePaths.home),
        RoutePaths.onboarding,
      );
      expect(
        resolveAuthRedirect(authState: unauthNew, currentLocation: RoutePaths.login),
        isNull,
      );
    });

    test('redirects unauthenticated returning user from /home to /login', () {
      const unauthReturning = AuthState(
        status: AuthStatus.unauthenticated,
        onboardingCompleted: true,
      );

      expect(
        resolveAuthRedirect(authState: unauthReturning, currentLocation: RoutePaths.home),
        RoutePaths.login,
      );
      expect(
        resolveAuthRedirect(authState: unauthReturning, currentLocation: RoutePaths.signup),
        isNull,
      );
    });

    test('redirects authenticated user away from /splash, /onboarding, /login, /signup to /home', () {
      final authed = AuthState(
        status: AuthStatus.authenticated,
        user: user,
        onboardingCompleted: true,
      );

      expect(
        resolveAuthRedirect(authState: authed, currentLocation: RoutePaths.splash),
        RoutePaths.home,
      );
      expect(
        resolveAuthRedirect(authState: authed, currentLocation: RoutePaths.onboarding),
        RoutePaths.home,
      );
      expect(
        resolveAuthRedirect(authState: authed, currentLocation: RoutePaths.login),
        RoutePaths.home,
      );
      expect(
        resolveAuthRedirect(authState: authed, currentLocation: RoutePaths.signup),
        RoutePaths.home,
      );
      expect(
        resolveAuthRedirect(authState: authed, currentLocation: RoutePaths.home),
        isNull,
      );
    });
  });

  group('Real GoRouter + KheyalApp Startup & Navigation (H-01 & L-03)', () {
    testWidgets('invokes bootstrap once on startup, holds splash until complete, and redirects to /home', (tester) async {
      final meCompleter = Completer<UserModel>();
      final storage = _RouterFakeTokenStorage(token: 'valid_token', onboarding: true);
      final repo = _RouterFakeAuthRepository(meCompleter: meCompleter);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            splashMinDurationProvider.overrideWithValue(Duration.zero),
            tokenStorageProvider.overrideWithValue(storage),
            authRepositoryProvider.overrideWithValue(repo),
            deadlineRepositoryProvider
                .overrideWithValue(_RouterEmptyDeadlineRepository()),
          ],
          child: const KheyalApp(useGoogleFonts: false),
        ),
      );

      // Flush microtask to start bootstrap while getMe() is still pending.
      await tester.pump();
      expect(find.byType(SplashScreen), findsOneWidget);
      expect(find.byType(HomeShellScreen), findsNothing);
      expect(repo.getMeCalls, 1);

      // Rebuild widget tree — bootstrap must NOT be called again.
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            splashMinDurationProvider.overrideWithValue(Duration.zero),
            tokenStorageProvider.overrideWithValue(storage),
            authRepositoryProvider.overrideWithValue(repo),
            deadlineRepositoryProvider
                .overrideWithValue(_RouterEmptyDeadlineRepository()),
          ],
          child: const KheyalApp(useGoogleFonts: false),
        ),
      );
      await tester.pump();
      expect(repo.getMeCalls, 1);

      // Complete bootstrap -> transitions to /home.
      meCompleter.complete(
        UserModel(
          id: 'u-1',
          email: 'student@college.edu',
          timezone: 'Asia/Kolkata',
          createdAt: DateTime.utc(2026, 12, 9),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(HomeShellScreen), findsOneWidget);
    });

    testWidgets('redirects first-time user from splash -> onboarding -> login -> home -> logout -> login', (tester) async {
      final storage = _RouterFakeTokenStorage(onboarding: false);
      final repo = _RouterFakeAuthRepository();
      final container = ProviderContainer(
        overrides: [
          splashMinDurationProvider.overrideWithValue(Duration.zero),
          tokenStorageProvider.overrideWithValue(storage),
          authRepositoryProvider.overrideWithValue(repo),
          deadlineRepositoryProvider
              .overrideWithValue(_RouterEmptyDeadlineRepository()),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const KheyalApp(useGoogleFonts: false),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Splash -> Onboarding
      expect(find.byType(OnboardingScreen), findsOneWidget);

      // 2. Onboarding completion -> Login
      await container.read(authControllerProvider.notifier).completeOnboarding();
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);

      // 3. Login -> Home
      final loggedIn = await container.read(authControllerProvider.notifier).login(
            email: 'student@college.edu',
            password: 'Password123!',
          );
      expect(loggedIn, isTrue);
      await tester.pumpAndSettle();
      expect(find.byType(HomeShellScreen), findsOneWidget);

      // 4. Logout from Home -> Login
      await container.read(authControllerProvider.notifier).logout();
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
    });

    testWidgets('redirects active Home user to Login on handleUnauthorized without redirect loops', (tester) async {
      final storage = _RouterFakeTokenStorage(token: 'active_token', onboarding: true);
      final repo = _RouterFakeAuthRepository();
      final container = ProviderContainer(
        overrides: [
          splashMinDurationProvider.overrideWithValue(Duration.zero),
          tokenStorageProvider.overrideWithValue(storage),
          authRepositoryProvider.overrideWithValue(repo),
          deadlineRepositoryProvider
              .overrideWithValue(_RouterEmptyDeadlineRepository()),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const KheyalApp(useGoogleFonts: false),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(HomeShellScreen), findsOneWidget);

      // Simulate mid-session token expiration.
      container.read(authControllerProvider.notifier).handleUnauthorized();
      await tester.pumpAndSettle();

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(
        container.read(authControllerProvider).errorMessage,
        contains('session has expired'),
      );

      // Attempting to navigate back to /home redirects cleanly to /login.
      container.read(appRouterProvider).go(RoutePaths.home);
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
    });

    testWidgets('shows retryable splash error on transient bootstrap failure and recovers on Retry tap', (tester) async {
      final storage = _RouterFakeTokenStorage(token: 'valid_token', onboarding: true);
      final repo = _RouterFakeAuthRepository(
        meError: const ApiException(
          message: 'No internet connection.',
          isNetworkError: true,
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            splashMinDurationProvider.overrideWithValue(Duration.zero),
            tokenStorageProvider.overrideWithValue(storage),
            authRepositoryProvider.overrideWithValue(repo),
            deadlineRepositoryProvider
                .overrideWithValue(_RouterEmptyDeadlineRepository()),
          ],
          child: const KheyalApp(useGoogleFonts: false),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(SplashScreen), findsOneWidget);
      expect(find.text('No internet connection.'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(storage.token, 'valid_token');

      // Recover connectivity and tap Retry.
      repo.meError = null;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.byType(HomeShellScreen), findsOneWidget);
    });

    test('resolveAuthRedirect protects /capture for unauthenticated users and permits authenticated users', () {
      expect(
        resolveAuthRedirect(
          authState: const AuthState(
            status: AuthStatus.unauthenticated,
            onboardingCompleted: true,
          ),
          currentLocation: RoutePaths.capture,
        ),
        RoutePaths.login,
      );

      expect(
        resolveAuthRedirect(
          authState: const AuthState(
            status: AuthStatus.unauthenticated,
            onboardingCompleted: false,
          ),
          currentLocation: RoutePaths.capture,
        ),
        RoutePaths.onboarding,
      );

      expect(
        resolveAuthRedirect(
          authState: AuthState(
            status: AuthStatus.authenticated,
            onboardingCompleted: true,
            user: UserModel(
              id: 'u-cap',
              email: 'student@college.edu',
              timezone: 'Asia/Kolkata',
              createdAt: DateTime.utc(2026, 12, 9),
            ),
          ),
          currentLocation: RoutePaths.capture,
        ),
        isNull,
      );
    });
  });

  group('Minimum 3-Second Animated Splash Gate', () {
    test('resolveAuthRedirect holds on /splash until splashMinDurationElapsed is true', () {
      final authed = AuthState(
        status: AuthStatus.authenticated,
        onboardingCompleted: true,
        user: UserModel(
          id: 'u-splash',
          email: 'student@college.edu',
          timezone: 'Asia/Kolkata',
          createdAt: DateTime.utc(2026, 12, 9),
        ),
      );
      const unauthReturning = AuthState(
        status: AuthStatus.unauthenticated,
        onboardingCompleted: true,
      );

      expect(
        resolveAuthRedirect(
          authState: authed,
          currentLocation: RoutePaths.splash,
          splashMinDurationElapsed: false,
        ),
        isNull,
      );
      expect(
        resolveAuthRedirect(
          authState: unauthReturning,
          currentLocation: RoutePaths.splash,
          splashMinDurationElapsed: false,
        ),
        isNull,
      );
      expect(
        resolveAuthRedirect(
          authState: authed,
          currentLocation: RoutePaths.splash,
          splashMinDurationElapsed: true,
        ),
        RoutePaths.home,
      );
      expect(
        resolveAuthRedirect(
          authState: unauthReturning,
          currentLocation: RoutePaths.splash,
          splashMinDurationElapsed: true,
        ),
        RoutePaths.login,
      );
    });

    testWidgets('holds animated splash for 3 seconds when authenticated, keeps orbit animating, and transitions to Home once', (tester) async {
      final storage = _RouterFakeTokenStorage(token: 'valid_token', onboarding: true);
      final repo = _RouterFakeAuthRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tokenStorageProvider.overrideWithValue(storage),
            authRepositoryProvider.overrideWithValue(repo),
            deadlineRepositoryProvider
                .overrideWithValue(_RouterEmptyDeadlineRepository()),
          ],
          child: const KheyalApp(useGoogleFonts: false),
        ),
      );

      // First frame mounts SplashScreen and starts the 3,000 ms timer.
      await tester.pump();
      expect(find.byType(SplashScreen), findsOneWidget);
      expect(repo.getMeCalls, 1);

      // Advance 500 ms: bootstrap has already finished, but splash must remain
      // visible and orbital pills must be actively animating.
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(SplashScreen), findsOneWidget);
      expect(find.byType(HomeShellScreen), findsNothing);
      final academyPosAt500ms = tester.getCenter(find.text('Academy'));

      // Advance another 2,400 ms (total 2,900 ms < 3,000 ms): still on Splash
      // and the orbiting pill moved without resetting.
      await tester.pump(const Duration(milliseconds: 2400));
      expect(find.byType(SplashScreen), findsOneWidget);
      expect(find.byType(HomeShellScreen), findsNothing);
      final academyPosAt2900ms = tester.getCenter(find.text('Academy'));
      expect(
        (academyPosAt2900ms - academyPosAt500ms).distance,
        greaterThan(1.0),
      );

      // Cross 3,000 ms boundary -> immediate transition to HomeShellScreen.
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();

      expect(find.byType(HomeShellScreen), findsOneWidget);
      expect(find.byType(SplashScreen), findsNothing);
      expect(repo.getMeCalls, 1);
    });

    testWidgets('holds animated splash for 3 seconds when unauthenticated and transitions to Login', (tester) async {
      final storage = _RouterFakeTokenStorage(token: null, onboarding: true);
      final repo = _RouterFakeAuthRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tokenStorageProvider.overrideWithValue(storage),
            authRepositoryProvider.overrideWithValue(repo),
            deadlineRepositoryProvider
                .overrideWithValue(_RouterEmptyDeadlineRepository()),
          ],
          child: const KheyalApp(useGoogleFonts: false),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 2900));
      expect(find.byType(SplashScreen), findsOneWidget);
      expect(find.byType(LoginScreen), findsNothing);

      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(SplashScreen), findsNothing);
    });

    testWidgets('remains on animated splash beyond 3 seconds when bootstrap is still pending, then transitions immediately upon completion', (tester) async {
      final meCompleter = Completer<UserModel>();
      final storage = _RouterFakeTokenStorage(token: 'valid_token', onboarding: true);
      final repo = _RouterFakeAuthRepository(meCompleter: meCompleter);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tokenStorageProvider.overrideWithValue(storage),
            authRepositoryProvider.overrideWithValue(repo),
            deadlineRepositoryProvider
                .overrideWithValue(_RouterEmptyDeadlineRepository()),
          ],
          child: const KheyalApp(useGoogleFonts: false),
        ),
      );

      await tester.pump();
      // Advance 3,500 ms (> 3s) while getMe() is still pending.
      await tester.pump(const Duration(milliseconds: 3500));
      expect(find.byType(SplashScreen), findsOneWidget);
      expect(find.byType(HomeShellScreen), findsNothing);

      // Complete bootstrap after 3s -> transitions immediately without extra wait.
      meCompleter.complete(
        UserModel(
          id: 'u-slow',
          email: 'student@college.edu',
          timezone: 'Asia/Kolkata',
          createdAt: DateTime.utc(2026, 12, 9),
        ),
      );
      await tester.pump();
      await tester.pumpAndSettle();

      expect(find.byType(HomeShellScreen), findsOneWidget);
      expect(repo.getMeCalls, 1);
    });

    testWidgets('M34C-H-02: waits for 3-second splash completion before consuming cold-start notification route exactly once', (tester) async {
      final storage = _RouterFakeTokenStorage(token: 'valid_token', onboarding: true);
      final repo = _RouterFakeAuthRepository();
      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          authRepositoryProvider.overrideWithValue(repo),
          deadlineRepositoryProvider
              .overrideWithValue(_RouterEmptyDeadlineRepository()),
          remindersRepositoryProvider
              .overrideWithValue(_RouterEmptyRemindersRepository()),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const KheyalApp(useGoogleFonts: false),
        ),
      );

      await tester.pump();
      // Simulate cold-start initial notification route arriving while splash is still active (< 3s).
      await tester.pump(const Duration(milliseconds: 500));
      container
          .read(pendingNotificationRouteProvider.notifier)
          .setRoute(RoutePaths.notifications);
      await tester.pump(const Duration(milliseconds: 500));

      // Still on SplashScreen; route MUST NOT be consumed or dropped yet.
      expect(find.byType(SplashScreen), findsOneWidget);
      expect(find.byType(NotificationCentreScreen), findsNothing);
      expect(
        container.read(pendingNotificationRouteProvider),
        RoutePaths.notifications,
      );

      // Complete the remaining 2s of the 3-second splash gate.
      await tester.pump(const Duration(milliseconds: 2100));
      await tester.pumpAndSettle();

      // Now navigated to NotificationCentreScreen exactly once and pending route cleared.
      expect(find.byType(NotificationCentreScreen), findsOneWidget);
      expect(container.read(pendingNotificationRouteProvider), isNull);

      // Navigating back returns to HomeShellScreen (not a duplicate NotificationCentreScreen).
      container.read(appRouterProvider).pop();
      await tester.pumpAndSettle();
      expect(find.byType(HomeShellScreen), findsOneWidget);
      expect(find.byType(NotificationCentreScreen), findsNothing);
    });
  });

  group('M3.5.4 password recovery route redirects', () {
    const unauthDone = AuthState(
      status: AuthStatus.unauthenticated,
      onboardingCompleted: true,
    );
    const unauthBeforeOnboarding = AuthState(
      status: AuthStatus.unauthenticated,
      onboardingCompleted: false,
    );
    final authState = AuthState(
      status: AuthStatus.authenticated,
      onboardingCompleted: true,
      user: UserModel(
        id: 'u-recovery',
        email: 'student@college.edu',
        timezone: 'Asia/Kolkata',
        createdAt: DateTime.utc(2026, 12, 17),
      ),
    );

    test('allows /forgot-password when unauthenticated and redirects to /home when authenticated', () {
      expect(
        resolveAuthRedirect(
          authState: unauthDone,
          currentLocation: RoutePaths.forgotPassword,
        ),
        isNull,
      );
      expect(
        resolveAuthRedirect(
          authState: unauthBeforeOnboarding,
          currentLocation: RoutePaths.forgotPassword,
        ),
        isNull,
      );
      expect(
        resolveAuthRedirect(
          authState: authState,
          currentLocation: RoutePaths.forgotPassword,
        ),
        RoutePaths.home,
      );
    });

    test('guards /verify-reset-otp and /reset-password behind prerequisite recovery state', () {
      // Missing prerequisite state -> safe redirect to /forgot-password
      expect(
        resolveAuthRedirect(
          authState: unauthDone,
          currentLocation: RoutePaths.verifyResetOtp,
          hasRecoveryEmail: false,
        ),
        RoutePaths.forgotPassword,
      );
      expect(
        resolveAuthRedirect(
          authState: unauthDone,
          currentLocation: RoutePaths.resetPassword,
          hasResetToken: false,
        ),
        RoutePaths.forgotPassword,
      );

      // Prerequisite state present -> allowed while unauthenticated
      expect(
        resolveAuthRedirect(
          authState: unauthDone,
          currentLocation: RoutePaths.verifyResetOtp,
          hasRecoveryEmail: true,
        ),
        isNull,
      );
      expect(
        resolveAuthRedirect(
          authState: unauthDone,
          currentLocation: RoutePaths.resetPassword,
          hasRecoveryEmail: true,
          hasResetToken: true,
        ),
        isNull,
      );

      // Authenticated user always redirected to /home
      expect(
        resolveAuthRedirect(
          authState: authState,
          currentLocation: RoutePaths.verifyResetOtp,
          hasRecoveryEmail: true,
        ),
        RoutePaths.home,
      );
      expect(
        resolveAuthRedirect(
          authState: authState,
          currentLocation: RoutePaths.resetPassword,
          hasRecoveryEmail: true,
          hasResetToken: true,
        ),
        RoutePaths.home,
      );
    });
  });
}
