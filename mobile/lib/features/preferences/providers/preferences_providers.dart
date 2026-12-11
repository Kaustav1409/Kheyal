import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_exception.dart';
import '../../auth/providers/auth_controller.dart';
import '../../deadlines/providers/deadlines_providers.dart';
import '../data/preferences_repository.dart';
import '../data/user_preferences_model.dart';

final preferencesRepositoryProvider = Provider<PreferencesRepository>((ref) {
  final dio = ref.watch(dioProvider);
  return DioPreferencesRepository(dio: dio);
});

/// Tracks whether a preference mutation is currently in flight.
class PreferencesSavingNotifier extends Notifier<bool> {
  @override
  bool build() {
    ref.watch(authControllerProvider.select((s) => s.user?.id));
    return false;
  }

  void setSaving(bool value) {
    if (state != value) {
      state = value;
    }
  }
}

final preferencesSavingProvider =
    NotifierProvider<PreferencesSavingNotifier, bool>(
  PreferencesSavingNotifier.new,
);

/// Account-isolated user preferences provider backed by `GET` & `PATCH /me/preferences`.
///
/// Mirrors the M2.2 `_accountEpoch` + `_isStaleAccount` safety pattern so logout
/// immediately clears cached preferences and late in-flight responses from User A
/// can never overwrite User B's state.
class PreferencesController extends AsyncNotifier<UserPreferencesModel?> {
  int _accountEpoch = 0;
  bool _isMutating = false;

  bool _isStaleAccount(int epoch, String? expectedUserId) {
    return epoch != _accountEpoch ||
        ref.read(authControllerProvider).user?.id != expectedUserId;
  }

  @override
  Future<UserPreferencesModel?> build() async {
    _accountEpoch++;
    _isMutating = false;
    final epoch = _accountEpoch;
    final userId = ref.watch(authControllerProvider.select((s) => s.user?.id));
    if (userId == null) {
      return null;
    }

    final repo = ref.read(preferencesRepositoryProvider);
    final prefs = await repo.getPreferences();
    if (_isStaleAccount(epoch, userId)) {
      return null;
    }
    return prefs;
  }

  Future<void> refresh() async {
    final epoch = _accountEpoch;
    final userId = ref.read(authControllerProvider).user?.id;
    if (userId == null) return;

    state = const AsyncValue.loading();
    try {
      final prefs =
          await ref.read(preferencesRepositoryProvider).getPreferences();
      if (_isStaleAccount(epoch, userId)) return;
      state = AsyncValue.data(prefs);
    } catch (err, st) {
      if (_isStaleAccount(epoch, userId)) return;
      state = AsyncValue.error(err, st);
    }
  }

  /// Applies a partial preference update via `PATCH /me/preferences`.
  ///
  /// Returns `null` on success or a user-facing error message on failure.
  Future<String?> updatePreferences({
    String? displayName,
    bool clearDisplayName = false,
    String? timezone,
    double? startByBufferHours,
    String? quietHoursStart,
    String? quietHoursEnd,
    bool? onboardingCompleted,
  }) async {
    if (_isMutating) return null;

    final epoch = _accountEpoch;
    final userId = ref.read(authControllerProvider).user?.id;
    if (userId == null) {
      return 'You must be logged in to update preferences.';
    }

    _isMutating = true;
    ref.read(preferencesSavingProvider.notifier).setSaving(true);

    try {
      final updated =
          await ref.read(preferencesRepositoryProvider).updatePreferences(
                displayName: displayName,
                clearDisplayName: clearDisplayName,
                timezone: timezone,
                startByBufferHours: startByBufferHours,
                quietHoursStart: quietHoursStart,
                quietHoursEnd: quietHoursEnd,
                onboardingCompleted: onboardingCompleted,
              );

      if (_isStaleAccount(epoch, userId)) return null;

      state = AsyncValue.data(updated);

      // Sync displayName and timezone into AuthController so Home greeting
      // and Smart Task Capture timezone update immediately.
      ref.read(authControllerProvider.notifier).syncUserProfile(
            displayName: updated.displayName,
            clearDisplayName: updated.displayName == null,
            timezone: updated.timezone,
          );

      // Refresh ranked deadlines when buffer changes so Suggested start-by updates live.
      if (startByBufferHours != null) {
        ref.read(rankedDeadlinesProvider.notifier).refresh();
      }

      return null;
    } on ApiException catch (err) {
      if (_isStaleAccount(epoch, userId)) return null;
      return err.message;
    } catch (_) {
      if (_isStaleAccount(epoch, userId)) return null;
      return 'Unable to save preferences. Please try again.';
    } finally {
      if (!_isStaleAccount(epoch, userId)) {
        _isMutating = false;
        ref.read(preferencesSavingProvider.notifier).setSaving(false);
      }
    }
  }
}

final preferencesControllerProvider =
    AsyncNotifierProvider<PreferencesController, UserPreferencesModel?>(
  PreferencesController.new,
);
