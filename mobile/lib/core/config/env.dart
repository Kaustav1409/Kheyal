/// Runtime environment configuration injected via `--dart-define`.
///
/// Example:
/// `flutter run --dart-define=API_BASE_URL=http://192.168.1.10:5000`
class Env {
  Env._();

  /// Defaults to Android emulator host loopback (`10.0.2.2:5000`).
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:5000',
  );
}
