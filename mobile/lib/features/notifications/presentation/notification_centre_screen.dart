import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/kheyal_colors.dart';
import '../../../core/theme/kheyal_spacing.dart';
import '../../../core/widgets/kheyal_ambient_background.dart';
import '../../../core/widgets/kheyal_button.dart';
import '../../../core/widgets/kheyal_card.dart';
import '../../../core/widgets/kheyal_error_banner.dart';
import '../../auth/providers/auth_controller.dart';
import '../../dashboard/presentation/home_shell_screen.dart';
import '../../deadlines/data/deadline_model.dart';
import '../../deadlines/presentation/widgets/deadline_edit_sheet.dart';
import '../../deadlines/providers/deadlines_providers.dart';
import '../data/reminder_feed_model.dart';
import '../providers/reminders_providers.dart';

enum _NotificationFilter { all, unread }

/// Stitch `16 — Notification Centre` (`6ab67fedbef048c08cb8c678daf09261`)
/// — Milestone M3.3 live in-app Notification Centre.
///
/// Displays sent reminders from `GET /reminders`, marks reminders opened via
/// `PATCH /reminders/:id/open`, groups chronologically into `Today`,
/// `Yesterday`, and `Earlier` in local time, and opens the associated deadline
/// in [DeadlineEditSheet] using the existing `DeadlineRepository.getById`.
class NotificationCentreScreen extends ConsumerStatefulWidget {
  const NotificationCentreScreen({
    super.key,
    this.nowOverride,
  });

  /// Optional deterministic clock for widget testing.
  final DateTime? nowOverride;

  @override
  ConsumerState<NotificationCentreScreen> createState() =>
      _NotificationCentreScreenState();
}

class _NotificationCentreScreenState
    extends ConsumerState<NotificationCentreScreen> {
  _NotificationFilter _filter = _NotificationFilter.all;
  String? _openingReminderId;

  static String _errorMessageFrom(Object error) {
    if (error is ApiException) return error.message;
    return 'Unable to load notifications. Please try again.';
  }

  Future<void> _handleRefresh() async {
    final err = await ref.read(remindersFeedProvider.notifier).refresh();
    if (!mounted || err == null) return;

    // Only show SnackBar when cached data remained visible on screen.
    if (ref.read(remindersFeedProvider).hasValue) {
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger?.hideCurrentSnackBar();
      messenger?.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: KheyalColors.error,
          content: Text(err),
        ),
      );
    }
  }

  Future<void> _handleOpenNotification(ReminderFeedItem item) async {
    if (_openingReminderId != null) return;
    final expectedUserId = ref.read(authControllerProvider).user?.id;
    if (expectedUserId == null) return;

    setState(() => _openingReminderId = item.id);

    try {
      // Start both requests with eager error attachment on getById so a fast
      // deadline-fetch failure cannot emit an unhandled async error while
      // markOpened is still pending (M33-L-02).
      final openFuture = item.isUnread
          ? ref.read(remindersFeedProvider.notifier).markOpened(item.id)
          : Future<String?>.value(null);

      final deadlineResultFuture = ref
          .read(deadlineRepositoryProvider)
          .getById(item.deadlineId)
          .then<({DeadlineModel? deadline, Object? error})>(
            (value) => (deadline: value, error: null),
            onError: (Object err, StackTrace _) => (deadline: null, error: err),
          );

      final openError = await openFuture;
      final deadlineResult = await deadlineResultFuture;
      if (deadlineResult.error != null) {
        throw deadlineResult.error!;
      }
      final deadline = deadlineResult.deadline!;

      if (!mounted) return;
      if (ref.read(authControllerProvider).user?.id != expectedUserId) return;

      if (openError != null) {
        final messenger = ScaffoldMessenger.maybeOf(context);
        messenger?.hideCurrentSnackBar();
        messenger?.showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: KheyalColors.error,
            content: Text(openError),
          ),
        );
      }

      // Stop the card loading spinner before opening the modal sheet so it does
      // not animate continuously behind the sheet.
      setState(() => _openingReminderId = null);

      final result = await DeadlineEditSheet.show(
        context,
        deadline: deadline,
      );
      if (!mounted) return;
      if (ref.read(authControllerProvider).user?.id != expectedUserId) return;

      if (result != null && result.outcome != DeadlineEditOutcome.unchanged) {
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
        await ref.read(remindersFeedProvider.notifier).refresh();
      }
    } on ApiException catch (err) {
      if (!mounted) return;
      if (ref.read(authControllerProvider).user?.id != expectedUserId) return;

      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger?.hideCurrentSnackBar();
      final message = err.statusCode == 404
          ? 'This deadline is no longer available.'
          : err.message;
      messenger?.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor:
              err.statusCode == 404 ? null : KheyalColors.error,
          content: Text(message),
        ),
      );
      if (err.statusCode == 404) {
        await ref.read(remindersFeedProvider.notifier).refresh();
      }
    } catch (_) {
      if (!mounted) return;
      if (ref.read(authControllerProvider).user?.id != expectedUserId) return;

      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger?.hideCurrentSnackBar();
      messenger?.showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: KheyalColors.error,
          content: Text('Unable to open this deadline. Please try again.'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _openingReminderId = null);
      }
    }
  }

  void _handleBack() {
    final router = GoRouter.maybeOf(context);
    if (router != null && router.canPop()) {
      router.pop();
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  void _handleOpenSettings() {
    ref.read(homeShellTabProvider.notifier).select(2);
    _handleBack();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final feedAsync = ref.watch(remindersFeedProvider);
    final unreadCount = feedAsync.asData?.value.unreadCount ?? 0;

    return Scaffold(
      body: KheyalAmbientBackground(
        child: SafeArea(
          child: Column(
            children: [
              // Frosted top app bar matching Stitch 16
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: KheyalSpacing.sm + 4,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: KheyalColors.surface.withValues(alpha: 0.88),
                  border: Border(
                    bottom: BorderSide(
                      color: KheyalColors.outlineVariant.withValues(alpha: 0.25),
                      width: 1,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    IconButton(
                      key: const ValueKey('notifications_back_button'),
                      tooltip: 'Back',
                      onPressed: _handleBack,
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      icon: const Icon(
                        Icons.arrow_back_ios_new_rounded,
                        size: 20,
                        color: KheyalColors.onSurface,
                      ),
                    ),
                    const SizedBox(width: KheyalSpacing.xs),
                    Expanded(
                      child: Text(
                        'Notification Centre',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleLarge?.copyWith(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: KheyalColors.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  color: KheyalColors.primary,
                  onRefresh: _handleRefresh,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(
                      KheyalSpacing.screenMargin,
                      KheyalSpacing.md,
                      KheyalSpacing.screenMargin,
                      32,
                    ),
                    children: [
                      // Action Bar: unread summary & Settings shortcut
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              unreadCount == 0
                                  ? 'All caught up'
                                  : '$unreadCount unread ${unreadCount == 1 ? 'update' : 'updates'}',
                              key: const ValueKey('notifications_unread_summary'),
                              style: textTheme.labelMedium?.copyWith(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: KheyalColors.onSurfaceVariant,
                              ),
                            ),
                          ),
                          Semantics(
                            button: true,
                            label: 'Notification settings',
                            child: Container(
                              decoration: const BoxDecoration(
                                color: KheyalColors.surfaceLow,
                                shape: BoxShape.circle,
                              ),
                              child: IconButton(
                                key: const ValueKey('notifications_settings_button'),
                                tooltip: 'Notification settings',
                                onPressed: _handleOpenSettings,
                                constraints: const BoxConstraints(
                                  minWidth: 48,
                                  minHeight: 48,
                                ),
                                icon: const Icon(
                                  Icons.settings_outlined,
                                  size: 20,
                                  color: KheyalColors.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: KheyalSpacing.sm + 4),

                      // Filter Pills: All & Unread (N) — per confirmed M3.3 scope
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _FilterPill(
                              key: const ValueKey('notifications_filter_all'),
                              label: 'All',
                              selected: _filter == _NotificationFilter.all,
                              onTap: () => setState(
                                () => _filter = _NotificationFilter.all,
                              ),
                            ),
                            const SizedBox(width: KheyalSpacing.sm),
                            _FilterPill(
                              key: const ValueKey('notifications_filter_unread'),
                              label: 'Unread ($unreadCount)',
                              selected: _filter == _NotificationFilter.unread,
                              onTap: () => setState(
                                () => _filter = _NotificationFilter.unread,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: KheyalSpacing.md),

                      // Feed Content
                      feedAsync.when(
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
                              Text('Loading notifications...'),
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
                                key: const ValueKey('notifications_retry_button'),
                                label: 'Retry',
                                onPressed: _handleRefresh,
                              ),
                            ],
                          ),
                        ),
                        data: (feed) {
                          final visibleItems =
                              _filter == _NotificationFilter.unread
                                  ? feed.reminders
                                      .where((r) => r.isUnread)
                                      .toList()
                                  : feed.reminders;

                          if (visibleItems.isEmpty) {
                            return _EmptyNotificationsCard(
                              isUnreadFilter:
                                  _filter == _NotificationFilter.unread,
                            );
                          }

                          final groups = groupRemindersByDate(
                            visibleItems,
                            now: widget.nowOverride,
                          );

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final entry in groups.entries) ...[
                                Padding(
                                  padding: const EdgeInsets.only(
                                    left: KheyalSpacing.xs,
                                    bottom: KheyalSpacing.sm,
                                  ),
                                  child: Text(
                                    entry.key.label,
                                    key: ValueKey(
                                      'notifications_group_${entry.key.name}',
                                    ),
                                    style: textTheme.labelLarge?.copyWith(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w500,
                                      color: KheyalColors.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                                for (final item in entry.value) ...[
                                  _NotificationCard(
                                    item: item,
                                    isOpening: _openingReminderId == item.id,
                                    nowOverride: widget.nowOverride,
                                    onTap: () => _handleOpenNotification(item),
                                  ),
                                  const SizedBox(height: KheyalSpacing.sm),
                                ],
                                const SizedBox(height: KheyalSpacing.md),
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
          ),
        ),
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Material(
      color: selected ? KheyalColors.primary : KheyalColors.surfaceLow,
      borderRadius: BorderRadius.circular(KheyalSpacing.radiusFull),
      elevation: selected ? 1 : 0,
      shadowColor: KheyalColors.primary.withValues(alpha: 0.25),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(KheyalSpacing.radiusFull),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: KheyalSpacing.md,
              vertical: KheyalSpacing.sm,
            ),
            child: Center(
              child: Text(
                label,
                style: textTheme.labelLarge?.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: selected
                      ? KheyalColors.onPrimary
                      : KheyalColors.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({
    required this.item,
    required this.isOpening,
    required this.nowOverride,
    required this.onTap,
  });

  final ReminderFeedItem item;
  final bool isOpening;
  final DateTime? nowOverride;
  final VoidCallback onTap;

  static IconData _iconForKind(String kind) {
    switch (kind) {
      case '6h':
        return Icons.assignment_late_rounded;
      case 'morning_of':
        return Icons.today_rounded;
      case '24h':
        return Icons.schedule_rounded;
      case 'night_before':
        return Icons.nights_stay_rounded;
      case '48h':
      default:
        return Icons.event_note_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final isUnread = item.isUnread;
    final timestampLabel = formatReminderTimestamp(
      item.displayTimestamp,
      now: nowOverride,
    );

    return Container(
      key: ValueKey('notification_card_${item.id}'),
      decoration: BoxDecoration(
        color: isUnread
            ? KheyalColors.surfaceLowest.withValues(alpha: 0.92)
            : KheyalColors.surfaceLow.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(KheyalSpacing.radiusMd),
        boxShadow: isUnread
            ? [
                BoxShadow(
                  color: KheyalColors.onSurface.withValues(alpha: 0.05),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(KheyalSpacing.radiusMd),
        child: InkWell(
          onTap: isOpening ? null : onTap,
          borderRadius: BorderRadius.circular(KheyalSpacing.radiusMd),
          child: Padding(
            padding: const EdgeInsets.all(KheyalSpacing.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: isUnread
                        ? KheyalColors.primaryFixed
                        : KheyalColors.surfaceHigh,
                    borderRadius: BorderRadius.circular(KheyalSpacing.radiusMd),
                  ),
                  child: Icon(
                    _iconForKind(item.kind),
                    size: 20,
                    color: isUnread
                        ? KheyalColors.primary
                        : KheyalColors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: KheyalSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              item.title,
                              style: textTheme.titleMedium?.copyWith(
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                                height: 20 / 16,
                                color: KheyalColors.onSurface,
                              ),
                            ),
                          ),
                          if (isUnread) ...[
                            const SizedBox(width: KheyalSpacing.sm),
                            Semantics(
                              label: 'Unread',
                              child: Container(
                                key: ValueKey('notification_unread_dot_${item.id}'),
                                width: 10,
                                height: 10,
                                margin: const EdgeInsets.only(top: 5),
                                decoration: const BoxDecoration(
                                  color: KheyalColors.primary,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: KheyalSpacing.xs),
                      Text(
                        item.body,
                        style: textTheme.bodyMedium?.copyWith(
                          fontSize: 14,
                          height: 20 / 14,
                          color: KheyalColors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: KheyalSpacing.sm),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              timestampLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.bodySmall?.copyWith(
                                fontSize: 12,
                                color: KheyalColors.outline,
                              ),
                            ),
                          ),
                          const SizedBox(width: KheyalSpacing.sm),
                          FilledButton(
                            key: ValueKey('notification_view_task_${item.id}'),
                            onPressed: isOpening ? null : onTap,
                            style: FilledButton.styleFrom(
                              backgroundColor: isUnread
                                  ? KheyalColors.primary
                                  : KheyalColors.surfaceHigh,
                              foregroundColor: isUnread
                                  ? KheyalColors.onPrimary
                                  : KheyalColors.onSurfaceVariant,
                              elevation: 0,
                              minimumSize: const Size(48, 36),
                              tapTargetSize: MaterialTapTargetSize.padded,
                              padding: const EdgeInsets.symmetric(
                                horizontal: KheyalSpacing.md,
                                vertical: 6,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  KheyalSpacing.radiusFull,
                                ),
                              ),
                            ),
                            child: isOpening
                                ? SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: isUnread
                                          ? KheyalColors.onPrimary
                                          : KheyalColors.primary,
                                    ),
                                  )
                                : Text(
                                    'View Task',
                                    style: textTheme.labelMedium?.copyWith(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                      color: isUnread
                                          ? KheyalColors.onPrimary
                                          : KheyalColors.onSurfaceVariant,
                                    ),
                                  ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyNotificationsCard extends StatelessWidget {
  const _EmptyNotificationsCard({required this.isUnreadFilter});

  final bool isUnreadFilter;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      key: const ValueKey('notifications_empty_state'),
      padding: const EdgeInsets.symmetric(
        horizontal: KheyalSpacing.lg,
        vertical: KheyalSpacing.xl,
      ),
      decoration: BoxDecoration(
        color: KheyalColors.surfaceLow.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(KheyalSpacing.radiusMd),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: KheyalColors.primaryFixed.withValues(alpha: 0.55),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.notifications_paused_rounded,
              size: 32,
              color: KheyalColors.primary,
            ),
          ),
          const SizedBox(height: KheyalSpacing.md),
          Text(
            'All caught up!',
            style: textTheme.titleLarge?.copyWith(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: KheyalColors.onSurface,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: KheyalSpacing.xs),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 260),
            child: Text(
              isUnreadFilter
                  ? 'No unread reminders right now. Check All to review earlier updates.'
                  : 'Your deadline reminders will appear here as they are delivered.',
              style: textTheme.bodyMedium?.copyWith(
                fontSize: 14,
                color: KheyalColors.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}
