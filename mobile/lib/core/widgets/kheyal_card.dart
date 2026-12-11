import 'package:flutter/material.dart';
import '../theme/kheyal_colors.dart';
import '../theme/kheyal_spacing.dart';

/// Frosted Stitch surface card (`rounded-xl`, soft shadow, subtle edge).
class KheyalCard extends StatelessWidget {
  const KheyalCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(KheyalSpacing.md),
    this.color,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: color ?? KheyalColors.surfaceLowest.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(KheyalSpacing.radiusMd),
        border: Border.all(
          color: KheyalColors.outlineVariant.withValues(alpha: 0.25),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: KheyalColors.primary.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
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
