import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/storage/secure_token_storage.dart';
import '../data/auth_repository.dart';
import '../data/user_model.dart';

enum AuthStatus {
  initial,
  bootstrapError,
  authenticated,
  unauthenticated,
}

class AuthState {
  const AuthState({
    this.status = AuthStatus.initial,
    this.user,
    this.onboardingCompleted = false,
    this.isSubmitting = false,
    this.errorMessage,
    this.fieldErrors = const {},
  });

  final AuthStatus status;
  final UserModel? user;
  final bool onboardingCompleted;
  final bool isSubmitting;
  final String? errorMessage;
  final Map<String, String> fieldErrors;

  bool get isAuthenticated => status == AuthStatus.authenticated && user != null;

  AuthState copyWith({
    AuthStatus? status,
    UserModel? user,
    bool clearUser = false,
    bool? onboardingCompleted,
    bool? isSubmitting,
    String? errorMessage,
    bool clearError = false,
    Map<String, String>? fieldErrors,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: clearUser ? null : (user ?? this.user),
      onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      fieldErrors: clearError ? const {} : (fieldErrors ?? this.fieldErrors),
    );
  }
}

final tokenStorageProvider = Provider<TokenStorage>((ref) {
  return SecureTokenStorage();
});

final dioProvider = Provider<Dio>((ref) {
  final storage = ref.watch(tokenStorageProvider);
  return createKheyalDio(
    tokenStorage: storage,
    onUnauthorized: () {
      ref.read(authControllerProvider.notifier).handleUnauthorized();
    },
  );
});

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final dio = ref.watch(dioProvider);
  return DioAuthRepository(dio: dio);
});

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

/// Optional pre-logout cleanup hook (used by M3.4b to unregister and rotate
/// the device's FCM token while the current account's Bearer token is still
/// valid, without introducing a circular Riverpod dependency).
final beforeLogoutHookProvider = Provider<Future<void> Function()?>((ref) {
  return null;
});

class AuthController extends Notifier<AuthState> {
  int _operationEpoch = 0;
  bool _bootstrapAttempted = false;

  @override
  AuthState build() {
    _operationEpoch = 0;
    _bootstrapAttempted = false;
    return const AuthState();
  }

  TokenStorage get _storage => ref.read(tokenStorageProvider);
  AuthRepository get _repository => ref.read(authRepositoryProvider);

  /// Restores persisted onboarding flag and validates stored session token via GET /auth/me.
  ///
  /// Preserves the stored token on transient failures (network/timeout/5xx) and
  /// transitions to [AuthStatus.bootstrapError] so the user can retry without
  /// being forced to log in again. Deletes the token only on explicit HTTP 401.
  Future<void> bootstrap({bool forceRetry = false}) async {
    if (_bootstrapAttempted && !forceRetry) {
      return;
    }
    if (state.status == AuthStatus.authenticated) {
      return;
    }

    _bootstrapAttempted = true;
    final opEpoch = ++_operationEpoch;

    if (forceRetry && state.status == AuthStatus.bootstrapError) {
      state = state.copyWith(status: AuthStatus.initial, clearError: true);
    }

    final onboardingCompleted = await _storage.readOnboardingCompleted();
    if (opEpoch != _operationEpoch) return;

    final storedToken = await _storage.readToken();
    if (opEpoch != _operationEpoch) return;

    if (storedToken == null) {
      state = AuthState(
        status: AuthStatus.unauthenticated,
        onboardingCompleted: onboardingCompleted,
      );
      return;
    }

    try {
      final user = await _repository.getMe(skipUnauthorizedHandler: true);
      if (opEpoch != _operationEpoch) return;

      state = AuthState(
        status: AuthStatus.authenticated,
        user: user,
        onboardingCompleted: true,
      );
    } on ApiException catch (err) {
      if (opEpoch != _operationEpoch) return;

      if (err.statusCode == 401) {
        await _storage.deleteToken();
        if (opEpoch != _operationEpoch) return;

        state = AuthState(
          status: AuthStatus.unauthenticated,
          onboardingCompleted: onboardingCompleted,
        );
      } else {
        // Transient network/timeout/5xx error: preserve stored token for retry.
        state = AuthState(
          status: AuthStatus.bootstrapError,
          onboardingCompleted: onboardingCompleted,
          errorMessage: err.message,
        );
      }
    } catch (_) {
      if (opEpoch != _operationEpoch) return;

      state = AuthState(
        status: AuthStatus.bootstrapError,
        onboardingCompleted: onboardingCompleted,
        errorMessage: 'Unable to verify your session. Please try again.',
      );
    }
  }

  Future<void> completeOnboarding() async {
    await _storage.writeOnboardingCompleted(true);
    if (!state.onboardingCompleted) {
      state = state.copyWith(onboardingCompleted: true);
    }
  }

  Future<bool> login({
    required String email,
    required String password,
  }) async {
    if (state.isSubmitting) {
      return false;
    }

    final opEpoch = ++_operationEpoch;
    state = state.copyWith(isSubmitting: true, clearError: true);

    try {
      final result = await _repository.login(email: email, password: password);
      if (opEpoch != _operationEpoch) return false;

      await _storage.writeToken(result.sessionToken);
      await _storage.writeOnboardingCompleted(true);
      if (opEpoch != _operationEpoch) return false;

      state = AuthState(
        status: AuthStatus.authenticated,
        user: result.user,
        onboardingCompleted: true,
      );
      return true;
    } on ApiException catch (err) {
      if (opEpoch != _operationEpoch) return false;

      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        isSubmitting: false,
        errorMessage: err.message,
        fieldErrors: err.fieldErrors,
      );
      return false;
    } catch (_) {
      if (opEpoch != _operationEpoch) return false;

      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        isSubmitting: false,
        errorMessage: 'Something went wrong. Please try again.',
        fieldErrors: const {},
      );
      return false;
    }
  }

  Future<bool> signup({
    required String email,
    required String password,
    String? displayName,
    String? timezone,
  }) async {
    if (state.isSubmitting) {
      return false;
    }

    final opEpoch = ++_operationEpoch;
    state = state.copyWith(isSubmitting: true, clearError: true);

    try {
      final result = await _repository.signup(
        email: email,
        password: password,
        displayName: displayName,
        timezone: timezone,
      );
      if (opEpoch != _operationEpoch) return false;

      await _storage.writeToken(result.sessionToken);
      await _storage.writeOnboardingCompleted(true);
      if (opEpoch != _operationEpoch) return false;

      state = AuthState(
        status: AuthStatus.authenticated,
        user: result.user,
        onboardingCompleted: true,
      );
      return true;
    } on ApiException catch (err) {
      if (opEpoch != _operationEpoch) return false;

      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        isSubmitting: false,
        errorMessage: err.message,
        fieldErrors: err.fieldErrors,
      );
      return false;
    } catch (_) {
      if (opEpoch != _operationEpoch) return false;

      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        isSubmitting: false,
        errorMessage: 'Something went wrong. Please try again.',
        fieldErrors: const {},
      );
      return false;
    }
  }

  Future<void> logout() async {
    final opEpoch = ++_operationEpoch;
    state = state.copyWith(isSubmitting: true, clearError: true);

    // M3.4b: run best-effort push token unregister + rotation while the current
    // account's Bearer token is still valid, before revoking the session.
    final beforeLogout = ref.read(beforeLogoutHookProvider);
    if (beforeLogout != null) {
      try {
        await beforeLogout();
      } catch (_) {
        // Push cleanup failure must never block session logout.
      }
    }

    try {
      await _repository.logout();
    } on ApiException {
      // Always clear local session even if server is unreachable.
    } catch (_) {
      // Always clear local session even on unexpected client errors.
    } finally {
      await _storage.deleteToken();
      if (opEpoch == _operationEpoch) {
        state = AuthState(
          status: AuthStatus.unauthenticated,
          onboardingCompleted: state.onboardingCompleted,
        );
      }
    }
  }

  void handleUnauthorized() {
    ++_operationEpoch;

    if (state.status == AuthStatus.unauthenticated &&
        state.user == null &&
        !state.isSubmitting) {
      return;
    }

    state = AuthState(
      status: AuthStatus.unauthenticated,
      onboardingCompleted: state.onboardingCompleted,
      errorMessage: 'Your session has expired. Please log in again.',
    );
  }

  void syncUserProfile({
    String? displayName,
    bool clearDisplayName = false,
    String? timezone,
  }) {
    final current = state.user;
    if (!state.isAuthenticated || current == null) return;
    final updated = current.copyWith(
      displayName: displayName,
      clearDisplayName: clearDisplayName,
      timezone: timezone,
    );
    state = state.copyWith(user: updated);
  }

  void clearError() {
    if (state.errorMessage == null && state.fieldErrors.isEmpty) {
      return;
    }
    state = state.copyWith(clearError: true);
  }
}
