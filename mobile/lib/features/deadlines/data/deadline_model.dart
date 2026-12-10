/// Core deadline, ranked intelligence, and NLP parse preview models for Milestone M2.
///
/// Mirrors the verified PostgreSQL `deadlines` table and Express responses:
/// - `effortHours` safely parses both PostgreSQL `NUMERIC` strings (`"3.0"`) and JSON numbers (`3.0`).
/// - `slackHours` is explicitly nullable (`double?`) because undated tasks serialize JS `Infinity` as JSON `null`.
/// - `isOverdue` defaults to `false` when omitted (e.g. `POST /deadlines` response).
double? _parseOptionalDouble(Object? raw, {required String fieldName}) {
  if (raw == null) return null;
  if (raw is num) {
    final val = raw.toDouble();
    return val.isFinite ? val : null;
  }
  if (raw is String) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final parsed = double.tryParse(trimmed);
    if (parsed == null) {
      throw FormatException('Invalid numeric string for $fieldName.');
    }
    return parsed.isFinite ? parsed : null;
  }
  throw FormatException('Invalid type for $fieldName.');
}

DateTime? _parseOptionalDateTime(Object? raw, {required String fieldName}) {
  if (raw == null) return null;
  if (raw is! String) {
    throw FormatException('Invalid date string for $fieldName.');
  }
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) {
    throw FormatException('Unparseable ISO-8601 date for $fieldName.');
  }
  return parsed.toUtc();
}

String _requireString(Map<String, dynamic> map, String key) {
  final val = map[key];
  if (val is! String || val.isEmpty) {
    throw FormatException('Missing or invalid required string "$key".');
  }
  return val;
}

String? _optionalString(Map<String, dynamic> map, String key) {
  final val = map[key];
  if (val == null) return null;
  if (val is! String) {
    throw FormatException('Invalid string for "$key".');
  }
  return val;
}

bool _optionalBool(Map<String, dynamic> map, String key, {bool fallback = false}) {
  final val = map[key];
  if (val == null) return fallback;
  if (val is! bool) {
    throw FormatException('Invalid boolean for "$key".');
  }
  return val;
}

class DeadlineModel {
  const DeadlineModel({
    required this.id,
    required this.title,
    required this.status,
    required this.hasDueTime,
    required this.createdAt,
    required this.updatedAt,
    this.userId,
    this.subject,
    this.dueAt,
    this.effortHours,
    this.completedAt,
    this.isOverdue = false,
  });

  final String id;
  final String? userId;
  final String title;
  final String? subject;
  final DateTime? dueAt;
  final bool hasDueTime;
  final double? effortHours;
  final String status;
  final DateTime? completedAt;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isOverdue;

  bool get isCompleted => status == 'completed';
  bool get hasEffort => effortHours != null && effortHours! > 0;

  factory DeadlineModel.fromJson(Object? json) {
    if (json is! Map<String, dynamic>) {
      throw const FormatException('Expected JSON object for DeadlineModel.');
    }

    final createdAt = _parseOptionalDateTime(json['createdAt'], fieldName: 'createdAt');
    final updatedAt = _parseOptionalDateTime(json['updatedAt'], fieldName: 'updatedAt');
    if (createdAt == null || updatedAt == null) {
      throw const FormatException('Missing required createdAt/updatedAt timestamps.');
    }

    return DeadlineModel(
      id: _requireString(json, 'id'),
      userId: _optionalString(json, 'user_id') ?? _optionalString(json, 'userId'),
      title: _requireString(json, 'title'),
      subject: _optionalString(json, 'subject'),
      dueAt: _parseOptionalDateTime(json['dueAt'], fieldName: 'dueAt'),
      hasDueTime: _optionalBool(json, 'hasDueTime', fallback: true),
      effortHours: _parseOptionalDouble(json['effortHours'], fieldName: 'effortHours'),
      status: _requireString(json, 'status'),
      completedAt: _parseOptionalDateTime(json['completedAt'], fieldName: 'completedAt'),
      createdAt: createdAt,
      updatedAt: updatedAt,
      isOverdue: _optionalBool(json, 'isOverdue', fallback: false),
    );
  }

  DeadlineModel copyWith({
    String? title,
    String? subject,
    DateTime? dueAt,
    bool? hasDueTime,
    double? effortHours,
    String? status,
    DateTime? completedAt,
    bool clearCompletedAt = false,
    bool? isOverdue,
  }) {
    return DeadlineModel(
      id: id,
      userId: userId,
      title: title ?? this.title,
      subject: subject ?? this.subject,
      dueAt: dueAt ?? this.dueAt,
      hasDueTime: hasDueTime ?? this.hasDueTime,
      effortHours: effortHours ?? this.effortHours,
      status: status ?? this.status,
      completedAt: clearCompletedAt ? null : (completedAt ?? this.completedAt),
      createdAt: createdAt,
      updatedAt: updatedAt,
      isOverdue: isOverdue ?? this.isOverdue,
    );
  }
}

class RankedDeadlineModel {
  const RankedDeadlineModel({
    required this.deadline,
    required this.isOverdue,
    required this.slackHours,
    required this.suggestedStartBy,
    required this.isStartByApproximate,
    required this.reason,
    required this.hasEffort,
    required this.urgencyRank,
  });

  final DeadlineModel deadline;
  final bool isOverdue;

  /// Nullable because undated deadlines serialize backend `Infinity` as JSON `null`.
  final double? slackHours;
  final DateTime? suggestedStartBy;
  final bool isStartByApproximate;
  final String reason;
  final bool hasEffort;
  final int urgencyRank;

  factory RankedDeadlineModel.fromJson(Object? json) {
    if (json is! Map<String, dynamic>) {
      throw const FormatException('Expected JSON object for RankedDeadlineModel.');
    }

    final deadline = DeadlineModel.fromJson(json);
    final rawRank = json['urgencyRank'];
    if (rawRank is! int) {
      throw const FormatException('Missing or invalid integer "urgencyRank".');
    }

    return RankedDeadlineModel(
      deadline: deadline,
      isOverdue: _optionalBool(json, 'isOverdue', fallback: deadline.isOverdue),
      slackHours: _parseOptionalDouble(json['slackHours'], fieldName: 'slackHours'),
      suggestedStartBy: _parseOptionalDateTime(
        json['suggestedStartBy'],
        fieldName: 'suggestedStartBy',
      ),
      isStartByApproximate: _optionalBool(json, 'isStartByApproximate', fallback: false),
      reason: _optionalString(json, 'reason') ?? '',
      hasEffort: _optionalBool(json, 'hasEffort', fallback: deadline.hasEffort),
      urgencyRank: rawRank,
    );
  }
}

class RankedNextResponse {
  const RankedNextResponse({
    required this.rankedDeadlines,
    required this.overdueCount,
    this.optimisticCompletedDelta = 0,
  });

  final List<RankedDeadlineModel> rankedDeadlines;
  final int overdueCount;

  /// Number of tasks currently mid-flight in optimistic completion so UI
  /// progress totals stay stable until `deadlinesListProvider(completed)` refreshes.
  final int optimisticCompletedDelta;

  factory RankedNextResponse.fromJson(Object? json) {
    if (json is! Map<String, dynamic>) {
      throw const FormatException('Expected JSON object for RankedNextResponse.');
    }

    final rawList = json['rankedDeadlines'];
    final rawOverdue = json['overdueCount'];
    if (rawList is! List || rawOverdue is! int) {
      throw const FormatException('Invalid rankedDeadlines/overdueCount payload.');
    }

    return RankedNextResponse(
      rankedDeadlines: rawList.map(RankedDeadlineModel.fromJson).toList(),
      overdueCount: rawOverdue,
    );
  }
}

class ParsedDeadlinePreview {
  const ParsedDeadlinePreview({
    required this.title,
    required this.hasDueTime,
    required this.warnings,
    this.subject,
    this.dueAt,
    this.effortHours,
  });

  final String title;
  final String? subject;
  final DateTime? dueAt;
  final bool hasDueTime;
  final double? effortHours;
  final List<String> warnings;

  factory ParsedDeadlinePreview.fromJson(Object? json) {
    if (json is! Map<String, dynamic>) {
      throw const FormatException('Expected JSON object for ParsedDeadlinePreview.');
    }

    final rawTitle = json['title'];
    if (rawTitle is! String) {
      throw const FormatException('Missing or invalid string "title" in preview.');
    }

    final rawWarnings = json['warnings'];
    final warnings = <String>[];
    if (rawWarnings is List) {
      for (final item in rawWarnings) {
        if (item is String && item.trim().isNotEmpty) {
          warnings.add(item);
        }
      }
    }

    return ParsedDeadlinePreview(
      title: rawTitle,
      subject: _optionalString(json, 'subject'),
      dueAt: _parseOptionalDateTime(json['dueAt'], fieldName: 'dueAt'),
      hasDueTime: _optionalBool(json, 'hasDueTime', fallback: false),
      effortHours: _parseOptionalDouble(json['effortHours'], fieldName: 'effortHours'),
      warnings: warnings,
    );
  }
}

class CreateDeadlineResult {
  const CreateDeadlineResult({
    required this.deadline,
    required this.remindersScheduled,
  });

  final DeadlineModel deadline;
  final int remindersScheduled;
}
