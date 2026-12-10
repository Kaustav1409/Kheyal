import 'package:flutter/material.dart';
import '../../../../core/theme/kheyal_colors.dart';
import '../../../../core/theme/kheyal_spacing.dart';
import '../../../../core/utils/date_format_utils.dart';
import '../../../../core/widgets/kheyal_card.dart';
import '../../../deadlines/data/deadline_model.dart';

/// Shared compact deadline card for Home "Up Next" and Study Planner rows.
///
/// Safely renders dated, date-only, overdue, and undated tasks (nullable
/// `slackHours` and `dueAt`) without overflowing on narrow 320px viewports.
class DeadlineListTile extends StatelessWidget {
  const DeadlineListTile({
    super.key,
    required this.item,
    required this.onComplete,
  });

  final RankedDeadlineModel item;
  final VoidCallback onComplete;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final deadline = item.deadline;
    final dueLabel = KheyalDateUtils.formatDueDate(
      deadline.dueAt,
      hasDueTime: deadline.hasDueTime,
    );
    final countdown = KheyalDateUtils.formatRelativeCountdown(deadline.dueAt);

    return KheyalCard(
      padding: const EdgeInsets.symmetric(
        horizontal: KheyalSpacing.md,
        vertical: KheyalSpacing.sm + 4,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            button: true,
            label: 'Complete ${deadline.title}',
            child: IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              tooltip: 'Mark complete',
              icon: Icon(
                Icons.radio_button_unchecked_rounded,
                color: item.isOverdue
                    ? KheyalColors.error
                    : KheyalColors.primaryContainer,
              ),
              onPressed: onComplete,
            ),
          ),
          const SizedBox(width: KheyalSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        deadline.title,
                        style: textTheme.titleMedium?.copyWith(
                          color: KheyalColors.onSurface,
                        ),
                      ),
                    ),
                    const SizedBox(width: KheyalSpacing.xs),
                    _RankBadge(
                      rank: item.urgencyRank,
                      isOverdue: item.isOverdue,
                    ),
                  ],
                ),
                const SizedBox(height: KheyalSpacing.xs),
                Wrap(
                  spacing: KheyalSpacing.sm,
                  runSpacing: KheyalSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (deadline.subject != null &&
                        deadline.subject!.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: KheyalSpacing.sm,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: KheyalColors.primaryFixed,
                          borderRadius:
                              BorderRadius.circular(KheyalSpacing.radiusSm),
                        ),
                        child: Text(
                          deadline.subject!,
                          style: textTheme.labelSmall?.copyWith(
                            color: KheyalColors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    Text(
                      '$dueLabel · $countdown',
                      style: textTheme.bodySmall?.copyWith(
                        color: item.isOverdue
                            ? KheyalColors.error
                            : KheyalColors.onSurfaceVariant,
                        fontWeight:
                            item.isOverdue ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
                if (item.reason.isNotEmpty) ...[
                  const SizedBox(height: KheyalSpacing.xs),
                  Text(
                    item.reason,
                    style: textTheme.bodySmall?.copyWith(
                      color: KheyalColors.secondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RankBadge extends StatelessWidget {
  const _RankBadge({
    required this.rank,
    required this.isOverdue,
  });

  final int rank;
  final bool isOverdue;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: KheyalSpacing.sm,
        vertical: 2,
      ),
      decoration: BoxDecoration(
        color: isOverdue
            ? KheyalColors.errorContainer
            : KheyalColors.surfaceLow,
        borderRadius: BorderRadius.circular(KheyalSpacing.radiusSm),
      ),
      child: Text(
        '#$rank',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: isOverdue
                  ? KheyalColors.onErrorContainer
                  : KheyalColors.primary,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}
