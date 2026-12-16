import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/router/app_router.dart';
import 'core/theme/kheyal_theme.dart';
import 'features/auth/providers/auth_controller.dart';
import 'features/notifications/providers/push_providers.dart';

/// Root Kheyal Flutter application wired to GoRouter & Riverpod.
class KheyalApp extends ConsumerStatefulWidget {
  const KheyalApp({
    super.key,
    this.useGoogleFonts = true,
    this.autoBootstrap = true,
  });

  final bool useGoogleFonts;
  final bool autoBootstrap;

  @override
  ConsumerState<KheyalApp> createState() => _KheyalAppState();
}

class _KheyalAppState extends ConsumerState<KheyalApp> {
  @override
  void initState() {
    super.initState();
    if (widget.autoBootstrap) {
      Future.microtask(() {
        if (!mounted) return;
        ref.read(authControllerProvider.notifier).bootstrap();
      });
    }
  }

  void _consumePendingNotificationRoute() {
    final authState = ref.read(authControllerProvider);
    final splashElapsed = ref.read(splashMinDurationElapsedProvider);
    final pendingRoute = ref.read(pendingNotificationRouteProvider);
    // M34C-H-02: Wait until both authentication AND the minimum splash gate
    // have completed so GoRouter's splash->home redirect never drops the route.
    if (!authState.isAuthenticated || !splashElapsed || pendingRoute == null) {
      return;
    }

    ref.read(pendingNotificationRouteProvider.notifier).clear();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!ref.read(authControllerProvider).isAuthenticated) return;
      if (!ref.read(splashMinDurationElapsedProvider)) return;
      ref.read(appRouterProvider).push(pendingRoute);
    });
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    // Keep account-isolated push lifecycle active while authenticated.
    ref.watch(pushNotificationControllerProvider);

    ref.listen<String?>(pendingNotificationRouteProvider, (_, next) {
      if (next != null) {
        _consumePendingNotificationRoute();
      }
    });
    ref.listen<AuthState>(authControllerProvider, (_, next) {
      if (next.isAuthenticated) {
        _consumePendingNotificationRoute();
      }
    });
    ref.listen<bool>(splashMinDurationElapsedProvider, (_, next) {
      if (next) {
        _consumePendingNotificationRoute();
      }
    });

    return MaterialApp.router(
      title: 'Kheyal',
      debugShowCheckedModeBanner: false,
      theme: KheyalTheme.light(useGoogleFonts: widget.useGoogleFonts),
      routerConfig: router,
    );
  }
}
