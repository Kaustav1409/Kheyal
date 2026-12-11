import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kheyal_mobile/core/storage/secure_token_storage.dart';
import 'package:kheyal_mobile/features/auth/data/auth_repository.dart';
import 'package:kheyal_mobile/features/auth/data/user_model.dart';
import 'package:kheyal_mobile/features/auth/providers/auth_controller.dart';
import 'package:kheyal_mobile/features/deadlines/data/deadline_model.dart';
import 'package:kheyal_mobile/features/deadlines/data/deadline_repository.dart';
import 'package:kheyal_mobile/features/deadlines/providers/deadlines_providers.dart';
import 'package:kheyal_mobile/features/preferences/data/preferences_repository.dart';
import 'package:kheyal_mobile/features/preferences/data/user_preferences_model.dart';
import 'package:kheyal_mobile/features/preferences/providers/preferences_providers.dart';

class _PrefFakeTokenStorage implements TokenStorage {
  String? token = 'tok_a';
  bool onboarding = true;

  @override
  Future<void> deleteToken() async => token = null;
  @override
  Future<bool> readOnboardingCompleted() async => onboarding;
  @override
  Future<String?> readToken() async => token;
  @override
  Future<void> writeOnboardingCompleted(bool completed) async =>
      onboarding = completed;
  @override
  Future<void> writeToken(String value) async => token = value;
}

class _PrefFakeAuthRepository implements AuthRepository {
  UserModel activeUser = UserModel(
    id: 'user-a',
    email: 'a@college.edu',
    displayName: 'Aarav Sharma',
    timezone: 'Asia/Kolkata',
    createdAt: DateTime.utc(2026, 12, 9),
  );

  @override
  Future<UserModel> getMe({bool skipUnauthorizedHandler = false}) async =>
      activeUser;

  @override
  Future<AuthSessionResult> login({
    required String email,
    required String password,
  }) async {
    return AuthSessionResult(
      user: activeUser,
      sessionToken: 'tok_${activeUser.id}',
      expiresAt: DateTime.utc(2026, 12, 20),
    );
  }

  @override
  Future<void> logout() async {}

  @override
  Future<AuthSessionResult> signup({
    required String email,
    required String password,
    String? displayName,
    String? timezone,
  }) =>
      throw UnimplementedError();
}

class _PrefFakeDeadlineRepository implements DeadlineRepository {
  int getNextCalls = 0;

  @override
  Future<RankedNextResponse> getNext() async {
    getNextCalls++;
    return const RankedNextResponse(rankedDeadlines: [], overdueCount: 0);
  }

  @override
  Future<List<DeadlineModel>> list({
    String status = 'active',
    String? subject,
  }) async =>
      const [];

  @override
  Future<CreateDeadlineResult> create({
    required String title,
    String? subject,
    DateTime? dueAt,
    bool hasDueTime = true,
    double? effortHours,
  }) =>
      throw UnimplementedError();

  @override
  Future<void> delete(String id) async {}
  @override
  Future<DeadlineModel> getById(String id) => throw UnimplementedError();
  @override
  Future<ParsedDeadlinePreview> parse({
    required String text,
    String? timezone,
  }) =>
      throw UnimplementedError();
  @override
  Future<DeadlineModel> update(
    String id, {
    String? title,
    String? subject,
    bool clearSubject = false,
    DateTime? dueAt,
    bool clearDueAt = false,
    bool? hasDueTime,
    double? effortHours,
    bool clearEffortHours = false,
    String? status,
  }) =>
      throw UnimplementedError();
}

class _FakePreferencesRepository implements PreferencesRepository {
  UserPreferencesModel current = const UserPreferencesModel(
    displayName: 'Aarav Sharma',
    email: 'a@college.edu',
    timezone: 'Asia/Kolkata',
    startByBufferHours: 2.0,
    quietHoursStart: '23:00',
    quietHoursEnd: '07:00',
    onboardingCompleted: true,
  );

  Completer<UserPreferencesModel>? updateCompleter;
  int getCalls = 0;
  int updateCalls = 0;

  @override
  Future<UserPreferencesModel> getPreferences() async {
    getCalls++;
    return current;
  }

  @override
  Future<UserPreferencesModel> updatePreferences({
    String? displayName,
    bool clearDisplayName = false,
    String? timezone,
    double? startByBufferHours,
    String? quietHoursStart,
    String? quietHoursEnd,
    bool? onboardingCompleted,
  }) async {
    updateCalls++;
    if (updateCompleter != null) {
      return updateCompleter!.future;
    }
    current = UserPreferencesModel(
      displayName: clearDisplayName ? null : (displayName ?? current.displayName),
      email: current.email,
      timezone: timezone ?? current.timezone,
      startByBufferHours: startByBufferHours ?? current.startByBufferHours,
      quietHoursStart: quietHoursStart ?? current.quietHoursStart,
      quietHoursEnd: quietHoursEnd ?? current.quietHoursEnd,
      onboardingCompleted: onboardingCompleted ?? current.onboardingCompleted,
    );
    return current;
  }
}

void main() {
  group('UserPreferencesModel & PreferencesController (M3.2)', () {
    test('parses JSON including numeric string buffer and formats 12h/24h times', () {
      final prefs = UserPreferencesModel.fromJson({
        'displayName': 'Kaustav Ghosh',
        'email': 'k@college.edu',
        'timezone': 'Asia/Kolkata',
        'startByBufferHours': '3.50',
        'quietHoursStart': '23:00:00',
        'quietHoursEnd': '07:00:00',
        'onboardingCompleted': true,
      });

      expect(prefs.displayName, 'Kaustav Ghosh');
      expect(prefs.initials, 'KG');
      expect(prefs.startByBufferHours, 3.5);
      expect(prefs.quietHoursStart, '23:00');
      expect(prefs.quietHoursEnd, '07:00');
      expect(prefs.isQuietHoursEnabled, isTrue);
      expect(UserPreferencesModel.formatTime12h('23:00'), '11:00 PM');
      expect(UserPreferencesModel.formatTime12h('07:00'), '7:00 AM');
      expect(UserPreferencesModel.formatTime12h('00:30'), '12:30 AM');
    });

    test('updatePreferences syncs AuthController profile and refreshes ranked deadlines on buffer change', () async {
      final storage = _PrefFakeTokenStorage();
      final authRepo = _PrefFakeAuthRepository();
      final deadlineRepo = _PrefFakeDeadlineRepository();
      final prefRepo = _FakePreferencesRepository();

      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          authRepositoryProvider.overrideWithValue(authRepo),
          deadlineRepositoryProvider.overrideWithValue(deadlineRepo),
          preferencesRepositoryProvider.overrideWithValue(prefRepo),
        ],
      );
      addTearDown(container.dispose);

      await container.read(authControllerProvider.notifier).bootstrap();
      await container.read(rankedDeadlinesProvider.future);
      final initialPrefs =
          await container.read(preferencesControllerProvider.future);
      expect(initialPrefs?.displayName, 'Aarav Sharma');
      final initialNextCalls = deadlineRepo.getNextCalls;

      final err = await container
          .read(preferencesControllerProvider.notifier)
          .updatePreferences(
            displayName: 'Rohan Das',
            timezone: 'America/New_York',
            startByBufferHours: 4.0,
          );

      expect(err, isNull);
      expect(container.read(authControllerProvider).user?.displayName, 'Rohan Das');
      expect(container.read(authControllerProvider).user?.firstName, 'Rohan');
      expect(container.read(authControllerProvider).user?.timezone, 'America/New_York');
      expect(deadlineRepo.getNextCalls, greaterThan(initialNextCalls));
    });

    test('account isolation: logout clears cached preferences and late User A response cannot overwrite User B', () async {
      final storage = _PrefFakeTokenStorage();
      final authRepo = _PrefFakeAuthRepository();
      final deadlineRepo = _PrefFakeDeadlineRepository();
      final prefRepo = _FakePreferencesRepository();

      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          authRepositoryProvider.overrideWithValue(authRepo),
          deadlineRepositoryProvider.overrideWithValue(deadlineRepo),
          preferencesRepositoryProvider.overrideWithValue(prefRepo),
        ],
      );
      addTearDown(container.dispose);

      await container.read(authControllerProvider.notifier).bootstrap();
      await container.read(preferencesControllerProvider.future);

      // Start an in-flight update for User A
      final staleCompleter = Completer<UserPreferencesModel>();
      prefRepo.updateCompleter = staleCompleter;
      final inFlightA = container
          .read(preferencesControllerProvider.notifier)
          .updatePreferences(displayName: 'Stale User A');

      // User A logs out -> cached preferences immediately become null
      await container.read(authControllerProvider.notifier).logout();
      expect(await container.read(preferencesControllerProvider.future), isNull);

      // User B logs in
      prefRepo.updateCompleter = null;
      prefRepo.current = const UserPreferencesModel(
        displayName: 'Meera Nair',
        email: 'b@college.edu',
        timezone: 'UTC',
        startByBufferHours: 1.0,
        quietHoursStart: '22:00',
        quietHoursEnd: '06:00',
        onboardingCompleted: true,
      );
      authRepo.activeUser = UserModel(
        id: 'user-b',
        email: 'b@college.edu',
        displayName: 'Meera Nair',
        timezone: 'UTC',
        createdAt: DateTime.utc(2026, 12, 9),
      );
      await container.read(authControllerProvider.notifier).login(
            email: 'b@college.edu',
            password: 'Password123!',
          );
      final userBPrefs =
          await container.read(preferencesControllerProvider.future);
      expect(userBPrefs?.email, 'b@college.edu');

      // Now User A's stale update resolves late -> must NOT overwrite User B!
      staleCompleter.complete(
        const UserPreferencesModel(
          displayName: 'Stale User A',
          email: 'a@college.edu',
          timezone: 'Asia/Kolkata',
          startByBufferHours: 2.0,
          quietHoursStart: '23:00',
          quietHoursEnd: '07:00',
          onboardingCompleted: true,
        ),
      );
      await inFlightA;

      final afterLate =
          container.read(preferencesControllerProvider).asData?.value;
      expect(afterLate?.email, 'b@college.edu');
      expect(afterLate?.displayName, 'Meera Nair');
    });
  });
}
