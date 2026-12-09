import 'package:flutter_test/flutter_test.dart';
import 'package:kheyal_mobile/features/deadlines/data/deadline_model.dart';

void main() {
  group('DeadlineModel & RankedDeadlineModel (M2.1)', () {
    test('parses effortHours safely from both PostgreSQL numeric string and JSON number', () {
      final fromString = DeadlineModel.fromJson({
        'id': 'd-1',
        'user_id': 'u-1',
        'title': 'DBMS Lab Report',
        'subject': 'DBMS',
        'dueAt': '2026-10-25T11:30:00.000Z',
        'hasDueTime': true,
        'effortHours': '3.5',
        'status': 'active',
        'completedAt': null,
        'createdAt': '2026-10-20T08:00:00.000Z',
        'updatedAt': '2026-10-20T08:00:00.000Z',
      });

      expect(fromString.effortHours, 3.5);
      expect(fromString.userId, 'u-1');
      expect(fromString.isOverdue, isFalse);

      final fromNumber = DeadlineModel.fromJson({
        'id': 'd-2',
        'title': 'OS Assignment',
        'hasDueTime': true,
        'effortHours': 4,
        'status': 'active',
        'createdAt': '2026-10-20T08:00:00.000Z',
        'updatedAt': '2026-10-20T08:00:00.000Z',
        'isOverdue': true,
      });

      expect(fromNumber.effortHours, 4.0);
      expect(fromNumber.isOverdue, isTrue);
    });

    test('handles nullable slackHours cleanly for undated tasks (backend Infinity -> JSON null)', () {
      final response = RankedNextResponse.fromJson({
        'overdueCount': 0,
        'rankedDeadlines': [
          {
            'id': 'd-undated',
            'user_id': 'u-1',
            'title': 'Meet with faculty advisor',
            'subject': null,
            'dueAt': null,
            'hasDueTime': false,
            'effortHours': null,
            'status': 'active',
            'completedAt': null,
            'createdAt': '2026-10-20T08:00:00.000Z',
            'updatedAt': '2026-10-20T08:00:00.000Z',
            'isOverdue': false,
            'slackHours': null,
            'suggestedStartBy': null,
            'isStartByApproximate': false,
            'reason': 'Undated task',
            'hasEffort': false,
            'urgencyRank': 1,
          },
        ],
      });

      expect(response.overdueCount, 0);
      expect(response.rankedDeadlines, hasLength(1));
      final item = response.rankedDeadlines.first;
      expect(item.slackHours, isNull);
      expect(item.suggestedStartBy, isNull);
      expect(item.hasEffort, isFalse);
      expect(item.urgencyRank, 1);
    });

    test('parses ParsedDeadlinePreview with English warnings and numeric effort', () {
      final preview = ParsedDeadlinePreview.fromJson({
        'title': 'ML project report',
        'subject': 'ML',
        'dueAt': '2026-10-25T18:29:00.000Z',
        'hasDueTime': false,
        'effortHours': 2.5,
        'warnings': [
          'No time specified — defaulted to end of day (11:59 PM).',
        ],
      });

      expect(preview.title, 'ML project report');
      expect(preview.subject, 'ML');
      expect(preview.hasDueTime, isFalse);
      expect(preview.effortHours, 2.5);
      expect(preview.warnings, hasLength(1));
    });

    test('throws FormatException on malformed or non-object JSON payloads', () {
      expect(() => DeadlineModel.fromJson('<html>502</html>'), throwsFormatException);
      expect(() => DeadlineModel.fromJson({'id': 'd-1'}), throwsFormatException);
      expect(
        () => RankedNextResponse.fromJson({'rankedDeadlines': 'bad', 'overdueCount': 0}),
        throwsFormatException,
      );
      expect(
        () => ParsedDeadlinePreview.fromJson({'title': 123}),
        throwsFormatException,
      );
    });
  });
}
