import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Abstraction for secure client persistence (allows clean in-memory fakes in tests).
abstract class TokenStorage {
  Future<String?> readToken();
  Future<void> writeToken(String token);
  Future<void> deleteToken();
  Future<bool> readOnboardingCompleted();
  Future<void> writeOnboardingCompleted(bool completed);
}

/// Encrypted OS-backed storage (Android Keystore / iOS Keychain).
/// Handles [PlatformException] safely without logging secrets or crashing startup.
class SecureTokenStorage implements TokenStorage {
  SecureTokenStorage({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  static const String _sessionTokenKey = 'kheyal_session_token';
  static const String _onboardingCompletedKey = 'kheyal_onboarding_completed';

  final FlutterSecureStorage _storage;

  /// Distinguishes corrupted/unreadable keystore entries from transient OS unavailability.
  static bool isCorruptedCredentialError(PlatformException err) {
    final combined = '${err.code} ${err.message ?? ''}'.toLowerCase();
    return combined.contains('badpadding') ||
        combined.contains('aeadbadtag') ||
        combined.contains('decrypt') ||
        combined.contains('corrupt') ||
        combined.contains('invalidkey') ||
        combined.contains('keystore');
  }

  @override
  Future<String?> readToken() async {
    try {
      final token = await _storage.read(key: _sessionTokenKey);
      if (token == null || token.trim().isEmpty) return null;
      return token;
    } on PlatformException catch (err) {
      if (isCorruptedCredentialError(err)) {
        await _safeDelete(_sessionTokenKey);
      }
      return null;
    }
  }

  @override
  Future<void> writeToken(String token) async {
    await _storage.write(key: _sessionTokenKey, value: token);
  }

  @override
  Future<void> deleteToken() async {
    await _safeDelete(_sessionTokenKey);
  }

  @override
  Future<bool> readOnboardingCompleted() async {
    try {
      final value = await _storage.read(key: _onboardingCompletedKey);
      return value == 'true';
    } on PlatformException catch (err) {
      if (isCorruptedCredentialError(err)) {
        await _safeDelete(_onboardingCompletedKey);
      }
      return false;
    }
  }

  @override
  Future<void> writeOnboardingCompleted(bool completed) async {
    await _storage.write(
      key: _onboardingCompletedKey,
      value: completed ? 'true' : 'false',
    );
  }

  Future<void> _safeDelete(String key) async {
    try {
      await _storage.delete(key: key);
    } on PlatformException {
      // Ignore secondary storage errors during cleanup.
    }
  }
}
