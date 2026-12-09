import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/kheyal_colors.dart';
import '../../../core/theme/kheyal_spacing.dart';
import '../../../core/widgets/kheyal_ambient_background.dart';
import '../../../core/widgets/kheyal_button.dart';
import '../../../core/widgets/kheyal_card.dart';
import '../../../core/widgets/kheyal_error_banner.dart';
import '../providers/auth_controller.dart';

/// Stitch `01. Splash Screen (Refined)` (`ea85904283b74752a99fef37e8d39ecf`).
///
/// Displays the Academic Blue brand identity while [AuthController.bootstrap]
/// validates any stored session token, and offers an inline Retry action on
/// transient network/5xx failures ([AuthStatus.bootstrapError]) without
/// clearing the user's stored session.
class SplashScreen extends ConsumerWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authControllerProvider);
    final textTheme = Theme.of(context).textTheme;
    final isBootstrapError = authState.status == AuthStatus.bootstrapError;

    return Scaffold(
      body: KheyalAmbientBackground(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                padding: KheyalSpacing.screenPadding,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minWidth:
                        constraints.maxWidth - (KheyalSpacing.screenMargin * 2),
                    minHeight: constraints.maxHeight - (KheyalSpacing.md * 2),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: KheyalColors.surfaceLowest,
                          boxShadow: [
                            BoxShadow(
                              color: KheyalColors.primary.withValues(alpha: 0.14),
                              blurRadius: 24,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: ClipOval(
                          child: Image.asset(
                            'assets/images/kheyal_logo_circle.png',
                            width: 96,
                            height: 96,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      const SizedBox(height: KheyalSpacing.lg),
                      Text(
                        'Kheyal',
                        style: textTheme.headlineLarge?.copyWith(
                          color: KheyalColors.primary,
                          fontSize: 36,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: KheyalSpacing.xs + 2),
                      Text(
                        'Plan Smart. Move Forward.',
                        style: textTheme.bodyLarge?.copyWith(
                          color: KheyalColors.onSurfaceVariant,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: KheyalSpacing.xl),
                      if (isBootstrapError)
                        KheyalCard(
                          padding: const EdgeInsets.all(KheyalSpacing.md),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              KheyalErrorBanner(
                                message: authState.errorMessage ??
                                    'Unable to verify your session. Please try again.',
                              ),
                              const SizedBox(height: KheyalSpacing.md),
                              KheyalButton(
                                label: 'Retry',
                                onPressed: () {
                                  ref
                                      .read(authControllerProvider.notifier)
                                      .bootstrap(forceRetry: true);
                                },
                              ),
                            ],
                          ),
                        )
                      else ...[
                        const SizedBox(
                          width: 28,
                          height: 28,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.6,
                            color: KheyalColors.primaryContainer,
                          ),
                        ),
                        const SizedBox(height: KheyalSpacing.sm + 4),
                        Text(
                          'Preparing your workspace...',
                          style: textTheme.bodySmall?.copyWith(
                            color: KheyalColors.secondary,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
