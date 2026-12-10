import 'package:flutter/material.dart';
import '../../../../core/theme/kheyal_colors.dart';
import '../../../../core/theme/kheyal_spacing.dart';

/// High-contrast overdue alert banner displayed on `06. Home Dashboard`
/// whenever `overdueCount > 0`.
class OverdueAlertBanner extends StatelessWidget {
  const OverdueAlertBanner({
    super.key,
    required this.overdueCount,
    this.onTap,
  });

  final int overdueCount;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    if (overdueCount <= 0) {
      return const SizedBox.shrink();
    }

    final textTheme = Theme.of(context).textTheme;
    final label = overdueCount == 1
        ? '1 overdue deadline needs attention'
        : '$overdueCount overdue deadlines need attention';

    return Material(
      color: KheyalColors.errorContainer,
      borderRadius: BorderRadius.circular(KheyalSpacing.radiusSm),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(KheyalSpacing.radiusSm),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: KheyalSpacing.md,
            vertical: KheyalSpacing.sm + 4,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(KheyalSpacing.radiusSm),
            border: Border.all(
              color: KheyalColors.error.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                color: KheyalColors.error,
                size: 22,
              ),
              const SizedBox(width: KheyalSpacing.sm + 2),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: textTheme.labelLarge?.copyWith(
                        color: KheyalColors.onErrorContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Tap to review in Study Planner',
                      style: textTheme.bodySmall?.copyWith(
                        color: KheyalColors.onErrorContainer,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: KheyalSpacing.xs),
              const Icon(
                Icons.chevron_right_rounded,
                color: KheyalColors.onErrorContainer,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
