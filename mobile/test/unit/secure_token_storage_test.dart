import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kheyal_mobile/core/storage/secure_token_storage.dart';

class _FakeFlutterSecureStorage extends FlutterSecureStorage {
  _FakeFlutterSecureStorage();

  final Map<String, String> values = {};
  final List<String> deletedKeys = [];
  PlatformException? readError;
  PlatformException? writeError;
  PlatformException? deleteError;

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (readError != null) throw readError!;
    return values[key];
  }

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (writeError != null) throw writeError!;
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (deleteError != null) throw deleteError!;
    deletedKeys.add(key);
    values.remove(key);
  }
}

void main() {
  group('SecureTokenStorage (L-02 PlatformException handling)', () {
    late _FakeFlutterSecureStorage fakePlatformStorage;
    late SecureTokenStorage storage;

    setUp(() {
      fakePlatformStorage = _FakeFlutterSecureStorage();
      storage = SecureTokenStorage(storage: fakePlatformStorage);
    });

    test('reads and writes token and onboarding flag normally', () async {
      await storage.writeToken('session_abc');
      await storage.writeOnboardingCompleted(true);

      expect(await storage.readToken(), 'session_abc');
      expect(await storage.readOnboardingCompleted(), isTrue);

      await storage.deleteToken();
      expect(await storage.readToken(), isNull);
    });

    test('clears corrupted token key on Keystore decryption PlatformException', () async {
      fakePlatformStorage.values['kheyal_session_token'] = 'corrupted_cipher';
      fakePlatformStorage.readError = PlatformException(
        code: 'Exception encountered',
        message: 'javax.crypto.BadPaddingException: decryption failed',
      );

      final token = await storage.readToken();

      expect(token, isNull);
      expect(fakePlatformStorage.deletedKeys, contains('kheyal_session_token'));
      expect(fakePlatformStorage.values.containsKey('kheyal_session_token'), isFalse);
    });

    test('preserves stored token on transient unavailable PlatformException', () async {
      fakePlatformStorage.values['kheyal_session_token'] = 'valid_cipher';
      fakePlatformStorage.readError = PlatformException(
        code: 'SERVICE_UNAVAILABLE',
        message: 'Keychain temporarily locked while device is locked',
      );

      final token = await storage.readToken();

      expect(token, isNull);
      expect(fakePlatformStorage.deletedKeys, isEmpty);
      expect(fakePlatformStorage.values['kheyal_session_token'], 'valid_cipher');
    });

    test('handles corrupted PlatformException on readOnboardingCompleted without crashing', () async {
      fakePlatformStorage.values['kheyal_onboarding_completed'] = 'corrupt';
      fakePlatformStorage.readError = PlatformException(
        code: 'AEADBadTagException',
        message: 'Keystore decrypt failed',
      );

      final completed = await storage.readOnboardingCompleted();

      expect(completed, isFalse);
      expect(fakePlatformStorage.deletedKeys, contains('kheyal_onboarding_completed'));
    });

    test('preserves onboarding key on transient PlatformException', () async {
      fakePlatformStorage.values['kheyal_onboarding_completed'] = 'true';
      fakePlatformStorage.readError = PlatformException(
        code: 'TEMPORARY_ERROR',
        message: 'Storage service busy',
      );

      final completed = await storage.readOnboardingCompleted();

      expect(completed, isFalse);
      expect(fakePlatformStorage.deletedKeys, isEmpty);
      expect(fakePlatformStorage.values['kheyal_onboarding_completed'], 'true');
    });

    test('does not crash when deleteToken encounters PlatformException', () async {
      fakePlatformStorage.deleteError = PlatformException(
        code: 'DELETE_FAILED',
        message: 'Transient failure',
      );

      await expectLater(storage.deleteToken(), completes);
    });
  });
}
