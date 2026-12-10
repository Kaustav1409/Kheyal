import 'package:flutter/material.dart';
import '../../../../core/theme/kheyal_colors.dart';
import '../../../../core/theme/kheyal_spacing.dart';
import '../../../../core/widgets/kheyal_card.dart';

/// Compact Academic Blue task progress card for `06. Home Dashboard (Refined)`.
///
/// Calculates progress from completed tasks plus remaining active tasks,
/// handles loading and retryable error states for completed-task fetches
/// without silently defaulting failures to zero, and preserves empty and
/// all-completed states.
class DailyProgressHeader extends StatelessWidget {
  const DailyProgressHeader({
    super.key,
    required this.completedCount,
    required this.remainingCount,
    this.isLoadingCompleted = false,
    this.hasCompletedError = false,
    this.onRetryCompleted,
  });

  final int completedCount;
  final int remainingCount;
  final bool isLoadingCompleted;
  final bool hasCompletedError;
  final VoidCallback? onRetryCompleted;

  int get totalCount => completedCount + remainingCount;

  double get progress =>
      totalCount == 0 ? 0.0 : (completedCount / totalCount).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    if (hasCompletedError) {
      return KheyalCard(
        padding: const EdgeInsets.all(KheyalSpacing.md),
        child: Row(
          children: [
            const Icon(
              Icons.error_outline_rounded,
              color: KheyalColors.error,
              size: 20,
            ),
            const SizedBox(width: KheyalSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Task Progress',
                    style: textTheme.titleMedium?.copyWith(
                      color: KheyalColors.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Unable to load completed tasks.',
                    style: textTheme.bodySmall?.copyWith(
                      color: KheyalColors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (onRetryCompleted != null)
              TextButton(
                onPressed: onRetryCompleted,
                child: const Text('Retry'),
              ),
          ],
        ),
      );
    }

    if (isLoadingCompleted) {
      return KheyalCard(
        padding: const EdgeInsets.all(KheyalSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Task Progress',
              style: textTheme.titleMedium?.copyWith(
                color: KheyalColors.onSurface,
              ),
            ),
            const SizedBox(height: KheyalSpacing.xs),
            Text(
              'Updating progress...',
              style: textTheme.bodySmall?.copyWith(
                color: KheyalColors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: KheyalSpacing.sm + 2),
            ClipRRect(
              borderRadius: BorderRadius.circular(KheyalSpacing.radiusFull),
              child: const LinearProgressIndicator(
                minHeight: 7,
                backgroundColor: KheyalColors.surfaceDefault,
                valueColor: AlwaysStoppedAnimation<Color>(
                  KheyalColors.primaryContainer,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final percent = (progress * 100).round();

    final String headline;
    final String summary;
    if (totalCount == 0) {
      headline = 'Ready to plan';
      summary = '0 of 0 tasks completed';
    } else if (remainingCount == 0) {
      headline = 'All caught up!';
      summary = '$completedCount of $totalCount tasks completed';
    } else {
      headline = 'Task Progress';
      summary =
          '$completedCount of $totalCount completed · $remainingCount remaining';
    }

    return KheyalCard(
      padding: const EdgeInsets.all(KheyalSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  headline,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleMedium?.copyWith(
                    color: KheyalColors.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: KheyalSpacing.sm),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: KheyalSpacing.sm,
                  vertical: KheyalSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: KheyalColors.primaryFixed,
                  borderRadius: BorderRadius.circular(KheyalSpacing.radiusSm),
                ),
                child: Text(
                  '$percent%',
                  style: textTheme.labelSmall?.copyWith(
                    color: KheyalColors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: KheyalSpacing.xs),
          Text(
            summary,
            style: textTheme.bodySmall?.copyWith(
              color: KheyalColors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: KheyalSpacing.sm + 2),
          ClipRRect(
            borderRadius: BorderRadius.circular(KheyalSpacing.radiusFull),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 7,
              backgroundColor: KheyalColors.surfaceDefault,
              valueColor: const AlwaysStoppedAnimation<Color>(
                KheyalColors.primaryContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
