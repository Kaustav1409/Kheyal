import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/router/route_paths.dart';
import '../../../core/theme/kheyal_colors.dart';
import '../../../core/theme/kheyal_spacing.dart';
import '../../../core/widgets/kheyal_ambient_background.dart';
import '../../../core/widgets/kheyal_button.dart';
import '../../../core/widgets/kheyal_card.dart';
import '../../../core/widgets/kheyal_error_banner.dart';
import '../../auth/providers/auth_controller.dart';
import '../../deadlines/data/deadline_model.dart';
import '../../deadlines/presentation/study_planner_screen.dart';
import '../../deadlines/providers/deadlines_providers.dart';
import 'widgets/daily_progress_header.dart';
import 'widgets/deadline_list_tile.dart';
import 'widgets/hero_task_card.dart';
import 'widgets/overdue_alert_banner.dart';

/// Stitch `06. Home Dashboard (Refined)` (`f941abf93a364bdfade637329ec35b62`)
/// — Milestone M2.2 Live Home Dashboard inside the Authenticated Shell.
///
/// Displays live ranked deadlines from `GET /deadlines/next`, daily progress
/// against completed tasks, an Overdue Alert Banner, and 5-second Undo on
/// completion. Study Planner (Tab 2) arrives in Stage M2.4; Profile & Settings
/// preferences (Tab 3) arrive in Milestone M3.
class HomeShellScreen extends ConsumerStatefulWidget {
  const HomeShellScreen({super.key});

  @override
  ConsumerState<HomeShellScreen> createState() => _HomeShellScreenState();
}

class _HomeShellScreenState extends ConsumerState<HomeShellScreen> {
  int _selectedIndex = 0;

  Future<void> _handleComplete(RankedDeadlineModel item) =>
      _handleCompleteById(item.deadline.id, item.deadline.title);

  Future<void> _handleCompleteById(String deadlineId, String title) async {
    final err = await ref
        .read(rankedDeadlinesProvider.notifier)
        .completeDeadline(deadlineId);
    if (!mounted) return;

    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();

    if (err != null) {
      messenger?.showSnackBar(
        SnackBar(
          content: Text(err),
          backgroundColor: KheyalColors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    messenger?.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 5),
        behavior: SnackBarBehavior.floating,
        content: Text('Completed "$title"'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () {
            _handleUndo(deadlineId);
          },
        ),
      ),
    );
  }

  Future<void> _handleRestoreFromPlanner(DeadlineModel deadline) async {
    final err = await ref
        .read(rankedDeadlinesProvider.notifier)
        .undoCompleteDeadline(deadline.id);
    if (!mounted) return;

    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();

    if (err != null) {
      messenger?.showSnackBar(
        SnackBar(
          content: Text(err),
          backgroundColor: KheyalColors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    messenger?.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text('Restored "${deadline.title}" to active'),
      ),
    );
  }

  Future<void> _handleUndo(String deadlineId) async {
    final err = await ref
        .read(rankedDeadlinesProvider.notifier)
        .undoCompleteDeadline(deadlineId);
    if (!mounted || err == null) return;

    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(
      SnackBar(
        content: Text(err),
        backgroundColor: KheyalColors.error,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _handleRefresh() async {
    ref.invalidate(
      deadlinesListProvider(const DeadlineListFilter(status: 'completed')),
    );
    await ref.read(rankedDeadlinesProvider.notifier).refresh();
  }

  void _openSmartCapture() {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push(RoutePaths.capture);
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final user = authState.user;
    final isLoggingOut = authState.isSubmitting;

    return Scaffold(
      body: KheyalAmbientBackground(
        child: SafeArea(
          child: IndexedStack(
            index: _selectedIndex,
            children: [
              _HomeDashboardTab(
                firstName: user?.firstName,
                isLoggingOut: isLoggingOut,
                onLogout: () =>
                    ref.read(authControllerProvider.notifier).logout(),
                onRefresh: _handleRefresh,
                onComplete: _handleComplete,
                onOpenPlannerOverdue: () {
                  ref
                      .read(plannerTabProvider.notifier)
                      .select(PlannerTab.overdue);
                  setState(() => _selectedIndex = 1);
                },
                onOpenPlannerUpcoming: () {
                  ref
                      .read(plannerTabProvider.notifier)
                      .select(PlannerTab.upcoming);
                  setState(() => _selectedIndex = 1);
                },
                onOpenCapture: _openSmartCapture,
              ),
              StudyPlannerScreen(
                onOpenCapture: _openSmartCapture,
                onCompleteDeadline: (deadline) =>
                    _handleCompleteById(deadline.id, deadline.title),
                onRestoreDeadline: _handleRestoreFromPlanner,
              ),
              _UpcomingSettingsTab(
                email: user?.email ?? 'Signed-in student',
                timezone: user?.timezone ?? 'Asia/Kolkata',
                isLoggingOut: isLoggingOut,
                onLogout: () =>
                    ref.read(authControllerProvider.notifier).logout(),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: KheyalColors.surfaceLowest.withValues(alpha: 0.96),
          border: Border(
            top: BorderSide(
              color: KheyalColors.outlineVariant.withValues(alpha: 0.28),
              width: 1,
            ),
          ),
        ),
        child: NavigationBar(
          height: 68,
          elevation: 0,
          surfaceTintColor: Colors.transparent,
          selectedIndex: _selectedIndex,
          backgroundColor: Colors.transparent,
          indicatorColor: KheyalColors.primaryFixed,
          onDestinationSelected: (index) {
            setState(() => _selectedIndex = index);
          },
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded, color: KheyalColors.primary),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.event_note_outlined),
              selectedIcon:
                  Icon(Icons.event_note_rounded, color: KheyalColors.primary),
              label: 'Planner',
            ),
            NavigationDestination(
              icon: Icon(Icons.tune_outlined),
              selectedIcon: Icon(Icons.tune_rounded, color: KheyalColors.primary),
              label: 'Settings',
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeDashboardTab extends ConsumerWidget {
  const _HomeDashboardTab({
    required this.firstName,
    required this.isLoggingOut,
    required this.onLogout,
    required this.onRefresh,
    required this.onComplete,
    required this.onOpenPlannerOverdue,
    required this.onOpenPlannerUpcoming,
    required this.onOpenCapture,
  });

  final String? firstName;
  final bool isLoggingOut;
  final VoidCallback onLogout;
  final Future<void> Function() onRefresh;
  final ValueChanged<RankedDeadlineModel> onComplete;
  final VoidCallback onOpenPlannerOverdue;
  final VoidCallback onOpenPlannerUpcoming;
  final VoidCallback onOpenCapture;

  static String _greetingForHour(int hour) {
    if (hour >= 5 && hour < 12) return 'Good morning';
    if (hour >= 12 && hour < 17) return 'Good afternoon';
    if (hour >= 17 && hour < 21) return 'Good evening';
    return 'Good night';
  }

  static String _errorMessageFrom(Object error) {
    if (error is ApiException) return error.message;
    return 'Unable to load your deadlines. Please try again.';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final rankedAsync = ref.watch(rankedDeadlinesProvider);
    final completedAsync = ref.watch(
      deadlinesListProvider(const DeadlineListFilter(status: 'completed')),
    );
    final completedList = completedAsync.asData?.value;
    final hasCompletedError = completedAsync.hasError && completedList == null;
    final isLoadingCompleted =
        completedAsync.isLoading && completedList == null;
    final baseCompletedCount = completedList?.length ?? 0;
    final greeting = _greetingForHour(DateTime.now().hour);

    return Column(
      children: [
        // Frosted top app bar matching Stitch 06
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: KheyalSpacing.screenMargin,
            vertical: 10,
          ),
          decoration: BoxDecoration(
            color: KheyalColors.surfaceLowest.withValues(alpha: 0.84),
            border: Border(
              bottom: BorderSide(
                color: KheyalColors.outlineVariant.withValues(alpha: 0.22),
                width: 1,
              ),
            ),
          ),
          child: Row(
            children: [
              ClipOval(
                child: Image.asset(
                  'assets/images/kheyal_logo_circle.png',
                  width: 34,
                  height: 34,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(width: KheyalSpacing.sm + 2),
              Expanded(
                child: Text(
                  'Home',
                  style: textTheme.titleLarge?.copyWith(
                    color: KheyalColors.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              FilledButton.icon(
                key: const ValueKey('home_add_task_fab'),
                onPressed: onOpenCapture,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(48, 40),
                  padding: const EdgeInsets.symmetric(
                    horizontal: KheyalSpacing.md,
                  ),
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
              const SizedBox(width: KheyalSpacing.sm),
              Container(
                decoration: BoxDecoration(
                  color: KheyalColors.surfaceLowest,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: KheyalColors.outlineVariant.withValues(alpha: 0.45),
                  ),
                ),
                child: IconButton(
                  tooltip: 'Log Out',
                  constraints: const BoxConstraints(
                    minWidth: 40,
                    minHeight: 40,
                  ),
                  onPressed: isLoggingOut ? null : onLogout,
                  icon: const Icon(
                    Icons.logout_rounded,
                    size: 19,
                    color: KheyalColors.primary,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            color: KheyalColors.primary,
            onRefresh: onRefresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                KheyalSpacing.screenMargin,
                KheyalSpacing.md + 2,
                KheyalSpacing.screenMargin,
                32,
              ),
              children: [
                // Editorial DM Serif Display greeting matching Stitch 06 (first name only, no email)
                Text(
                  firstName != null ? '$greeting, $firstName.' : '$greeting.',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.headlineMedium?.copyWith(
                    fontSize: 28,
                    height: 34 / 28,
                    color: KheyalColors.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Ready to make today count?',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall?.copyWith(
                    color: KheyalColors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: KheyalSpacing.lg),
          rankedAsync.when(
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
                  Text('Loading your deadlines...'),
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
                    onPressed: onRefresh,
                  ),
                ],
              ),
            ),
            data: (data) {
              final ranked = data.rankedDeadlines;
              final effectiveCompletedCount =
                  baseCompletedCount + data.optimisticCompletedDelta;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DailyProgressHeader(
                    completedCount: effectiveCompletedCount,
                    remainingCount: ranked.length,
                    isLoadingCompleted: isLoadingCompleted,
                    hasCompletedError: hasCompletedError,
                    onRetryCompleted: () => ref.invalidate(
                      deadlinesListProvider(
                        const DeadlineListFilter(status: 'completed'),
                      ),
                    ),
                  ),
                  if (data.overdueCount > 0) ...[
                    const SizedBox(height: KheyalSpacing.md),
                    OverdueAlertBanner(
                      overdueCount: data.overdueCount,
                      onTap: onOpenPlannerOverdue,
                    ),
                  ],
                  const SizedBox(height: KheyalSpacing.lg),
                  if (ranked.isEmpty)
                    _EmptyDashboardCard(
                      hasCompletedTasks:
                          !hasCompletedError && effectiveCompletedCount > 0,
                      onAddTask: onOpenCapture,
                    )
                  else ...[
                    HeroTaskCard(
                      item: ranked.first,
                      onComplete: () => onComplete(ranked.first),
                    ),
                    if (ranked.length > 1) ...[
                      const SizedBox(height: KheyalSpacing.lg),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Upcoming Tasks',
                              style: textTheme.titleLarge?.copyWith(
                                color: KheyalColors.onSurface,
                              ),
                            ),
                          ),
                          TextButton(
                            key: const ValueKey('home_view_all_button'),
                            onPressed: onOpenPlannerUpcoming,
                            style: TextButton.styleFrom(
                              foregroundColor: KheyalColors.primary,
                              minimumSize: const Size(48, 44),
                              padding: const EdgeInsets.symmetric(
                                horizontal: KheyalSpacing.sm,
                              ),
                            ),
                            child: Text(
                              'View All',
                              style: textTheme.labelLarge?.copyWith(
                                color: KheyalColors.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: KheyalSpacing.sm + 4),
                      for (final item in ranked.skip(1)) ...[
                        DeadlineListTile(
                          item: item,
                          onComplete: () => onComplete(item),
                        ),
                        const SizedBox(height: KheyalSpacing.sm + 2),
                      ],
                    ],
                  ],
                ],
              );
            },
          ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _EmptyDashboardCard extends StatelessWidget {
  const _EmptyDashboardCard({
    required this.hasCompletedTasks,
    required this.onAddTask,
  });

  final bool hasCompletedTasks;
  final VoidCallback onAddTask;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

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
            child: Icon(
              hasCompletedTasks
                  ? Icons.task_alt_rounded
                  : Icons.event_available_rounded,
              color: KheyalColors.primary,
              size: 28,
            ),
          ),
          const SizedBox(height: KheyalSpacing.md),
          Text(
            hasCompletedTasks ? 'All caught up!' : 'No active deadlines yet',
            style: textTheme.headlineSmall?.copyWith(
              color: KheyalColors.onSurface,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: KheyalSpacing.xs + 2),
          Text(
            hasCompletedTasks
                ? 'Every tracked deadline is completed. Pull down anytime to refresh.'
                : 'Your ranked "Do This Next" tasks will appear here once you add deadlines.',
            style: textTheme.bodyMedium?.copyWith(
              color: KheyalColors.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: KheyalSpacing.md),
          KheyalButton(
            key: const ValueKey('empty_add_task_button'),
            label: hasCompletedTasks ? 'Add another deadline' : 'Add a deadline',
            onPressed: onAddTask,
          ),
        ],
      ),
    );
  }
}

class _UpcomingSettingsTab extends StatelessWidget {
  const _UpcomingSettingsTab({
    required this.email,
    required this.timezone,
    required this.isLoggingOut,
    required this.onLogout,
  });

  final String email;
  final String timezone;
  final bool isLoggingOut;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return SingleChildScrollView(
      padding: KheyalSpacing.screenPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: KheyalSpacing.md),
          KheyalCard(
            padding: const EdgeInsets.all(KheyalSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _MilestonePill(label: 'Upcoming — Milestone M3'),
                const SizedBox(height: KheyalSpacing.md),
                Text(
                  'Profile & Settings',
                  style: textTheme.headlineMedium?.copyWith(
                    color: KheyalColors.onSurface,
                  ),
                ),
                const SizedBox(height: KheyalSpacing.sm),
                Text(
                  'Display name, push notification toggles, quiet hours (hold until 07:00), and start-by buffer preferences will be implemented in Milestone M3.',
                  style: textTheme.bodyMedium?.copyWith(
                    color: KheyalColors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: KheyalSpacing.md),
                Text(
                  'Account: $email',
                  style: textTheme.bodySmall?.copyWith(
                    color: KheyalColors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: KheyalSpacing.xs),
                Text(
                  'Timezone: $timezone',
                  style: textTheme.bodySmall?.copyWith(
                    color: KheyalColors.secondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: KheyalSpacing.lg),
          KheyalButton(
            label: 'Log Out',
            variant: KheyalButtonVariant.secondary,
            isLoading: isLoggingOut,
            onPressed: onLogout,
          ),
        ],
      ),
    );
  }
}

class _MilestonePill extends StatelessWidget {
  const _MilestonePill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: KheyalSpacing.sm + 2,
        vertical: KheyalSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: KheyalColors.primaryFixed,
        borderRadius: BorderRadius.circular(KheyalSpacing.radiusSm),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: KheyalColors.primary,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}
