import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/kheyal_colors.dart';
import '../../../core/theme/kheyal_spacing.dart';
import '../../../core/widgets/kheyal_button.dart';
import '../../../core/widgets/kheyal_card.dart';
import '../../../core/widgets/kheyal_error_banner.dart';
import '../providers/auth_controller.dart';

/// Stitch `01. Splash Screen (Refined)` (`ea85904283b74752a99fef37e8d39ecf`).
///
/// Faithfully implements the Stitch orbital emblem (3 concentric rings with
/// dashed middle orbit, soft `primaryFixed` glow, 96×96 Kheyal logo, and 4
/// counter-rotating feature pills), `DM Serif Display` 36px brand heading,
/// 3-dot pulsing pill loader, and `KHEYAL • V1.0` footer, while preserving
/// inline [AuthStatus.bootstrapError] recovery.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with TickerProviderStateMixin {
  late final AnimationController _outerOrbitController;
  late final AnimationController _innerOrbitController;
  late final AnimationController _pulseController;
  Timer? _minDurationTimer;
  bool _timerStarted = false;

  @override
  void initState() {
    super.initState();
    _outerOrbitController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 42),
    );
    _innerOrbitController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 28),
    );
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );

    // Start the minimum 3-second display timer only once SplashScreen is
    // actually mounted and its first frame is rendered on screen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _timerStarted) return;
      _timerStarted = true;

      if (ref.read(splashMinDurationElapsedProvider)) return;

      final minDuration = ref.read(splashMinDurationProvider);
      if (minDuration <= Duration.zero) {
        ref.read(splashMinDurationElapsedProvider.notifier).markElapsed();
        return;
      }

      _minDurationTimer = Timer(minDuration, () {
        if (!mounted) return;
        ref.read(splashMinDurationElapsedProvider.notifier).markElapsed();
      });
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimations(
      paused: ref.read(authControllerProvider).status ==
              AuthStatus.bootstrapError ||
          MediaQuery.disableAnimationsOf(context),
    );
  }

  void _syncAnimations({required bool paused}) {
    if (paused) {
      if (_outerOrbitController.isAnimating) _outerOrbitController.stop();
      if (_innerOrbitController.isAnimating) _innerOrbitController.stop();
      if (_pulseController.isAnimating) _pulseController.stop();
    } else {
      if (!_outerOrbitController.isAnimating) _outerOrbitController.repeat();
      if (!_innerOrbitController.isAnimating) _innerOrbitController.repeat();
      if (!_pulseController.isAnimating) _pulseController.repeat();
    }
  }

  @override
  void dispose() {
    _minDurationTimer?.cancel();
    _outerOrbitController.dispose();
    _innerOrbitController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final textTheme = Theme.of(context).textTheme;
    final isBootstrapError = authState.status == AuthStatus.bootstrapError;
    _syncAnimations(
      paused: isBootstrapError || MediaQuery.disableAnimationsOf(context),
    );

    return Scaffold(
      backgroundColor: KheyalColors.surface,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: KheyalColors.surface),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: KheyalSpacing.screenMargin,
                    vertical: KheyalSpacing.lg,
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minWidth: constraints.maxWidth -
                          (KheyalSpacing.screenMargin * 2),
                      minHeight:
                          math.max(0, constraints.maxHeight - (KheyalSpacing.lg * 2)),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        SizedBox(height: isBootstrapError ? 4 : 16),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Builder(
                              builder: (context) {
                                final maxDim = isBootstrapError
                                    ? math.min(
                                        240.0,
                                        constraints.maxHeight * 0.34,
                                      )
                                    : math.min(
                                        320.0,
                                        math.min(
                                          constraints.maxWidth -
                                              (KheyalSpacing.screenMargin * 2),
                                          constraints.maxHeight * 0.46,
                                        ),
                                      );
                                return SizedBox(
                                  width: maxDim,
                                  height: maxDim,
                                  child: FittedBox(
                                    fit: BoxFit.contain,
                                    child: _OrbitalBrandEmblem(
                                      outerOrbit: _outerOrbitController,
                                      innerOrbit: _innerOrbitController,
                                    ),
                                  ),
                                );
                              },
                            ),
                            SizedBox(
                              height: isBootstrapError
                                  ? KheyalSpacing.md
                                  : KheyalSpacing.lg,
                            ),
                            Text(
                              'Kheyal',
                              style: textTheme.headlineLarge?.copyWith(
                                fontSize: 36,
                                height: 42 / 36,
                                fontWeight: FontWeight.w400,
                                letterSpacing: -0.72,
                                color: const Color(0xFF001D33),
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: KheyalSpacing.sm),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 260),
                              child: Text(
                                'Your learning. Your ideas. Your people. One workspace.',
                                style: textTheme.bodyMedium?.copyWith(
                                  fontSize: 15,
                                  height: 1.55,
                                  letterSpacing: 0.15,
                                  color: KheyalColors.onSurfaceVariant
                                      .withValues(alpha: 0.8),
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ],
                        ),
                        Padding(
                          padding: const EdgeInsets.only(
                            top: KheyalSpacing.lg,
                            bottom: KheyalSpacing.sm,
                          ),
                          child: isBootstrapError
                              ? KheyalCard(
                                  padding:
                                      const EdgeInsets.all(KheyalSpacing.md),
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
                                              .read(
                                                authControllerProvider.notifier,
                                              )
                                              .bootstrap(forceRetry: true);
                                        },
                                      ),
                                    ],
                                  ),
                                )
                              : Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _PulsingDotsPill(
                                      animation: _pulseController,
                                    ),
                                    const SizedBox(height: KheyalSpacing.sm + 4),
                                    Text(
                                      'KHEYAL • V1.0',
                                      style: textTheme.bodySmall?.copyWith(
                                        fontSize: 12,
                                        letterSpacing: 1.8,
                                        color: KheyalColors.outline
                                            .withValues(alpha: 0.7),
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _OrbitalBrandEmblem extends StatelessWidget {
  const _OrbitalBrandEmblem({
    required this.outerOrbit,
    required this.innerOrbit,
  });

  final Animation<double> outerOrbit;
  final Animation<double> innerOrbit;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 320,
      height: 320,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          // Outer solid ring (304px)
          Container(
            width: 304,
            height: 304,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: KheyalColors.primaryContainer.withValues(alpha: 0.20),
                width: 1,
              ),
            ),
          ),
          // Middle dashed ring (260px)
          CustomPaint(
            size: const Size(260, 260),
            painter: _DashedCirclePainter(
              color: KheyalColors.primaryContainer.withValues(alpha: 0.16),
            ),
          ),
          // Inner solid ring (216px)
          Container(
            width: 216,
            height: 216,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: KheyalColors.primaryContainer.withValues(alpha: 0.22),
                width: 1,
              ),
            ),
          ),
          // Soft primaryFixed radial glow behind logo
          Container(
            width: 140,
            height: 140,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  KheyalColors.primaryFixed.withValues(alpha: 0.65),
                  KheyalColors.primaryFixed.withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
          // Center 96×96 circular Kheyal logo
          Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: KheyalColors.surfaceLowest,
              border: Border.all(
                color: KheyalColors.outlineVariant.withValues(alpha: 0.30),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.14),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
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
          // Outer orbiting pills (Academy & Community, CCW)
          AnimatedBuilder(
            animation: outerOrbit,
            builder: (context, _) {
              final angle = -outerOrbit.value * 2 * math.pi;
              return Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  _OrbitingPillPosition(
                    radius: 152,
                    angleRad: -math.pi / 2 + angle,
                    child: const _OrbitPill(
                      dotColor: KheyalColors.primaryContainer,
                      icon: Icons.school_outlined,
                      label: 'Academy',
                    ),
                  ),
                  _OrbitingPillPosition(
                    radius: 152,
                    angleRad: math.pi / 2 + angle,
                    child: _OrbitPill(
                      dotColor:
                          KheyalColors.primaryContainer.withValues(alpha: 0.7),
                      icon: Icons.groups_outlined,
                      label: 'Community',
                    ),
                  ),
                ],
              );
            },
          ),
          // Inner orbiting pills (AI Studio & Notes, CW)
          AnimatedBuilder(
            animation: innerOrbit,
            builder: (context, _) {
              final angle = innerOrbit.value * 2 * math.pi;
              return Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  _OrbitingPillPosition(
                    radius: 108,
                    angleRad: angle,
                    child: const _OrbitPill(
                      dotColor: KheyalColors.primaryFixedDim,
                      icon: Icons.auto_awesome_outlined,
                      label: 'AI Studio',
                    ),
                  ),
                  _OrbitingPillPosition(
                    radius: 108,
                    angleRad: math.pi + angle,
                    child: const _OrbitPill(
                      dotColor: Color(0xFFAEC9E6),
                      icon: Icons.edit_note_rounded,
                      label: 'Notes',
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _OrbitingPillPosition extends StatelessWidget {
  const _OrbitingPillPosition({
    required this.radius,
    required this.angleRad,
    required this.child,
  });

  final double radius;
  final double angleRad;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dx = radius * math.cos(angleRad);
    final dy = radius * math.sin(angleRad);
    return Transform.translate(
      offset: Offset(dx, dy),
      child: child,
    );
  }
}

class _OrbitPill extends StatelessWidget {
  const _OrbitPill({
    required this.dotColor,
    required this.icon,
    required this.label,
  });

  final Color dotColor;
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: KheyalColors.surfaceLowest.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(KheyalSpacing.radiusFull),
        border: Border.all(
          color: KheyalColors.primaryContainer.withValues(alpha: 0.20),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: KheyalColors.primary.withValues(alpha: 0.08),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: dotColor,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 4),
          Icon(icon, size: 13, color: KheyalColors.primaryContainer),
          const SizedBox(width: 3),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: const Color(0xFF001D33),
                ),
          ),
        ],
      ),
    );
  }
}

class _PulsingDotsPill extends StatelessWidget {
  const _PulsingDotsPill({required this.animation});

  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: KheyalColors.surfaceLow.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(KheyalSpacing.radiusFull),
        border: Border.all(
          color: KheyalColors.outlineVariant.withValues(alpha: 0.20),
        ),
      ),
      child: AnimatedBuilder(
        animation: animation,
        builder: (context, _) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _dot(0.0, 1.0),
              const SizedBox(width: 8),
              _dot(0.25, 0.72),
              const SizedBox(width: 8),
              _dot(0.5, 0.45),
            ],
          );
        },
      ),
    );
  }

  Widget _dot(double phase, double baseAlpha) {
    final t = (animation.value + phase) % 1.0;
    final wave = 0.55 + 0.45 * math.sin(t * 2 * math.pi);
    return Container(
      width: 6,
      height: 6,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: KheyalColors.primary.withValues(
          alpha: (baseAlpha * wave).clamp(0.25, 1.0),
        ),
      ),
    );
  }
}

class _DashedCirclePainter extends CustomPainter {
  const _DashedCirclePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;
    const dashCount = 48;
    const sweep = (2 * math.pi) / dashCount;
    const dashSweep = sweep * 0.5;

    for (var i = 0; i < dashCount; i++) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        i * sweep,
        dashSweep,
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DashedCirclePainter oldDelegate) =>
      oldDelegate.color != color;
}
