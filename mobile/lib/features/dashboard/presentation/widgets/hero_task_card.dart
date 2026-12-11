import 'package:flutter/material.dart';
import '../../../../core/theme/kheyal_colors.dart';
import '../../../../core/theme/kheyal_spacing.dart';
import '../../../../core/utils/date_format_utils.dart';
import '../../../../core/widgets/kheyal_button.dart';
import '../../../../core/widgets/kheyal_card.dart';
import '../../../deadlines/data/deadline_model.dart';

/// Academic Blue focal "DO THIS NEXT" hero card matching Stitch
/// `06. Home Dashboard (Refined)` (`f941abf93a364bdfade637329ec35b62`).
///
/// Uses the frosted white `#FFFFFF/80` surface with uppercase `DO THIS NEXT`
/// label, soft status pill (`• Overdue` / `• High Priority` / `• Up Next`),
/// explainable urgency reason, recessed `#EFF4FB` schedule metadata block,
/// and `#00426B` one-tap completion CTA.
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

    final isUrgent = item.isOverdue ||
        (item.slackHours != null && item.slackHours! <= 12);
    final statusLabel = item.isOverdue
        ? 'Overdue'
        : isUrgent
            ? 'High Priority'
            : 'Up Next';
    final statusBg =
        isUrgent ? KheyalColors.errorContainer : KheyalColors.primaryFixed;
    final statusFg =
        isUrgent ? KheyalColors.onErrorContainer : KheyalColors.primary;
    final statusDot = isUrgent ? KheyalColors.error : KheyalColors.primary;
    final hasSubject =
        deadline.subject != null && deadline.subject!.trim().isNotEmpty;

    return KheyalCard(
      padding: const EdgeInsets.all(KheyalSpacing.lg - 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'DO THIS NEXT',
                  style: textTheme.labelSmall?.copyWith(
                    color: KheyalColors.primary,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                  ),
                ),
              ),
              const SizedBox(width: KheyalSpacing.sm),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: KheyalSpacing.sm + 2,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(KheyalSpacing.radiusFull),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: statusDot,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      statusLabel,
                      style: textTheme.labelSmall?.copyWith(
                        color: statusFg,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (hasSubject) ...[
            const SizedBox(height: KheyalSpacing.sm),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: KheyalSpacing.sm + 2,
                vertical: 3,
              ),
              decoration: BoxDecoration(
                color: KheyalColors.primaryFixed.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(KheyalSpacing.radiusFull),
              ),
              child: Text(
                deadline.subject!.trim(),
                style: textTheme.labelSmall?.copyWith(
                  color: KheyalColors.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
          const SizedBox(height: KheyalSpacing.sm + 2),
          Text(
            deadline.title,
            style: textTheme.headlineSmall?.copyWith(
              color: KheyalColors.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (item.reason.isNotEmpty) ...[
            const SizedBox(height: KheyalSpacing.xs + 2),
            Text(
              item.reason,
              style: textTheme.bodyMedium?.copyWith(
                color: KheyalColors.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: KheyalSpacing.md),
          Container(
            padding: const EdgeInsets.all(KheyalSpacing.sm + 4),
            decoration: BoxDecoration(
              color: KheyalColors.surfaceLow,
              borderRadius: BorderRadius.circular(KheyalSpacing.radiusMd),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _HeroMetaRow(
                  icon: Icons.schedule_rounded,
                  label: '$dueLabel · $countdown',
                  emphasizeError: item.isOverdue,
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
                  backgroundColor: KheyalColors.primary,
                  foregroundColor: KheyalColors.onPrimary,
                  minimumSize: const Size(double.infinity, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(KheyalSpacing.radiusMd),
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
    this.emphasizeError = false,
  });

  final IconData icon;
  final String label;
  final bool emphasizeError;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          icon,
          size: 16,
          color: emphasizeError ? KheyalColors.error : KheyalColors.primary,
        ),
        const SizedBox(width: KheyalSpacing.sm),
        Expanded(
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: emphasizeError
                      ? KheyalColors.error
                      : KheyalColors.onSurface,
                  fontWeight: emphasizeError ? FontWeight.w600 : FontWeight.w400,
                ),
          ),
        ),
      ],
    );
  }
}
