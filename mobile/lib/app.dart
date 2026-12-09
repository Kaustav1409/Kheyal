import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/router/app_router.dart';
import 'core/theme/kheyal_theme.dart';
import 'features/auth/providers/auth_controller.dart';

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

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);

    return MaterialApp.router(
      title: 'Kheyal',
      debugShowCheckedModeBanner: false,
      theme: KheyalTheme.light(useGoogleFonts: widget.useGoogleFonts),
      routerConfig: router,
    );
  }
}
