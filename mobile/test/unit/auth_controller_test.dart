import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kheyal_mobile/core/network/api_exception.dart';
import 'package:kheyal_mobile/core/storage/secure_token_storage.dart';
import 'package:kheyal_mobile/features/auth/data/auth_repository.dart';
import 'package:kheyal_mobile/features/auth/data/user_model.dart';
import 'package:kheyal_mobile/features/auth/providers/auth_controller.dart';

class _FakeTokenStorage implements TokenStorage {
  String? token;
  bool onboarding = false;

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

class _FakeAuthRepository implements AuthRepository {
  UserModel? meUser;
  Object? meError;
  Object? loginError;
  Object? signupError;
  Object? logoutError;
  Completer<UserModel>? meCompleter;
  Completer<AuthSessionResult>? loginCompleter;
  Completer<AuthSessionResult>? signupCompleter;
  bool logoutCalled = false;
  bool? lastGetMeSkipUnauthorized;
  int getMeCalls = 0;
  int loginCalls = 0;
  int signupCalls = 0;
  String? lastSignupTimezone;

  final _defaultUser = UserModel(
    id: 'user-1',
    email: 'student@college.edu',
    timezone: 'Asia/Kolkata',
    createdAt: DateTime.utc(2026, 12, 9),
  );

  @override
  Future<UserModel> getMe({bool skipUnauthorizedHandler = false}) async {
    getMeCalls++;
    lastGetMeSkipUnauthorized = skipUnauthorizedHandler;
    if (meCompleter != null) return meCompleter!.future;
    if (meError != null) throw meError!;
    return meUser ?? _defaultUser;
  }

  @override
  Future<AuthSessionResult> login({
    required String email,
    required String password,
  }) async {
    loginCalls++;
    if (loginCompleter != null) return loginCompleter!.future;
    if (loginError != null) throw loginError!;
    return AuthSessionResult(
      user: UserModel(
        id: 'user-login',
        email: email,
        timezone: 'Asia/Kolkata',
        createdAt: DateTime.utc(2026, 12, 9),
      ),
      sessionToken: 'fresh_login_token',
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
    signupCalls++;
    lastSignupTimezone = timezone;
    if (signupCompleter != null) return signupCompleter!.future;
    if (signupError != null) throw signupError!;
    return AuthSessionResult(
      user: UserModel(
        id: 'user-2',
        email: email,
        timezone: timezone ?? 'Asia/Kolkata',
        createdAt: DateTime.utc(2026, 12, 9),
      ),
      sessionToken: 'fresh_signup_token',
      expiresAt: DateTime.utc(2026, 12, 16),
    );
  }

  @override
  Future<void> logout() async {
    logoutCalled = true;
    if (logoutError != null) throw logoutError!;
  }
}

void main() {
  group('AuthController (Riverpod)', () {
    late _FakeTokenStorage storage;
    late _FakeAuthRepository repository;
    late ProviderContainer container;

    setUp(() {
      storage = _FakeTokenStorage();
      repository = _FakeAuthRepository();
      container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          authRepositoryProvider.overrideWithValue(repository),
        ],
      );
    });

    tearDown(() => container.dispose());

    test('bootstrap transitions to unauthenticated when no token is stored', () async {
      await container.read(authControllerProvider.notifier).bootstrap();

      final state = container.read(authControllerProvider);
      expect(state.status, AuthStatus.unauthenticated);
      expect(state.user, isNull);
    });

    test('bootstrap restores authenticated session when stored token is valid', () async {
      storage.token = 'valid_stored_token';

      await container.read(authControllerProvider.notifier).bootstrap();

      final state = container.read(authControllerProvider);
      expect(state.status, AuthStatus.authenticated);
      expect(state.user?.email, 'student@college.edu');
      expect(state.onboardingCompleted, isTrue);
      expect(repository.lastGetMeSkipUnauthorized, isTrue);
    });

    test('H-02: bootstrap deletes token ONLY on HTTP 401', () async {
      storage.token = 'revoked_token';
      repository.meError = const ApiException(message: 'Session expired', statusCode: 401);

      await container.read(authControllerProvider.notifier).bootstrap();

      final state = container.read(authControllerProvider);
      expect(state.status, AuthStatus.unauthenticated);
      expect(storage.token, isNull);
    });

    test('H-02: bootstrap preserves token on offline error and allows retry recovery', () async {
      storage.token = 'valid_offline_token';
      repository.meError = const ApiException(
        message: 'No internet connection.',
        isNetworkError: true,
      );

      await container.read(authControllerProvider.notifier).bootstrap();

      var state = container.read(authControllerProvider);
      expect(state.status, AuthStatus.bootstrapError);
      expect(state.errorMessage, 'No internet connection.');
      expect(storage.token, 'valid_offline_token');

      // Now network recovers; retry succeeds without re-login.
      repository.meError = null;
      await container.read(authControllerProvider.notifier).bootstrap(forceRetry: true);

      state = container.read(authControllerProvider);
      expect(state.status, AuthStatus.authenticated);
      expect(state.user?.email, 'student@college.edu');
      expect(storage.token, 'valid_offline_token');
    });

    test('H-02: bootstrap preserves token on timeout and HTTP 500/503', () async {
      storage.token = 'valid_token';
      repository.meError = const ApiException(
        message: 'Request timed out. Check your internet connection and try again.',
        isNetworkError: true,
      );

      await container.read(authControllerProvider.notifier).bootstrap();
      expect(container.read(authControllerProvider).status, AuthStatus.bootstrapError);
      expect(storage.token, 'valid_token');

      repository.meError = const ApiException(
        message: 'Internal server error',
        statusCode: 500,
      );
      await container.read(authControllerProvider.notifier).bootstrap(forceRetry: true);
      expect(container.read(authControllerProvider).status, AuthStatus.bootstrapError);
      expect(storage.token, 'valid_token');

      repository.meError = const ApiException(
        message: 'Service unavailable',
        statusCode: 503,
      );
      await container.read(authControllerProvider.notifier).bootstrap(forceRetry: true);
      expect(container.read(authControllerProvider).status, AuthStatus.bootstrapError);
      expect(storage.token, 'valid_token');
    });

    test('login persists token and authenticates user', () async {
      final ok = await container.read(authControllerProvider.notifier).login(
            email: 'student@college.edu',
            password: 'Password123!',
          );

      final state = container.read(authControllerProvider);
      expect(ok, isTrue);
      expect(state.status, AuthStatus.authenticated);
      expect(storage.token, 'fresh_login_token');
      expect(storage.onboarding, isTrue);
    });

    test('login failure captures errorMessage and stays unauthenticated', () async {
      repository.loginError = const ApiException(
        message: 'Invalid email or password.',
        statusCode: 401,
      );

      final ok = await container.read(authControllerProvider.notifier).login(
            email: 'student@college.edu',
            password: 'WrongPassword',
          );

      final state = container.read(authControllerProvider);
      expect(ok, isFalse);
      expect(state.status, AuthStatus.unauthenticated);
      expect(state.errorMessage, 'Invalid email or password.');
      expect(storage.token, isNull);
    });

    test('L-01: unexpected parsing error exits isSubmitting cleanly', () async {
      repository.loginError = const FormatException('Unexpected HTML');

      final ok = await container.read(authControllerProvider.notifier).login(
            email: 'student@college.edu',
            password: 'Password123!',
          );

      final state = container.read(authControllerProvider);
      expect(ok, isFalse);
      expect(state.isSubmitting, isFalse);
      expect(state.status, AuthStatus.unauthenticated);
      expect(state.errorMessage, 'Something went wrong. Please try again.');
    });

    test('signup sends optional timezone and persists token', () async {
      final ok = await container.read(authControllerProvider.notifier).signup(
            email: 'new@college.edu',
            password: 'Password123!',
            timezone: 'Asia/Kolkata',
          );

      final state = container.read(authControllerProvider);
      expect(ok, isTrue);
      expect(repository.lastSignupTimezone, 'Asia/Kolkata');
      expect(state.status, AuthStatus.authenticated);
      expect(storage.token, 'fresh_signup_token');
    });

    test('logout revokes server session and clears local token even on network error', () async {
      storage.token = 'active_token';
      repository.logoutError = const ApiException(
        message: 'Offline',
        isNetworkError: true,
      );

      await container.read(authControllerProvider.notifier).logout();

      final state = container.read(authControllerProvider);
      expect(repository.logoutCalled, isTrue);
      expect(storage.token, isNull);
      expect(state.status, AuthStatus.unauthenticated);
    });

    test('M-02: stale bootstrap finishing after logout cannot re-authenticate', () async {
      storage.token = 'stored_token';
      final meCompleter = Completer<UserModel>();
      repository.meCompleter = meCompleter;

      final notifier = container.read(authControllerProvider.notifier);
      final bootstrapFuture = notifier.bootstrap();

      // Ensure bootstrap is awaiting getMe().
      await Future<void>.delayed(Duration.zero);

      await notifier.logout();
      expect(container.read(authControllerProvider).status, AuthStatus.unauthenticated);

      // Now stale bootstrap resolves with a user.
      meCompleter.complete(
        UserModel(
          id: 'stale-user',
          email: 'stale@college.edu',
          timezone: 'Asia/Kolkata',
          createdAt: DateTime.utc(2026, 12, 9),
        ),
      );
      await bootstrapFuture;

      final state = container.read(authControllerProvider);
      expect(state.status, AuthStatus.unauthenticated);
      expect(state.user, isNull);
      expect(storage.token, isNull);
    });

    test('M-02: stale bootstrap finishing after login does not overwrite logged-in user', () async {
      storage.token = 'old_token';
      final meCompleter = Completer<UserModel>();
      repository.meCompleter = meCompleter;

      final notifier = container.read(authControllerProvider.notifier);
      final bootstrapFuture = notifier.bootstrap();
      await Future<void>.delayed(Duration.zero);

      final loggedIn = await notifier.login(
        email: 'newer@college.edu',
        password: 'Password123!',
      );
      expect(loggedIn, isTrue);
      expect(container.read(authControllerProvider).user?.email, 'newer@college.edu');

      // Stale bootstrap resolves later.
      meCompleter.complete(
        UserModel(
          id: 'older-user',
          email: 'older@college.edu',
          timezone: 'Asia/Kolkata',
          createdAt: DateTime.utc(2026, 12, 9),
        ),
      );
      await bootstrapFuture;

      final state = container.read(authControllerProvider);
      expect(state.status, AuthStatus.authenticated);
      expect(state.user?.email, 'newer@college.edu');
    });

    test('M-02: duplicate login calls while submitting are ignored', () async {
      final loginCompleter = Completer<AuthSessionResult>();
      repository.loginCompleter = loginCompleter;

      final notifier = container.read(authControllerProvider.notifier);
      final firstCall = notifier.login(
        email: 'student@college.edu',
        password: 'Password123!',
      );
      final secondCall = notifier.login(
        email: 'student@college.edu',
        password: 'Password123!',
      );

      expect(await secondCall, isFalse);
      expect(repository.loginCalls, 1);

      loginCompleter.complete(
        AuthSessionResult(
          user: UserModel(
            id: 'u-1',
            email: 'student@college.edu',
            timezone: 'Asia/Kolkata',
            createdAt: DateTime.utc(2026, 12, 9),
          ),
          sessionToken: 'tok-1',
          expiresAt: DateTime.utc(2026, 12, 16),
        ),
      );

      expect(await firstCall, isTrue);
      expect(container.read(authControllerProvider).status, AuthStatus.authenticated);
    });

    test('M-02: duplicate signup calls while submitting are ignored', () async {
      final signupCompleter = Completer<AuthSessionResult>();
      repository.signupCompleter = signupCompleter;

      final notifier = container.read(authControllerProvider.notifier);
      final firstCall = notifier.signup(
        email: 'new@college.edu',
        password: 'Password123!',
      );
      final secondCall = notifier.signup(
        email: 'new@college.edu',
        password: 'Password123!',
      );

      expect(await secondCall, isFalse);
      expect(repository.signupCalls, 1);

      signupCompleter.complete(
        AuthSessionResult(
          user: UserModel(
            id: 'u-2',
            email: 'new@college.edu',
            timezone: 'Asia/Kolkata',
            createdAt: DateTime.utc(2026, 12, 9),
          ),
          sessionToken: 'tok-2',
          expiresAt: DateTime.utc(2026, 12, 16),
        ),
      );

      expect(await firstCall, isTrue);
      expect(container.read(authControllerProvider).status, AuthStatus.authenticated);
    });

    test('M-02 & L-03: handleUnauthorized invalidates in-flight request and clears session', () async {
      final loginCompleter = Completer<AuthSessionResult>();
      repository.loginCompleter = loginCompleter;

      final notifier = container.read(authControllerProvider.notifier);
      final inFlightLogin = notifier.login(
        email: 'student@college.edu',
        password: 'Password123!',
      );

      notifier.handleUnauthorized();

      var state = container.read(authControllerProvider);
      expect(state.status, AuthStatus.unauthenticated);
      expect(state.errorMessage, contains('session has expired'));

      // Complete stale login — must not overwrite unauthorized state.
      loginCompleter.complete(
        AuthSessionResult(
          user: UserModel(
            id: 'u-1',
            email: 'student@college.edu',
            timezone: 'Asia/Kolkata',
            createdAt: DateTime.utc(2026, 12, 9),
          ),
          sessionToken: 'stale-tok',
          expiresAt: DateTime.utc(2026, 12, 16),
        ),
      );

      expect(await inFlightLogin, isFalse);
      state = container.read(authControllerProvider);
      expect(state.status, AuthStatus.unauthenticated);
      expect(state.user, isNull);
    });

    test('L-03: handleUnauthorized is a no-op when already cleanly unauthenticated', () async {
      await container.read(authControllerProvider.notifier).bootstrap();

      var notifications = 0;
      container.listen<AuthState>(
        authControllerProvider,
        (_, _) => notifications++,
      );

      container.read(authControllerProvider.notifier).handleUnauthorized();
      expect(notifications, 0);
    });
  });
}
