import 'package:flutter_test/flutter_test.dart';
import 'package:kheyal_mobile/core/utils/date_format_utils.dart';

void main() {
  group('KheyalDateUtils (day-first formatting & agenda buckets)', () {
    test('formats explicit due date and date-only EOD in day-first format', () {
      final localDate = DateTime(2026, 10, 25, 17, 0);

      expect(KheyalDateUtils.formatDueDate(null), 'No due date');
      expect(
        KheyalDateUtils.formatDueDate(localDate, hasDueTime: true),
        '25 Oct, 5:00 PM',
      );
      expect(
        KheyalDateUtils.formatDueDate(localDate, hasDueTime: false),
        '25 Oct · End of day',
      );
      expect(KheyalDateUtils.formatNumericDate(localDate), '25/10/2026');
    });

    test('formats relative countdown for upcoming, overdue, and undated tasks', () {
      final now = DateTime.utc(2026, 10, 20, 12, 0);

      expect(KheyalDateUtils.formatRelativeCountdown(null, now: now), 'Undated');
      expect(
        KheyalDateUtils.formatRelativeCountdown(
          now.add(const Duration(hours: 5, minutes: 30)),
          now: now,
        ),
        'Due in 5h 30m',
      );
      expect(
        KheyalDateUtils.formatRelativeCountdown(
          now.add(const Duration(days: 3)),
          now: now,
        ),
        'Due in 3 days',
      );
      expect(
        KheyalDateUtils.formatRelativeCountdown(
          now.subtract(const Duration(hours: 4)),
          now: now,
        ),
        'Overdue by 4h',
      );
    });

    test('buckets deadlines into Today, Tomorrow, This Week, Later, and Undated', () {
      final now = DateTime(2026, 10, 20, 10, 0);

      expect(KheyalDateUtils.agendaBucket(null, now: now), 'Undated');
      expect(
        KheyalDateUtils.agendaBucket(DateTime(2026, 10, 19, 18, 0), now: now),
        'Earlier',
      );
      expect(
        KheyalDateUtils.agendaBucket(DateTime(2026, 10, 20, 20, 0), now: now),
        'Today',
      );
      expect(
        KheyalDateUtils.agendaBucket(DateTime(2026, 10, 21, 9, 0), now: now),
        'Tomorrow',
      );
      expect(
        KheyalDateUtils.agendaBucket(DateTime(2026, 10, 25, 17, 0), now: now),
        'This Week',
      );
      expect(
        KheyalDateUtils.agendaBucket(DateTime(2026, 11, 5, 17, 0), now: now),
        'Later',
      );
    });

    test('PD-L-01: formatStartBy distinguishes missing due date, missing effort, both missing, and valid timestamp', () {
      final startTime = DateTime(2026, 10, 25, 12, 0);

      // 1. Valid start-by (exact & approximate)
      expect(
        KheyalDateUtils.formatStartBy(startTime, hasDueDate: true, hasEffort: true),
        '25 Oct, 12:00 PM',
      );
      expect(
        KheyalDateUtils.formatStartBy(
          startTime,
          isApproximate: true,
          hasDueDate: true,
          hasEffort: true,
        ),
        '~25 Oct, 12:00 PM (approx.)',
      );

      // 2. Missing due date only (task has effort)
      expect(
        KheyalDateUtils.formatStartBy(null, hasDueDate: false, hasEffort: true),
        'Add due date to suggest start time',
      );

      // 3. Missing effort only (task has due date)
      expect(
        KheyalDateUtils.formatStartBy(null, hasDueDate: true, hasEffort: false),
        'Add effort to suggest start time',
      );

      // 4. Both due date and effort missing
      expect(
        KheyalDateUtils.formatStartBy(null, hasDueDate: false, hasEffort: false),
        'Add due date and effort to suggest start time',
      );
    });
  });
}
