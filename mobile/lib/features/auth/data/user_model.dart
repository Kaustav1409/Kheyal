/// Authenticated user profile returned by the Kheyal Express API.
class UserModel {
  const UserModel({
    required this.id,
    required this.email,
    required this.timezone,
    required this.createdAt,
    this.displayName,
  });

  final String id;
  final String email;
  final String? displayName;
  final String timezone;
  final DateTime createdAt;

  /// First token of [displayName] for personalized greetings (e.g. "Kaustav Ghosh" -> "Kaustav").
  String? get firstName {
    final trimmed = displayName?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed.split(RegExp(r'\s+')).first;
  }

  UserModel copyWith({
    String? displayName,
    bool clearDisplayName = false,
    String? timezone,
  }) {
    return UserModel(
      id: id,
      email: email,
      displayName: clearDisplayName ? null : (displayName ?? this.displayName),
      timezone: timezone ?? this.timezone,
      createdAt: createdAt,
    );
  }

  factory UserModel.fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) {
      throw const FormatException('Invalid user profile payload.');
    }

    final id = raw['id'];
    final email = raw['email'];
    final rawDisplayName = raw['displayName'];
    final timezone = raw['timezone'];
    final createdAtRaw = raw['createdAt'];

    if (id is! String || id.trim().isEmpty) {
      throw const FormatException('Missing or invalid user id.');
    }
    if (email is! String || email.trim().isEmpty) {
      throw const FormatException('Missing or invalid user email.');
    }
    if (rawDisplayName != null && rawDisplayName is! String) {
      throw const FormatException('Invalid user displayName.');
    }
    final normalizedDisplayName =
        (rawDisplayName is String && rawDisplayName.trim().isNotEmpty)
            ? rawDisplayName.trim()
            : null;
    if (timezone != null && (timezone is! String || timezone.trim().isEmpty)) {
      throw const FormatException('Invalid user timezone.');
    }
    if (createdAtRaw is! String) {
      throw const FormatException('Missing or invalid user createdAt.');
    }

    final createdAt = DateTime.tryParse(createdAtRaw);
    if (createdAt == null) {
      throw const FormatException('Invalid user createdAt timestamp.');
    }

    return UserModel(
      id: id,
      email: email,
      displayName: normalizedDisplayName,
      timezone: (timezone as String?) ?? 'Asia/Kolkata',
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'email': email,
        if (displayName != null) 'displayName': displayName,
        'timezone': timezone,
        'createdAt': createdAt.toIso8601String(),
      };
}

/// Mobile authentication response containing user and opaque session token.
class AuthSessionResult {
  const AuthSessionResult({
    required this.user,
    required this.sessionToken,
    required this.expiresAt,
  });

  final UserModel user;
  final String sessionToken;
  final DateTime expiresAt;

  factory AuthSessionResult.fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) {
      throw const FormatException('Invalid mobile auth response payload.');
    }

    final token = raw['sessionToken'];
    final expiresRaw = raw['expiresAt'];

    if (token is! String || token.trim().isEmpty || expiresRaw is! String) {
      throw const FormatException('Invalid mobile auth response payload.');
    }

    final expiresAt = DateTime.tryParse(expiresRaw);
    if (expiresAt == null) {
      throw const FormatException('Invalid session expiresAt timestamp.');
    }

    return AuthSessionResult(
      user: UserModel.fromJson(raw['user']),
      sessionToken: token,
      expiresAt: expiresAt,
    );
  }
}
