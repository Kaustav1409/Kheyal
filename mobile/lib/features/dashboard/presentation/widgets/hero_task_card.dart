import 'package:flutter/material.dart';
import '../../../../core/theme/kheyal_colors.dart';
import '../../../../core/theme/kheyal_spacing.dart';
import '../../../../core/utils/date_format_utils.dart';
import '../../../../core/widgets/kheyal_button.dart';
import '../../../deadlines/data/deadline_model.dart';

/// Academic Blue focal "Do This Next" hero card for `06. Home Dashboard (Refined)`.
///
/// Surfaces the #1 ranked deadline from `GET /deadlines/next` with its
/// explainable urgency reason, day-first due countdown, suggested start-by time,
/// missing-effort hint, and one-tap completion CTA.
class HeroTaskCard extends StatelessWidget {
  const HeroTaskCard({
    super.key,
    required this.item,
    required this.onComplete,
    this.isCompleting = false,
  });

  final RankedDeadlineModel item;
  final VoidCallback onComplete;
  final bool isCompleting;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final deadline = item.deadline;
    final dueLabel = KheyalDateUtils.formatDueDate(
      deadline.dueAt,
      hasDueTime: deadline.hasDueTime,
    );
    final countdown = KheyalDateUtils.formatRelativeCountdown(deadline.dueAt);
    final startByLabel = KheyalDateUtils.formatStartBy(
      item.suggestedStartBy,
      isApproximate: item.isStartByApproximate,
      hasDueDate: deadline.dueAt != null,
      hasEffort: item.hasEffort,
    );

    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            KheyalColors.primary,
            KheyalColors.primaryContainer,
          ],
        ),
        borderRadius: BorderRadius.circular(KheyalSpacing.radiusMd),
        boxShadow: [
          BoxShadow(
            color: KheyalColors.primary.withValues(alpha: 0.18),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      padding: const EdgeInsets.all(KheyalSpacing.lg - 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: KheyalSpacing.sm,
            runSpacing: KheyalSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: KheyalSpacing.sm + 2,
                  vertical: KheyalSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: item.isOverdue
                      ? KheyalColors.errorContainer
                      : KheyalColors.onPrimary.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(KheyalSpacing.radiusSm),
                ),
                child: Text(
                  item.isOverdue ? 'OVERDUE · #1 NEXT' : 'DO THIS NEXT',
                  style: textTheme.labelSmall?.copyWith(
                    color: item.isOverdue
                        ? KheyalColors.onErrorContainer
                        : KheyalColors.onPrimary,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
              if (deadline.subject != null && deadline.subject!.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: KheyalSpacing.sm,
                    vertical: KheyalSpacing.xs,
                  ),
                  decoration: BoxDecoration(
                    color: KheyalColors.onPrimary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(KheyalSpacing.radiusSm),
                  ),
                  child: Text(
                    deadline.subject!,
                    style: textTheme.labelSmall?.copyWith(
                      color: KheyalColors.primaryFixed,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: KheyalSpacing.sm + 4),
          Text(
            deadline.title,
            style: textTheme.headlineSmall?.copyWith(
              color: KheyalColors.onPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (item.reason.isNotEmpty) ...[
            const SizedBox(height: KheyalSpacing.xs + 2),
            Text(
              item.reason,
              style: textTheme.bodyMedium?.copyWith(
                color: KheyalColors.primaryFixed,
              ),
            ),
          ],
          const SizedBox(height: KheyalSpacing.md),
          Container(
            padding: const EdgeInsets.all(KheyalSpacing.sm + 4),
            decoration: BoxDecoration(
              color: KheyalColors.onPrimary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(KheyalSpacing.radiusSm),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _HeroMetaRow(
                  icon: Icons.schedule_rounded,
                  label: '$dueLabel · $countdown',
                ),
                const SizedBox(height: KheyalSpacing.xs + 2),
                _HeroMetaRow(
                  icon: Icons.play_arrow_rounded,
                  label: 'Suggested start-by: $startByLabel',
                ),
                if (deadline.effortHours != null) ...[
                  const SizedBox(height: KheyalSpacing.xs + 2),
                  _HeroMetaRow(
                    icon: Icons.hourglass_bottom_rounded,
                    label:
                        'Estimated effort: ${_formatEffort(deadline.effortHours!)}',
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: KheyalSpacing.md),
          Theme(
            data: Theme.of(context).copyWith(
              filledButtonTheme: FilledButtonThemeData(
                style: FilledButton.styleFrom(
                  backgroundColor: KheyalColors.surfaceLowest,
                  foregroundColor: KheyalColors.primary,
                  minimumSize: const Size(double.infinity, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(KheyalSpacing.radiusSm),
                  ),
                ),
              ),
            ),
            child: KheyalButton(
              label: 'Mark Complete',
              isLoading: isCompleting,
              leading: const Icon(Icons.check_circle_outline_rounded, size: 18),
              onPressed: onComplete,
            ),
          ),
        ],
      ),
    );
  }

  static String _formatEffort(double hours) {
    return hours == hours.roundToDouble()
        ? '${hours.round()}h'
        : '${hours.toStringAsFixed(1)}h';
  }
}

class _HeroMetaRow extends StatelessWidget {
  const _HeroMetaRow({
    required this.icon,
    required this.label,
  });

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: KheyalColors.primaryFixed),
        const SizedBox(width: KheyalSpacing.sm),
        Expanded(
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: KheyalColors.onPrimary,
                ),
          ),
        ),
      ],
    );
  }
}
