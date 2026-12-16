import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/auth/presentation/forgot_password_screen.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/onboarding_screen.dart';
import '../../features/auth/presentation/reset_password_screen.dart';
import '../../features/auth/presentation/signup_screen.dart';
import '../../features/auth/presentation/splash_screen.dart';
import '../../features/auth/presentation/verify_reset_otp_screen.dart';
import '../../features/auth/providers/auth_controller.dart';
import '../../features/auth/providers/password_recovery_controller.dart';
import '../../features/dashboard/presentation/home_shell_screen.dart';
import '../../features/deadlines/presentation/smart_capture_screen.dart';
import '../../features/notifications/presentation/notification_centre_screen.dart';
import 'route_paths.dart';

/// Minimum duration [SplashScreen] remains visible once mounted on screen.
///
/// Defaults to 3,000 ms so the orbital splash animation plays cleanly before
/// transitioning. Overridable in non-splash widget tests for fast setup.
final splashMinDurationProvider = Provider<Duration>(
  (ref) => const Duration(milliseconds: 3000),
);

/// Tracks whether [SplashScreen]'s minimum display timer has elapsed.
///
/// Started by [SplashScreen] when its first frame is visible (never during
/// background process initialization).
class SplashMinDurationNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void markElapsed() {
    if (!state) {
      state = true;
    }
  }

  void reset() {
    if (state) {
      state = false;
    }
  }
}

final splashMinDurationElapsedProvider =
    NotifierProvider<SplashMinDurationNotifier, bool>(
  SplashMinDurationNotifier.new,
);

/// Bridges routing-relevant Riverpod [authControllerProvider] and splash-gate
/// changes into GoRouter.
class _RouterRefreshNotifier extends ChangeNotifier {
  _RouterRefreshNotifier(Ref ref) {
    ref.listen<AuthState>(
      authControllerProvider,
      (previous, next) {
        if (previous?.status != next.status ||
            previous?.onboardingCompleted != next.onboardingCompleted) {
          notifyListeners();
        }
      },
    );
    ref.listen<bool>(
      splashMinDurationElapsedProvider,
      (previous, next) {
        if (previous != next) {
          notifyListeners();
        }
      },
    );
  }
}

/// Pure redirect function for deterministic unit & widget testing.
String? resolveAuthRedirect({
  required AuthState authState,
  required String currentLocation,
  bool splashMinDurationElapsed = true,
  bool hasRecoveryEmail = false,
  bool hasResetToken = false,
}) {
  final isSplash = currentLocation == RoutePaths.splash;
  final isOnboarding = currentLocation == RoutePaths.onboarding;
  final isAuthRoute = currentLocation == RoutePaths.login ||
      currentLocation == RoutePaths.signup ||
      currentLocation == RoutePaths.forgotPassword ||
      currentLocation == RoutePaths.verifyResetOtp ||
      currentLocation == RoutePaths.resetPassword;

  if (authState.status == AuthStatus.initial ||
      authState.status == AuthStatus.bootstrapError) {
    return isSplash ? null : RoutePaths.splash;
  }

  if (isSplash && !splashMinDurationElapsed) {
    return null;
  }

  if (authState.status == AuthStatus.authenticated) {
    if (isSplash || isOnboarding || isAuthRoute) {
      return RoutePaths.home;
    }
    return null;
  }

  // Unauthenticated recovery prerequisite guards (never allow direct access
  // to OTP verification without an email or password reset without a token).
  if (currentLocation == RoutePaths.verifyResetOtp && !hasRecoveryEmail) {
    return RoutePaths.forgotPassword;
  }
  if (currentLocation == RoutePaths.resetPassword && !hasResetToken) {
    return RoutePaths.forgotPassword;
  }

  // Unauthenticated
  if (!authState.onboardingCompleted) {
    if (isOnboarding || isAuthRoute) return null;
    return RoutePaths.onboarding;
  }

  if (isAuthRoute) return null;
  return RoutePaths.login;
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier(ref);
  ref.onDispose(refreshNotifier.dispose);

  return GoRouter(
    initialLocation: RoutePaths.splash,
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final authState = ref.read(authControllerProvider);
      final splashElapsed = ref.read(splashMinDurationElapsedProvider);
      final recoveryState = ref.read(passwordRecoveryControllerProvider);
      return resolveAuthRedirect(
        authState: authState,
        currentLocation: state.matchedLocation,
        splashMinDurationElapsed: splashElapsed,
        hasRecoveryEmail: recoveryState.hasEmail,
        hasResetToken: recoveryState.hasResetToken,
      );
    },
    routes: [
      GoRoute(
        path: RoutePaths.splash,
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: RoutePaths.onboarding,
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(
        path: RoutePaths.login,
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: RoutePaths.signup,
        builder: (context, state) => const SignupScreen(),
      ),
      GoRoute(
        path: RoutePaths.forgotPassword,
        builder: (context, state) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: RoutePaths.verifyResetOtp,
        builder: (context, state) => const VerifyResetOtpScreen(),
      ),
      GoRoute(
        path: RoutePaths.resetPassword,
        builder: (context, state) => const ResetPasswordScreen(),
      ),
      GoRoute(
        path: RoutePaths.home,
        builder: (context, state) => const HomeShellScreen(),
      ),
      GoRoute(
        path: RoutePaths.capture,
        builder: (context, state) => const SmartCaptureScreen(),
      ),
      GoRoute(
        path: RoutePaths.notifications,
        builder: (context, state) => const NotificationCentreScreen(),
      ),
    ],
  );
});
