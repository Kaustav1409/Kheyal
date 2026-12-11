import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/kheyal_colors.dart';
import '../../../core/theme/kheyal_spacing.dart';
import '../../../core/utils/date_format_utils.dart';
import '../../../core/widgets/kheyal_button.dart';
import '../../../core/widgets/kheyal_card.dart';
import '../../../core/widgets/kheyal_error_banner.dart';
import '../data/deadline_model.dart';
import '../providers/deadlines_providers.dart';
import 'widgets/deadline_edit_sheet.dart';

/// Stitch Screen `13 — Study Planner` (`96e036c5fd5d4e0c90b32649c6ae71c5`).
///
/// Renders `Upcoming` (day/week grouped agenda), `Overdue`, and `Completed`
/// views backed by `GET /deadlines`, dynamic subject filter chips, tap-to-edit
/// [DeadlineEditSheet] (`PATCH` / `DELETE`), and unified completion/restore
/// delegated to [HomeShellScreen] so 5-second Undo remains consistent across
/// Home and Planner.
class StudyPlannerScreen extends ConsumerStatefulWidget {
  const StudyPlannerScreen({
    super.key,
    required this.onOpenCapture,
    required this.onCompleteDeadline,
    required this.onRestoreDeadline,
  });

  final VoidCallback onOpenCapture;
  final Future<void> Function(DeadlineModel deadline) onCompleteDeadline;
  final Future<void> Function(DeadlineModel deadline) onRestoreDeadline;

  /// Pure day/week agenda grouping helper for deterministic testing.
  static Map<String, List<DeadlineModel>> groupUpcomingByAgenda(
    List<DeadlineModel> deadlines, {
    DateTime? now,
  }) {
    const orderedBuckets = ['Today', 'Tomorrow', 'This Week', 'Later', 'Undated'];
    final buckets = <String, List<DeadlineModel>>{
      for (final label in orderedBuckets) label: <DeadlineModel>[],
    };

    for (final deadline in deadlines) {
      if (deadline.isOverdue) continue;
      final rawBucket = KheyalDateUtils.agendaBucket(deadline.dueAt, now: now);
      final target = buckets.containsKey(rawBucket) ? rawBucket : 'Today';
      buckets[target]!.add(deadline);
    }

    buckets.removeWhere((_, items) => items.isEmpty);
    return buckets;
  }

  @override
  ConsumerState<StudyPlannerScreen> createState() => _StudyPlannerScreenState();
}

class _StudyPlannerScreenState extends ConsumerState<StudyPlannerScreen> {
  String? _selectedSubject;

  static String _statusForTab(PlannerTab tab) {
    switch (tab) {
      case PlannerTab.upcoming:
        return 'active';
      case PlannerTab.overdue:
        return 'overdue';
      case PlannerTab.completed:
        return 'completed';
    }
  }

  static String _errorMessageFrom(Object error) {
    if (error is ApiException) return error.message;
    return 'Unable to load deadlines. Please try again.';
  }

  Future<void> _handleRefresh(PlannerTab tab) async {
    ref.invalidate(
      deadlinesListProvider(DeadlineListFilter(status: _statusForTab(tab))),
    );
    await ref.read(rankedDeadlinesProvider.notifier).refresh();
  }

  Future<void> _openEditSheet(DeadlineModel deadline) async {
    final result = await DeadlineEditSheet.show(
      context,
      deadline: deadline,
    );
    if (!mounted ||
        result == null ||
        result.outcome == DeadlineEditOutcome.unchanged) {
      return;
    }

    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(
          result.outcome == DeadlineEditOutcome.deleted
              ? 'Deleted "${deadline.title}"'
              : 'Updated "${result.savedTitle ?? deadline.title}"',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final selectedTab = ref.watch(plannerTabProvider);
    final filter = DeadlineListFilter(status: _statusForTab(selectedTab));
    final listAsync = ref.watch(deadlinesListProvider(filter));

    return RefreshIndicator(
      color: KheyalColors.primary,
      onRefresh: () => _handleRefresh(selectedTab),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: KheyalSpacing.screenPadding.copyWith(bottom: 32),
        children: [
          // Header
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Study Planner',
                      style: textTheme.headlineMedium?.copyWith(
                        color: KheyalColors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Make time for what matters.',
                      style: textTheme.bodySmall?.copyWith(
                        color: KheyalColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: KheyalSpacing.sm),
              FilledButton.icon(
                key: const ValueKey('planner_add_task_button'),
                onPressed: widget.onOpenCapture,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  backgroundColor: KheyalColors.primary,
                  foregroundColor: KheyalColors.onPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(
                      KheyalSpacing.radiusFull,
                    ),
                  ),
                ),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add'),
              ),
            ],
          ),

          const SizedBox(height: KheyalSpacing.md),

          // Segmented Status Switcher (Upcoming / Overdue / Completed)
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: KheyalColors.surfaceLow,
              borderRadius: BorderRadius.circular(KheyalSpacing.radiusFull),
            ),
            child: Row(
              children: [
                _PlannerSegmentButton(
                  key: const ValueKey('planner_tab_upcoming'),
                  label: 'Upcoming',
                  isSelected: selectedTab == PlannerTab.upcoming,
                  onTap: () {
                    setState(() => _selectedSubject = null);
                    ref
                        .read(plannerTabProvider.notifier)
                        .select(PlannerTab.upcoming);
                  },
                ),
                _PlannerSegmentButton(
                  key: const ValueKey('planner_tab_overdue'),
                  label: 'Overdue',
                  isSelected: selectedTab == PlannerTab.overdue,
                  onTap: () {
                    setState(() => _selectedSubject = null);
                    ref
                        .read(plannerTabProvider.notifier)
                        .select(PlannerTab.overdue);
                  },
                ),
                _PlannerSegmentButton(
                  key: const ValueKey('planner_tab_completed'),
                  label: 'Completed',
                  isSelected: selectedTab == PlannerTab.completed,
                  onTap: () {
                    setState(() => _selectedSubject = null);
                    ref
                        .read(plannerTabProvider.notifier)
                        .select(PlannerTab.completed);
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: KheyalSpacing.md),

          listAsync.when(
            loading: () => const KheyalCard(
              padding: EdgeInsets.all(KheyalSpacing.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: KheyalColors.primaryContainer,
                    ),
                  ),
                  SizedBox(height: KheyalSpacing.md),
                  Text('Loading your schedule...'),
                ],
              ),
            ),
            error: (err, _) => KheyalCard(
              padding: const EdgeInsets.all(KheyalSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  KheyalErrorBanner(message: _errorMessageFrom(err)),
                  const SizedBox(height: KheyalSpacing.md),
                  KheyalButton(
                    label: 'Retry',
                    onPressed: () => _handleRefresh(selectedTab),
                  ),
                ],
              ),
            ),
            data: (rawDeadlines) {
              final tabItems = selectedTab == PlannerTab.upcoming
                  ? rawDeadlines.where((d) => !d.isOverdue).toList()
                  : rawDeadlines;

              final subjects = tabItems
                  .map((d) => d.subject?.trim())
                  .whereType<String>()
                  .where((s) => s.isNotEmpty)
                  .toSet()
                  .toList()
                ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

              final activeSubject =
                  (_selectedSubject != null && subjects.contains(_selectedSubject))
                      ? _selectedSubject
                      : null;

              final filteredItems = activeSubject == null
                  ? tabItems
                  : tabItems
                      .where((d) => d.subject?.trim() == activeSubject)
                      .toList();

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (subjects.isNotEmpty) ...[
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          ChoiceChip(
                            key: const ValueKey('subject_chip_all'),
                            label: const Text('All'),
                            selected: activeSubject == null,
                            showCheckmark: false,
                            backgroundColor:
                                KheyalColors.surfaceLowest.withValues(alpha: 0.88),
                            selectedColor: KheyalColors.primaryFixed,
                            side: BorderSide(
                              color: activeSubject == null
                                  ? Colors.transparent
                                  : KheyalColors.outlineVariant
                                      .withValues(alpha: 0.28),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                KheyalSpacing.radiusFull,
                              ),
                            ),
                            labelStyle: textTheme.labelMedium?.copyWith(
                              color: activeSubject == null
                                  ? KheyalColors.primary
                                  : KheyalColors.onSurfaceVariant,
                              fontWeight: activeSubject == null
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                            onSelected: (_) =>
                                setState(() => _selectedSubject = null),
                          ),
                          for (final subject in subjects) ...[
                            const SizedBox(width: KheyalSpacing.xs + 2),
                            ChoiceChip(
                              label: Text(subject),
                              selected: activeSubject == subject,
                              showCheckmark: false,
                              backgroundColor: KheyalColors.surfaceLowest
                                  .withValues(alpha: 0.88),
                              selectedColor: KheyalColors.primaryFixed,
                              side: BorderSide(
                                color: activeSubject == subject
                                    ? Colors.transparent
                                    : KheyalColors.outlineVariant
                                        .withValues(alpha: 0.28),
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  KheyalSpacing.radiusFull,
                                ),
                              ),
                              labelStyle: textTheme.labelMedium?.copyWith(
                                color: activeSubject == subject
                                    ? KheyalColors.primary
                                    : KheyalColors.onSurfaceVariant,
                                fontWeight: activeSubject == subject
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                              onSelected: (_) => setState(
                                () => _selectedSubject =
                                    activeSubject == subject ? null : subject,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: KheyalSpacing.md),
                  ],

                  if (filteredItems.isEmpty)
                    _EmptyPlannerCard(
                      tab: selectedTab,
                      hasSubjectFilter: activeSubject != null,
                      onClearFilter: () =>
                          setState(() => _selectedSubject = null),
                      onAddTask: widget.onOpenCapture,
                    )
                  else if (selectedTab == PlannerTab.upcoming)
                    _buildUpcomingAgenda(context, filteredItems)
                  else
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final item in filteredItems) ...[
                          _PlannerDeadlineTile(
                            deadline: item,
                            isCompletedTab:
                                selectedTab == PlannerTab.completed,
                            onTap: () => _openEditSheet(item),
                            onToggleStatus: () =>
                                selectedTab == PlannerTab.completed
                                    ? widget.onRestoreDeadline(item)
                                    : widget.onCompleteDeadline(item),
                          ),
                          const SizedBox(height: KheyalSpacing.sm + 2),
                        ],
                      ],
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildUpcomingAgenda(
    BuildContext context,
    List<DeadlineModel> items,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final grouped = StudyPlannerScreen.groupUpcomingByAgenda(items);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final entry in grouped.entries) ...[
          Padding(
            padding: const EdgeInsets.only(
              top: KheyalSpacing.xs,
              bottom: KheyalSpacing.sm,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    entry.key,
                    style: textTheme.titleMedium?.copyWith(
                      color: KheyalColors.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: KheyalSpacing.sm,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: KheyalColors.surfaceLow,
                    borderRadius: BorderRadius.circular(KheyalSpacing.radiusSm),
                  ),
                  child: Text(
                    '${entry.value.length}',
                    style: textTheme.labelSmall?.copyWith(
                      color: KheyalColors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          for (var i = 0; i < entry.value.length; i++) ...[
            _PlannerDeadlineTile(
              deadline: entry.value[i],
              isCompletedTab: false,
              isHighlighted: entry.key == grouped.keys.first && i == 0,
              onTap: () => _openEditSheet(entry.value[i]),
              onToggleStatus: () => widget.onCompleteDeadline(entry.value[i]),
            ),
            const SizedBox(height: KheyalSpacing.sm + 2),
          ],
          const SizedBox(height: KheyalSpacing.xs),
        ],
      ],
    );
  }
}

class _PlannerSegmentButton extends StatelessWidget {
  const _PlannerSegmentButton({
    super.key,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Expanded(
      child: Material(
        color: isSelected ? KheyalColors.surfaceLowest : Colors.transparent,
        borderRadius: BorderRadius.circular(KheyalSpacing.radiusFull),
        elevation: isSelected ? 1 : 0,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(KheyalSpacing.radiusFull),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Center(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.labelMedium?.copyWith(
                  color: isSelected
                      ? KheyalColors.primary
                      : KheyalColors.onSurfaceVariant,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PlannerDeadlineTile extends StatelessWidget {
  const _PlannerDeadlineTile({
    required this.deadline,
    required this.isCompletedTab,
    this.isHighlighted = false,
    required this.onTap,
    required this.onToggleStatus,
  });

  final DeadlineModel deadline;
  final bool isCompletedTab;
  final bool isHighlighted;
  final VoidCallback onTap;
  final VoidCallback onToggleStatus;

  static String _formatEffort(double hours) {
    if (hours == hours.roundToDouble()) {
      return '${hours.toInt()}h';
    }
    return '${hours.toStringAsFixed(1)}h';
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final hasSubject =
        deadline.subject != null && deadline.subject!.trim().isNotEmpty;

    return KheyalCard(
      padding: EdgeInsets.zero,
      elevated: !isHighlighted,
      color: isHighlighted
          ? KheyalColors.primaryFixed.withValues(alpha: 0.72)
          : null,
      child: InkWell(
        key: ValueKey('planner_tile_${deadline.id}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(KheyalSpacing.radiusLg),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: KheyalSpacing.md,
            vertical: KheyalSpacing.sm + 4,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (hasSubject || deadline.isOverdue || isHighlighted) ...[
                      Wrap(
                        spacing: KheyalSpacing.xs + 2,
                        runSpacing: KheyalSpacing.xs,
                        children: [
                          if (isHighlighted && !isCompletedTab)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: KheyalColors.surfaceLowest,
                                borderRadius: BorderRadius.circular(
                                  KheyalSpacing.radiusFull,
                                ),
                              ),
                              child: Text(
                                'Up next',
                                style: textTheme.labelSmall?.copyWith(
                                  color: KheyalColors.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          if (hasSubject)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: isHighlighted
                                    ? KheyalColors.surfaceLowest
                                        .withValues(alpha: 0.85)
                                    : KheyalColors.primaryFixed,
                                borderRadius: BorderRadius.circular(
                                  KheyalSpacing.radiusFull,
                                ),
                              ),
                              child: Text(
                                deadline.subject!,
                                style: textTheme.labelSmall?.copyWith(
                                  color: KheyalColors.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          if (deadline.isOverdue && !isCompletedTab)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: KheyalColors.errorContainer,
                                borderRadius: BorderRadius.circular(
                                  KheyalSpacing.radiusFull,
                                ),
                              ),
                              child: Text(
                                'Overdue',
                                style: textTheme.labelSmall?.copyWith(
                                  color: KheyalColors.onErrorContainer,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                    ],
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        if (isHighlighted && !isCompletedTab) ...[
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: KheyalColors.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: Text(
                            deadline.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.titleMedium?.copyWith(
                              color: isCompletedTab
                                  ? KheyalColors.onSurfaceVariant
                                  : KheyalColors.onSurface,
                              decoration: isCompletedTab
                                  ? TextDecoration.lineThrough
                                  : null,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      deadline.effortHours != null
                          ? '${KheyalDateUtils.formatDueDate(deadline.dueAt, hasDueTime: deadline.hasDueTime)} · ${_formatEffort(deadline.effortHours!)}'
                          : KheyalDateUtils.formatDueDate(
                              deadline.dueAt,
                              hasDueTime: deadline.hasDueTime,
                            ),
                      style: textTheme.bodySmall?.copyWith(
                        color: deadline.isOverdue && !isCompletedTab
                            ? KheyalColors.error
                            : KheyalColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: KheyalSpacing.xs),
              IconButton(
                key: ValueKey('planner_toggle_${deadline.id}'),
                tooltip:
                    isCompletedTab ? 'Restore to active' : 'Mark complete',
                constraints: const BoxConstraints(
                  minWidth: 48,
                  minHeight: 48,
                ),
                onPressed: onToggleStatus,
                icon: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isCompletedTab
                        ? KheyalColors.primaryFixed
                        : (isHighlighted
                            ? KheyalColors.surfaceLowest
                            : KheyalColors.surfaceLow),
                  ),
                  child: Icon(
                    isCompletedTab
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 20,
                    color: isCompletedTab
                        ? KheyalColors.primary
                        : KheyalColors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyPlannerCard extends StatelessWidget {
  const _EmptyPlannerCard({
    required this.tab,
    required this.hasSubjectFilter,
    required this.onClearFilter,
    required this.onAddTask,
  });

  final PlannerTab tab;
  final bool hasSubjectFilter;
  final VoidCallback onClearFilter;
  final VoidCallback onAddTask;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    String title;
    String subtitle;
    IconData icon;
    if (hasSubjectFilter) {
      title = 'No matching deadlines';
      subtitle = 'Clear the subject filter to see all deadlines in this view.';
      icon = Icons.filter_list_off_rounded;
    } else {
      switch (tab) {
        case PlannerTab.upcoming:
          title = 'No upcoming deadlines';
          subtitle = 'Add a deadline to plan your day and week ahead.';
          icon = Icons.event_available_rounded;
        case PlannerTab.overdue:
          title = 'No overdue deadlines';
          subtitle = 'You are right on schedule. Keep moving forward.';
          icon = Icons.task_alt_rounded;
        case PlannerTab.completed:
          title = 'No completed deadlines yet';
          subtitle = 'Finished tasks will appear here so you can track progress.';
          icon = Icons.history_rounded;
      }
    }

    return KheyalCard(
      padding: const EdgeInsets.all(KheyalSpacing.lg),
      child: Column(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: const BoxDecoration(
              color: KheyalColors.primaryFixed,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: KheyalColors.primary, size: 28),
          ),
          const SizedBox(height: KheyalSpacing.md),
          Text(
            title,
            style: textTheme.headlineSmall?.copyWith(
              color: KheyalColors.onSurface,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: KheyalSpacing.xs + 2),
          Text(
            subtitle,
            style: textTheme.bodyMedium?.copyWith(
              color: KheyalColors.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
          if (hasSubjectFilter) ...[
            const SizedBox(height: KheyalSpacing.md),
            OutlinedButton(
              onPressed: onClearFilter,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(140, 48),
              ),
              child: const Text('Clear filter'),
            ),
          ] else if (tab == PlannerTab.upcoming) ...[
            const SizedBox(height: KheyalSpacing.md),
            KheyalButton(
              label: 'Add a deadline',
              onPressed: onAddTask,
            ),
          ],
        ],
      ),
    );
  }
}
