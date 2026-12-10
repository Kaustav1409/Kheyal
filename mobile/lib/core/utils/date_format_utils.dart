import 'package:intl/intl.dart';

/// Day-first (`en_GB`) local date/time formatting utilities for Kheyal mobile.
///
/// All timestamps are stored as UTC ISO-8601 strings in PostgreSQL and
/// converted to local device time for display.
class KheyalDateUtils {
  KheyalDateUtils._();

  static final DateFormat _dayMonthTimeFormat = DateFormat('d MMM, h:mm a');
  static final DateFormat _dayMonthFormat = DateFormat('d MMM');
  static final DateFormat _shortDateFormat = DateFormat('dd/MM/yyyy');
  static final DateFormat _timeOnlyFormat = DateFormat('h:mm a');

  /// Formats a deadline's due timestamp in day-first local time.
  ///
  /// Returns `'No due date'` when [dueAt] is null, and omits the clock time
  /// when [hasDueTime] is false (date-only 23:59 EOD deadlines).
  static String formatDueDate(DateTime? dueAt, {bool hasDueTime = true}) {
    if (dueAt == null) return 'No due date';
    final local = dueAt.toLocal();
    if (!hasDueTime) {
      return '${_dayMonthFormat.format(local)} · End of day';
    }
    return _dayMonthTimeFormat.format(local);
  }

  /// Formats a numeric day-first date (`dd/MM/yyyy`).
  static String formatNumericDate(DateTime date) {
    return _shortDateFormat.format(date.toLocal());
  }

  /// Formats a suggested start-by timestamp in local time.
  ///
  /// Distinguishes why a suggestion is unavailable (PD-L-01):
  /// - Missing both due date and effort.
  /// - Missing due date only (task has effort).
  /// - Missing effort only (task has due date).
  static String formatStartBy(
    DateTime? suggestedStartBy, {
    bool isApproximate = false,
    bool hasDueDate = true,
    bool hasEffort = false,
  }) {
    if (suggestedStartBy == null) {
      if (!hasDueDate && !hasEffort) {
        return 'Add due date and effort to suggest start time';
      }
      if (!hasDueDate) {
        return 'Add due date to suggest start time';
      }
      return 'Add effort to suggest start time';
    }
    final formatted = _dayMonthTimeFormat.format(suggestedStartBy.toLocal());
    return isApproximate ? '~$formatted (approx.)' : formatted;
  }

  /// Formats a human-readable relative countdown or overdue string.
  static String formatRelativeCountdown(DateTime? dueAt, {DateTime? now}) {
    if (dueAt == null) return 'Undated';
    final current = (now ?? DateTime.now()).toUtc();
    final diff = dueAt.toUtc().difference(current);

    if (diff.isNegative) {
      final overdue = diff.abs();
      if (overdue.inDays >= 1) {
        return 'Overdue by ${overdue.inDays}d ${overdue.inHours % 24}h';
      }
      if (overdue.inHours >= 1) {
        return 'Overdue by ${overdue.inHours}h';
      }
      final mins = overdue.inMinutes.clamp(1, 59);
      return 'Overdue by ${mins}m';
    }

    if (diff.inDays >= 2) {
      return 'Due in ${diff.inDays} days';
    }
    if (diff.inHours >= 1) {
      return 'Due in ${diff.inHours}h ${diff.inMinutes % 60}m';
    }
    final mins = diff.inMinutes.clamp(1, 59);
    return 'Due in ${mins}m';
  }

  /// Formats a clock time (`5:00 PM`) in local time.
  static String formatTimeOnly(DateTime date) {
    return _timeOnlyFormat.format(date.toLocal());
  }

  /// Buckets a deadline into a Study Planner day/week agenda section label.
  static String agendaBucket(DateTime? dueAt, {DateTime? now}) {
    if (dueAt == null) return 'Undated';
    final currentLocal = (now ?? DateTime.now()).toLocal();
    final todayStart =
        DateTime(currentLocal.year, currentLocal.month, currentLocal.day);
    final tomorrowStart = todayStart.add(const Duration(days: 1));
    final dayAfterStart = todayStart.add(const Duration(days: 2));
    final weekEnd = todayStart.add(const Duration(days: 7));

    final dueLocal = dueAt.toLocal();
    if (dueLocal.isBefore(todayStart)) return 'Earlier';
    if (dueLocal.isBefore(tomorrowStart)) return 'Today';
    if (dueLocal.isBefore(dayAfterStart)) return 'Tomorrow';
    if (dueLocal.isBefore(weekEnd)) return 'This Week';
    return 'Later';
  }
}
