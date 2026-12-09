import 'package:flutter/material.dart';
import 'core/theme/kheyal_colors.dart';
import 'core/theme/kheyal_spacing.dart';
import 'core/theme/kheyal_theme.dart';
import 'core/widgets/kheyal_ambient_background.dart';
import 'core/widgets/kheyal_card.dart';

/// Root Kheyal Flutter application (M1 Stage 2 Foundation Shell).
/// GoRouter & Riverpod auth flows will be wired in M1 Stages 3–4.
class KheyalApp extends StatelessWidget {
  const KheyalApp({
    super.key,
    this.useGoogleFonts = true,
  });

  final bool useGoogleFonts;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Kheyal',
      debugShowCheckedModeBanner: false,
      theme: KheyalTheme.light(useGoogleFonts: useGoogleFonts),
      home: const _FoundationPreviewScreen(),
    );
  }
}

class _FoundationPreviewScreen extends StatelessWidget {
  const _FoundationPreviewScreen();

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
                    ClipOval(
                      child: Image.asset(
                        'assets/images/kheyal_logo_circle.png',
                        width: 88,
                        height: 88,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(height: KheyalSpacing.md),
                    Text(
                      'Kheyal',
                      style: textTheme.headlineLarge?.copyWith(
                        color: KheyalColors.primary,
                      ),
                    ),
                    const SizedBox(height: KheyalSpacing.xs),
                    Text(
                      'Plan Smart. Move Forward.',
                      style: textTheme.bodyMedium?.copyWith(
                        color: KheyalColors.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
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
