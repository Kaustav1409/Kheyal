import 'package:flutter/material.dart';

/// User profile and planning preferences returned by `GET` / `PATCH /me/preferences`.
class UserPreferencesModel {
  const UserPreferencesModel({
    required this.email,
    required this.timezone,
    required this.startByBufferHours,
    required this.quietHoursStart,
    required this.quietHoursEnd,
    required this.onboardingCompleted,
    this.displayName,
  });

  final String? displayName;
  final String email;
  final String timezone;
  final double startByBufferHours;
  final String quietHoursStart; // 24-hour HH:MM
  final String quietHoursEnd; // 24-hour HH:MM
  final bool onboardingCompleted;

  bool get isQuietHoursEnabled => quietHoursStart != quietHoursEnd;

  String get initials {
    final source = (displayName != null && displayName!.trim().isNotEmpty)
        ? displayName!.trim()
        : email.trim();
    if (source.isEmpty) return 'K';
    final parts = source.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.length >= 2) {
      return '${parts.first[0]}${parts[1][0]}'.toUpperCase();
    }
    return parts.first[0].toUpperCase();
  }

  static double _parseBuffer(Object? raw) {
    if (raw is num) return raw.toDouble();
    if (raw is String) {
      final parsed = double.tryParse(raw.trim());
      if (parsed != null && parsed.isFinite) return parsed;
    }
    throw const FormatException('Invalid startByBufferHours value.');
  }

  static String _parseTime(Object? raw, String fieldName) {
    if (raw is! String) {
      throw FormatException('Missing or invalid $fieldName.');
    }
    final match = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)').firstMatch(raw.trim());
    if (match == null) {
      throw FormatException('Invalid $fieldName format.');
    }
    return '${match.group(1)}:${match.group(2)}';
  }

  factory UserPreferencesModel.fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) {
      throw const FormatException('Invalid preferences payload.');
    }

    final email = raw['email'];
    final rawDisplayName = raw['displayName'];
    final timezone = raw['timezone'];
    final onboarding = raw['onboardingCompleted'];

    if (email is! String || email.trim().isEmpty) {
      throw const FormatException('Missing or invalid email.');
    }
    if (rawDisplayName != null && rawDisplayName is! String) {
      throw const FormatException('Invalid displayName.');
    }
    if (timezone is! String || timezone.trim().isEmpty) {
      throw const FormatException('Missing or invalid timezone.');
    }

    final normalizedName =
        (rawDisplayName is String && rawDisplayName.trim().isNotEmpty)
            ? rawDisplayName.trim()
            : null;

    return UserPreferencesModel(
      displayName: normalizedName,
      email: email.trim(),
      timezone: timezone.trim(),
      startByBufferHours: _parseBuffer(raw['startByBufferHours']),
      quietHoursStart: _parseTime(raw['quietHoursStart'], 'quietHoursStart'),
      quietHoursEnd: _parseTime(raw['quietHoursEnd'], 'quietHoursEnd'),
      onboardingCompleted: onboarding is bool ? onboarding : false,
    );
  }

  static TimeOfDay parseTimeOfDay(String hhmm) {
    final parts = hhmm.split(':');
    final hour = int.tryParse(parts.first) ?? 0;
    final minute = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
    return TimeOfDay(hour: hour.clamp(0, 23), minute: minute.clamp(0, 59));
  }

  static String formatTimeOfDay24h(TimeOfDay time) {
    final h = time.hour.toString().padLeft(2, '0');
    final m = time.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  static String formatTime12h(String hhmm) {
    final tod = parseTimeOfDay(hhmm);
    final period = tod.hour >= 12 ? 'PM' : 'AM';
    final hour12 = tod.hour % 12 == 0 ? 12 : tod.hour % 12;
    final minute = tod.minute.toString().padLeft(2, '0');
    return '$hour12:$minute $period';
  }

  static String formatBufferHours(double hours) {
    return hours == hours.roundToDouble()
        ? '${hours.round()}h'
        : '${hours.toStringAsFixed(1)}h';
  }
}
