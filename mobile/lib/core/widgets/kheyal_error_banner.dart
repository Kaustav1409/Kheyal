import 'package:flutter/material.dart';
import '../theme/kheyal_colors.dart';
import '../theme/kheyal_spacing.dart';

class KheyalErrorBanner extends StatelessWidget {
  const KheyalErrorBanner({
    super.key,
    required this.message,
  });

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: KheyalSpacing.md,
        vertical: 12,
      ),
      decoration: BoxDecoration(
        color: KheyalColors.errorContainer,
        borderRadius: BorderRadius.circular(KheyalSpacing.radiusSm),
        border: Border.all(
          color: KheyalColors.error.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: KheyalColors.error,
            size: 20,
          ),
          const SizedBox(width: KheyalSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: KheyalColors.onErrorContainer,
                    fontWeight: FontWeight.w500,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
