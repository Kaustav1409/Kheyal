import 'package:flutter/foundation.dart';

/// Date bucket for Notification Centre chronological grouping (Stitch Screen 16).
enum ReminderDateGroup {
  today('Today'),
  yesterday('Yesterday'),
  earlier('Earlier');

  const ReminderDateGroup(this.label);
  final String label;
}

/// Nested deadline summary returned inside each `GET /reminders` feed item.
@immutable
class ReminderDeadlineSummary {
  const ReminderDeadlineSummary({
    required this.id,
    required this.title,
    required this.subject,
    required this.dueAt,
    required this.hasDueTime,
    required this.status,
  });

  final String id;
  final String title;
  final String? subject;
  final DateTime? dueAt;
  final bool hasDueTime;
  final String status;

  bool get isCompleted => status == 'completed';

  factory ReminderDeadlineSummary.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Invalid deadline summary in reminder payload.');
    }
    final map = Map<String, Object?>.from(raw);
    final id = map['id'];
    final title = map['title'];
    if (id is! String || id.isEmpty || title is! String) {
      throw const FormatException('Missing required deadline fields in reminder.');
    }

    final rawSubject = map['subject'];
    final subject = rawSubject is String && rawSubject.trim().isNotEmpty
        ? rawSubject.trim()
        : null;

    final rawDueAt = map['dueAt'];
    DateTime? dueAt;
    if (rawDueAt is String && rawDueAt.isNotEmpty) {
      dueAt = DateTime.parse(rawDueAt);
    }

    final hasDueTime = map['hasDueTime'] is bool ? map['hasDueTime']! as bool : true;
    final status = map['status'] is String ? map['status']! as String : 'active';

    return ReminderDeadlineSummary(
      id: id,
      title: title,
      subject: subject,
      dueAt: dueAt,
      hasDueTime: hasDueTime,
      status: status,
    );
  }
}

/// Single sent reminder item returned by `GET /reminders`.
@immutable
class ReminderFeedItem {
  const ReminderFeedItem({
    required this.id,
    required this.deadlineId,
    required this.kind,
    required this.status,
    required this.sendAt,
    required this.sentAt,
    required this.openedAt,
    required this.title,
    required this.body,
    required this.deadline,
  });

  final String id;
  final String deadlineId;
  final String kind;
  final String status;
  final DateTime sendAt;
  final DateTime? sentAt;
  final DateTime? openedAt;
  final String title;
  final String body;
  final ReminderDeadlineSummary deadline;

  bool get isUnread => openedAt == null;

  /// Effective timestamp displayed and used for local-day grouping.
  DateTime get displayTimestamp => (sentAt ?? sendAt).toLocal();

  ReminderFeedItem copyWith({
    DateTime? openedAt,
    bool clearOpenedAt = false,
  }) {
    return ReminderFeedItem(
      id: id,
      deadlineId: deadlineId,
      kind: kind,
      status: status,
      sendAt: sendAt,
      sentAt: sentAt,
      openedAt: clearOpenedAt ? null : (openedAt ?? this.openedAt),
      title: title,
      body: body,
      deadline: deadline,
    );
  }

  factory ReminderFeedItem.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Invalid reminder feed item.');
    }
    final map = Map<String, Object?>.from(raw);
    final id = map['id'];
    final deadlineId = map['deadlineId'];
    final kind = map['kind'];
    final status = map['status'];
    final rawSendAt = map['sendAt'];
    final title = map['title'];
    final body = map['body'];

    if (id is! String ||
        id.isEmpty ||
        deadlineId is! String ||
        deadlineId.isEmpty ||
        kind is! String ||
        status is! String ||
        rawSendAt is! String ||
        title is! String ||
        body is! String) {
      throw const FormatException('Missing required fields in reminder item.');
    }

    final sendAt = DateTime.parse(rawSendAt);

    final rawSentAt = map['sentAt'];
    DateTime? sentAt;
    if (rawSentAt is String && rawSentAt.isNotEmpty) {
      sentAt = DateTime.parse(rawSentAt);
    }

    final rawOpenedAt = map['openedAt'];
    DateTime? openedAt;
    if (rawOpenedAt is String && rawOpenedAt.isNotEmpty) {
      openedAt = DateTime.parse(rawOpenedAt);
    }

    final deadline = ReminderDeadlineSummary.fromJson(map['deadline']);

    return ReminderFeedItem(
      id: id,
      deadlineId: deadlineId,
      kind: kind,
      status: status,
      sendAt: sendAt,
      sentAt: sentAt,
      openedAt: openedAt,
      title: title,
      body: body,
      deadline: deadline,
    );
  }
}

/// Complete response from `GET /reminders`.
@immutable
class RemindersFeedResponse {
  const RemindersFeedResponse({
    required this.reminders,
    required this.unreadCount,
  });

  static const RemindersFeedResponse empty = RemindersFeedResponse(
    reminders: <ReminderFeedItem>[],
    unreadCount: 0,
  );

  final List<ReminderFeedItem> reminders;
  final int unreadCount;

  RemindersFeedResponse copyWith({
    List<ReminderFeedItem>? reminders,
    int? unreadCount,
  }) {
    return RemindersFeedResponse(
      reminders: reminders ?? this.reminders,
      unreadCount: unreadCount ?? this.unreadCount,
    );
  }

  factory RemindersFeedResponse.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Invalid reminders feed response.');
    }
    final map = Map<String, Object?>.from(raw);
    final rawList = map['reminders'];
    final rawUnread = map['unreadCount'];
    if (rawList is! List || rawUnread is! num) {
      throw const FormatException('Unexpected reminders feed structure.');
    }

    final reminders = rawList.map(ReminderFeedItem.fromJson).toList();
    final unreadCount = rawUnread.toInt().clamp(0, 1 << 30);

    return RemindersFeedResponse(
      reminders: reminders,
      unreadCount: unreadCount,
    );
  }
}

/// Groups reminders into `Today`, `Yesterday`, and `Earlier` using local calendar days
/// while preserving the backend's reverse-chronological ordering.
Map<ReminderDateGroup, List<ReminderFeedItem>> groupRemindersByDate(
  List<ReminderFeedItem> items, {
  DateTime? now,
}) {
  final localNow = (now ?? DateTime.now()).toLocal();
  final todayStart = DateTime(localNow.year, localNow.month, localNow.day);
  final yesterdayStart = todayStart.subtract(const Duration(days: 1));

  final grouped = <ReminderDateGroup, List<ReminderFeedItem>>{
    ReminderDateGroup.today: <ReminderFeedItem>[],
    ReminderDateGroup.yesterday: <ReminderFeedItem>[],
    ReminderDateGroup.earlier: <ReminderFeedItem>[],
  };

  for (final item in items) {
    final ts = item.displayTimestamp;
    final day = DateTime(ts.year, ts.month, ts.day);
    if (!day.isBefore(todayStart)) {
      grouped[ReminderDateGroup.today]!.add(item);
    } else if (!day.isBefore(yesterdayStart)) {
      grouped[ReminderDateGroup.yesterday]!.add(item);
    } else {
      grouped[ReminderDateGroup.earlier]!.add(item);
    }
  }

  grouped.removeWhere((_, list) => list.isEmpty);
  return grouped;
}

const List<String> _shortMonths = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String _format12hTime(DateTime local) {
  final period = local.hour >= 12 ? 'PM' : 'AM';
  final hour12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final minute = local.minute.toString().padLeft(2, '0');
  return '$hour12:$minute $period';
}

/// Formats a reminder timestamp in local time matching Stitch Screen 16
/// (`15m ago`, `2h ago`, `Yesterday, 6:40 PM`, `18 Mar`).
String formatReminderTimestamp(
  DateTime timestamp, {
  DateTime? now,
}) {
  final localTs = timestamp.toLocal();
  final localNow = (now ?? DateTime.now()).toLocal();
  final todayStart = DateTime(localNow.year, localNow.month, localNow.day);
  final yesterdayStart = todayStart.subtract(const Duration(days: 1));
  final itemDay = DateTime(localTs.year, localTs.month, localTs.day);

  if (!itemDay.isBefore(todayStart)) {
    final diff = localNow.difference(localTs);
    if (diff.inSeconds < 60) {
      return 'Just now';
    }
    if (diff.inMinutes < 60) {
      return '${diff.inMinutes}m ago';
    }
    final hours = diff.inHours;
    if (hours < 24) {
      return '${hours}h ago';
    }
    return _format12hTime(localTs);
  }

  if (!itemDay.isBefore(yesterdayStart)) {
    return 'Yesterday, ${_format12hTime(localTs)}';
  }

  final month = _shortMonths[localTs.month - 1];
  if (localTs.year == localNow.year) {
    return '${localTs.day} $month';
  }
  return '${localTs.day} $month ${localTs.year}';
}
