import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/auth/providers/auth_controller.dart';
import '../theme/kheyal_colors.dart';
import '../theme/kheyal_spacing.dart';
import '../widgets/kheyal_ambient_background.dart';
import '../widgets/kheyal_card.dart';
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
        builder: (context, state) => const _Stage3SplashPlaceholder(),
      ),
      GoRoute(
        path: RoutePaths.onboarding,
        builder: (context, state) => const _Stage3RoutePlaceholder(
          title: 'Welcome to Kheyal',
          subtitle: 'Onboarding screen (Stage 4)',
        ),
      ),
      GoRoute(
        path: RoutePaths.login,
        builder: (context, state) => const _Stage3RoutePlaceholder(
          title: 'Log In',
          subtitle: 'Login screen (Stage 4)',
        ),
      ),
      GoRoute(
        path: RoutePaths.signup,
        builder: (context, state) => const _Stage3RoutePlaceholder(
          title: 'Sign Up',
          subtitle: 'Sign up screen (Stage 4)',
        ),
      ),
      GoRoute(
        path: RoutePaths.home,
        builder: (context, state) => const _Stage3RoutePlaceholder(
          title: 'Home Shell',
          subtitle: 'Authenticated Home Shell (Stage 4)',
        ),
      ),
    ],
  );
});

class _Stage3SplashPlaceholder extends ConsumerWidget {
  const _Stage3SplashPlaceholder();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authControllerProvider);
    final isError = authState.status == AuthStatus.bootstrapError;

    return _Stage3RoutePlaceholder(
      title: 'Kheyal',
      subtitle: isError
          ? (authState.errorMessage ??
              'Unable to verify your session. Please try again.')
          : 'Plan Smart. Move Forward.',
      showLogo: true,
      action: isError
          ? Padding(
              padding: const EdgeInsets.only(top: KheyalSpacing.md),
              child: FilledButton(
                onPressed: () {
                  ref
                      .read(authControllerProvider.notifier)
                      .bootstrap(forceRetry: true);
                },
                child: const Text('Retry'),
              ),
            )
          : null,
    );
  }
}

class _Stage3RoutePlaceholder extends StatelessWidget {
  const _Stage3RoutePlaceholder({
    required this.title,
    required this.subtitle,
    this.showLogo = false,
    this.action,
  });

  final String title;
  final String subtitle;
  final bool showLogo;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      body: KheyalAmbientBackground(
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: KheyalSpacing.screenPadding,
              child: KheyalCard(
                padding: const EdgeInsets.all(KheyalSpacing.lg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (showLogo) ...[
                      ClipOval(
                        child: Image.asset(
                          'assets/images/kheyal_logo_circle.png',
                          width: 88,
                          height: 88,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const SizedBox(height: KheyalSpacing.md),
                    ],
                    Text(
                      title,
                      style: textTheme.headlineLarge?.copyWith(
                        color: KheyalColors.primary,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: KheyalSpacing.xs),
                    Text(
                      subtitle,
                      style: textTheme.bodyMedium?.copyWith(
                        color: KheyalColors.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    ?action,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
