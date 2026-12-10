import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/onboarding_screen.dart';
import '../../features/auth/presentation/signup_screen.dart';
import '../../features/auth/presentation/splash_screen.dart';
import '../../features/auth/providers/auth_controller.dart';
import '../../features/dashboard/presentation/home_shell_screen.dart';
import '../../features/deadlines/presentation/smart_capture_screen.dart';
import 'route_paths.dart';

/// Bridges routing-relevant Riverpod [authControllerProvider] changes into GoRouter.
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
  }
}

/// Pure redirect function for deterministic unit & widget testing.
String? resolveAuthRedirect({
  required AuthState authState,
  required String currentLocation,
}) {
  final isSplash = currentLocation == RoutePaths.splash;
  final isOnboarding = currentLocation == RoutePaths.onboarding;
  final isAuthRoute =
      currentLocation == RoutePaths.login || currentLocation == RoutePaths.signup;

  if (authState.status == AuthStatus.initial ||
      authState.status == AuthStatus.bootstrapError) {
    return isSplash ? null : RoutePaths.splash;
  }

  if (authState.status == AuthStatus.authenticated) {
    if (isSplash || isOnboarding || isAuthRoute) {
      return RoutePaths.home;
    }
    return null;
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
      return resolveAuthRedirect(
        authState: authState,
        currentLocation: state.matchedLocation,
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
        path: RoutePaths.home,
        builder: (context, state) => const HomeShellScreen(),
      ),
      GoRoute(
        path: RoutePaths.capture,
        builder: (context, state) => const SmartCaptureScreen(),
      ),
    ],
  );
});
