import 'package:flutter/material.dart';
import '../theme/kheyal_colors.dart';
import '../theme/kheyal_spacing.dart';

/// Frosted Stitch surface card (`rounded-xl`, whisper-soft shadow, subtle edge).
class KheyalCard extends StatelessWidget {
  const KheyalCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(KheyalSpacing.md),
    this.color,
    this.elevated = true,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: color ?? KheyalColors.surfaceLowest.withValues(alpha: 0.90),
        borderRadius: BorderRadius.circular(KheyalSpacing.radiusMd),
        border: Border.all(
          color: elevated
              ? Colors.white.withValues(alpha: 0.85)
              : KheyalColors.primaryContainer.withValues(alpha: 0.14),
          width: 1,
        ),
        boxShadow: elevated
            ? [
                BoxShadow(
                  color: KheyalColors.primary.withValues(alpha: 0.035),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(KheyalSpacing.radiusMd),
        child: Padding(
          padding: padding,
          child: child,
        ),
      ),
    );
  }
}
