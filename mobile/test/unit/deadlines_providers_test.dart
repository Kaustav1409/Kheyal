import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kheyal_mobile/core/network/api_exception.dart';
import 'package:kheyal_mobile/core/storage/secure_token_storage.dart';
import 'package:kheyal_mobile/features/auth/data/auth_repository.dart';
import 'package:kheyal_mobile/features/auth/data/user_model.dart';
import 'package:kheyal_mobile/features/auth/providers/auth_controller.dart';
import 'package:kheyal_mobile/features/deadlines/data/deadline_model.dart';
import 'package:kheyal_mobile/features/deadlines/data/deadline_repository.dart';
import 'package:kheyal_mobile/features/deadlines/providers/deadlines_providers.dart';

class _TestTokenStorage implements TokenStorage {
  String? token;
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

class _SwitchableAuthRepository implements AuthRepository {
  UserModel activeUser = UserModel(
    id: 'user-a',
    email: 'a@college.edu',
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
    activeUser = UserModel(
      id: email.startsWith('b') ? 'user-b' : 'user-a',
      email: email,
      timezone: 'Asia/Kolkata',
      createdAt: DateTime.utc(2026, 12, 9),
    );
    return AuthSessionResult(
      user: activeUser,
      sessionToken: 'tok-${activeUser.id}',
      expiresAt: DateTime.utc(2026, 12, 16),
    );
  }

  @override
  Future<AuthSessionResult> signup({
    required String email,
    required String password,
    String? displayName,
    String? timezone,
  }) async =>
      throw UnimplementedError();

  @override
  Future<void> logout() async {}
}

class _FakeDeadlineRepository implements DeadlineRepository {
  List<RankedDeadlineModel> ranked = [];
  List<DeadlineModel> completedList = [];
  int overdueCount = 0;
  ApiException? updateError;
  ApiException? getNextError;
  ApiException? parseError;
  int createCalls = 0;
  int updateCalls = 0;
  final List<String> updateStatuses = [];
  final Map<String, Completer<void>> updateCompleters = {};
  Completer<RankedNextResponse>? nextCompleter;
  Completer<ParsedDeadlinePreview>? parseCompleter;
  Completer<CreateDeadlineResult>? createCompleter;
  Completer<void>? deleteCompleter;
  int deleteCalls = 0;
  final Set<String> failUpdateIds = {};
  Map<String, List<RankedDeadlineModel>>? rankedByUserId;
  Map<String, List<DeadlineModel>>? completedByUserId;
  String? Function()? currentUserIdProvider;

  @override
  Future<RankedNextResponse> getNext() async {
    if (nextCompleter != null) {
      final completer = nextCompleter!;
      nextCompleter = null;
      return completer.future;
    }
    if (getNextError != null) throw getNextError!;
    final userId = currentUserIdProvider?.call();
    if (rankedByUserId != null && userId != null) {
      final list = rankedByUserId![userId] ?? const [];
      return RankedNextResponse(
        rankedDeadlines: List.of(list),
        overdueCount: list.where((e) => e.isOverdue).length,
      );
    }
    return RankedNextResponse(
      rankedDeadlines: List.of(ranked),
      overdueCount: overdueCount,
    );
  }

  @override
  Future<ParsedDeadlinePreview> parse({
    required String text,
    String? timezone,
  }) async {
    if (parseCompleter != null) {
      final completer = parseCompleter!;
      parseCompleter = null;
      return completer.future;
    }
    if (parseError != null) throw parseError!;
    return ParsedDeadlinePreview(
      title: text,
      subject: 'DBMS',
      dueAt: DateTime.utc(2026, 10, 25, 11, 30),
      hasDueTime: true,
      effortHours: 2.0,
      warnings: const [],
    );
  }

  @override
  Future<CreateDeadlineResult> create({
    required String title,
    String? subject,
    DateTime? dueAt,
    bool hasDueTime = true,
    double? effortHours,
  }) async {
    createCalls++;
    if (createCompleter != null) {
      final completer = createCompleter!;
      createCompleter = null;
      return completer.future;
    }
    final created = DeadlineModel(
      id: 'created-$createCalls',
      title: title,
      subject: subject,
      dueAt: dueAt,
      hasDueTime: hasDueTime,
      effortHours: effortHours,
      status: 'active',
      createdAt: DateTime.utc(2026, 10, 20),
      updatedAt: DateTime.utc(2026, 10, 20),
    );
    return CreateDeadlineResult(deadline: created, remindersScheduled: 3);
  }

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
  }) async {
    updateCalls++;
    if (status != null) updateStatuses.add(status);
    final completer = updateCompleters[id];
    if (completer != null) {
      await completer.future;
    }
    if (failUpdateIds.contains(id)) {
      throw const ApiException(
        message: 'Failed to update task.',
        isNetworkError: true,
      );
    }
    if (updateError != null) throw updateError!;
    if (status == 'completed') {
      ranked = ranked.where((item) => item.deadline.id != id).toList();
    } else if (status == 'active') {
      if (!ranked.any((item) => item.deadline.id == id)) {
        ranked.insert(0, _sampleRanked(id, rank: 1));
      }
    }
    return DeadlineModel(
      id: id,
      title: title ?? 'Task',
      status: status ?? 'active',
      hasDueTime: hasDueTime ?? true,
      createdAt: DateTime.utc(2026, 10, 20),
      updatedAt: DateTime.utc(2026, 10, 20),
    );
  }

  @override
  Future<List<DeadlineModel>> list({
    String status = 'active',
    String? subject,
  }) async {
    final userId = currentUserIdProvider?.call();
    if (completedByUserId != null && userId != null && status == 'completed') {
      return List.of(completedByUserId![userId] ?? const []);
    }
    return List.of(completedList);
  }

  @override
  Future<DeadlineModel> getById(String id) async {
    throw UnimplementedError();
  }

  @override
  Future<void> delete(String id) async {
    deleteCalls++;
    if (deleteCompleter != null) {
      final completer = deleteCompleter!;
      deleteCompleter = null;
      await completer.future;
    }
  }
}

RankedDeadlineModel _sampleRanked(String id, {int rank = 1}) {
  return RankedDeadlineModel(
    deadline: DeadlineModel(
      id: id,
      title: 'Task $id',
      subject: 'DBMS',
      dueAt: DateTime.utc(2026, 10, 25, 11, 30),
      hasDueTime: true,
      effortHours: 3.0,
      status: 'active',
      createdAt: DateTime.utc(2026, 10, 20),
      updatedAt: DateTime.utc(2026, 10, 20),
    ),
    isOverdue: false,
    slackHours: 10.0,
    suggestedStartBy: DateTime.utc(2026, 10, 25, 6, 30),
    isStartByApproximate: false,
    reason: 'Least spare time (10h slack)',
    hasEffort: true,
    urgencyRank: rank,
  );
}

void main() {
  group('Deadlines Riverpod Providers (M2.1 & M2.2 Audit Remediation)', () {
    late _TestTokenStorage tokenStorage;
    late _SwitchableAuthRepository authRepo;
    late _FakeDeadlineRepository repo;
    late ProviderContainer container;

    setUp(() async {
      tokenStorage = _TestTokenStorage()..token = 'tok-user-a';
      authRepo = _SwitchableAuthRepository();
      repo = _FakeDeadlineRepository();
      container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(tokenStorage),
          authRepositoryProvider.overrideWithValue(authRepo),
          deadlineRepositoryProvider.overrideWithValue(repo),
        ],
      );
      repo.currentUserIdProvider =
          () => container.read(authControllerProvider).user?.id;
      await container.read(authControllerProvider.notifier).bootstrap();
    });

    tearDown(() => container.dispose());

    test('completeDeadline rolls back optimistic removal when server returns error', () async {
      repo.ranked = [_sampleRanked('d-1')];
      await container.read(rankedDeadlinesProvider.future);

      repo.updateError = const ApiException(
        message: 'No internet connection.',
        isNetworkError: true,
      );

      final err = await container
          .read(rankedDeadlinesProvider.notifier)
          .completeDeadline('d-1');

      expect(err, 'No internet connection.');
      final state = container.read(rankedDeadlinesProvider).requireValue;
      expect(state.rankedDeadlines, hasLength(1));
      expect(state.rankedDeadlines.first.deadline.id, 'd-1');
      expect(state.optimisticCompletedDelta, 0);
    });

    test('completeDeadline + undoCompleteDeadline calls completed then active', () async {
      repo.ranked = [_sampleRanked('d-1')];
      await container.read(rankedDeadlinesProvider.future);

      final notifier = container.read(rankedDeadlinesProvider.notifier);
      final completeErr = await notifier.completeDeadline('d-1');
      expect(completeErr, isNull);

      final undoErr = await notifier.undoCompleteDeadline('d-1');
      expect(undoErr, isNull);
      expect(repo.updateStatuses, ['completed', 'active']);
    });

    test('L-01: concurrent completion failure rolls back ONLY the failed task and preserves succeeded task', () async {
      repo.ranked = [
        _sampleRanked('task-a', rank: 1),
        _sampleRanked('task-b', rank: 2),
      ];
      await container.read(rankedDeadlinesProvider.future);

      final completerA = Completer<void>();
      final completerB = Completer<void>();
      repo.updateCompleters['task-a'] = completerA;
      repo.updateCompleters['task-b'] = completerB;
      repo.failUpdateIds.add('task-a');

      final notifier = container.read(rankedDeadlinesProvider.notifier);
      final futureA = notifier.completeDeadline('task-a');
      final futureB = notifier.completeDeadline('task-b');

      // Both removed optimistically while in flight; optimisticCompletedDelta == 2.
      final midFlight = container.read(rankedDeadlinesProvider).requireValue;
      expect(midFlight.rankedDeadlines, isEmpty);
      expect(midFlight.optimisticCompletedDelta, 2);

      // Task B succeeds first; Task A fails later.
      completerB.complete();
      expect(await futureB, isNull);

      completerA.complete();
      expect(await futureA, 'Failed to update task.');

      // Only task-a is restored; task-b remains completed!
      final finalState = container.read(rankedDeadlinesProvider).requireValue;
      expect(finalState.rankedDeadlines.map((e) => e.deadline.id).toList(), ['task-a']);
      expect(finalState.optimisticCompletedDelta, 0);
    });

    test('L-01: duplicate in-flight completeDeadline calls for the same task are ignored', () async {
      repo.ranked = [_sampleRanked('task-dup', rank: 1)];
      await container.read(rankedDeadlinesProvider.future);

      final completer = Completer<void>();
      repo.updateCompleters['task-dup'] = completer;

      final notifier = container.read(rankedDeadlinesProvider.notifier);
      final first = notifier.completeDeadline('task-dup');
      final duplicate = notifier.completeDeadline('task-dup');

      expect(await duplicate, isNull);
      expect(repo.updateCalls, 1);

      completer.complete();
      expect(await first, isNull);
    });

    test('M-02: duplicate in-flight undoCompleteDeadline calls send only one request', () async {
      repo.ranked = [];
      await container.read(rankedDeadlinesProvider.future);

      final undoCompleter = Completer<void>();
      repo.updateCompleters['task-undo'] = undoCompleter;

      final notifier = container.read(rankedDeadlinesProvider.notifier);
      final firstUndo = notifier.undoCompleteDeadline('task-undo');
      final dupUndo = notifier.undoCompleteDeadline('task-undo');

      expect(await dupUndo, isNull);
      expect(repo.updateCalls, 1);

      undoCompleter.complete();
      expect(await firstUndo, isNull);
    });

    test('M-02: undoCompleteDeadline preserves concurrent in-flight completeDeadline', () async {
      repo.ranked = [_sampleRanked('task-b', rank: 1)];
      await container.read(rankedDeadlinesProvider.future);

      final completeBCompleter = Completer<void>();
      repo.updateCompleters['task-b'] = completeBCompleter;

      final notifier = container.read(rankedDeadlinesProvider.notifier);
      // Start completing task-b (stays in flight).
      final completeBFuture = notifier.completeDeadline('task-b');
      expect(
        container.read(rankedDeadlinesProvider).requireValue.rankedDeadlines,
        isEmpty,
      );

      // Concurrently undo task-a -> refreshes server list, which still contains task-b,
      // but must filter out task-b while task-b is in _inFlightCompleteIds!
      final undoErr = await notifier.undoCompleteDeadline('task-a');
      expect(undoErr, isNull);

      final afterUndo = container.read(rankedDeadlinesProvider).requireValue;
      expect(afterUndo.rankedDeadlines.map((e) => e.deadline.id).toList(), ['task-a']);
      expect(afterUndo.optimisticCompletedDelta, 1);

      completeBCompleter.complete();
      expect(await completeBFuture, isNull);

      final finalState = container.read(rankedDeadlinesProvider).requireValue;
      expect(finalState.rankedDeadlines.map((e) => e.deadline.id).toList(), ['task-a']);
      expect(finalState.optimisticCompletedDelta, 0);
    });

    test('M-03: logout clears cached deadlines and login as User B loads only User B deadlines', () async {
      repo.rankedByUserId = {
        'user-a': [_sampleRanked('user-a-task', rank: 1)],
        'user-b': [_sampleRanked('user-b-task', rank: 1)],
      };
      repo.completedByUserId = {
        'user-a': [
          DeadlineModel(
            id: 'done-a',
            title: 'User A Done',
            status: 'completed',
            hasDueTime: true,
            createdAt: DateTime.utc(2026, 12, 9),
            updatedAt: DateTime.utc(2026, 12, 9),
          ),
        ],
        'user-b': [],
      };

      // 1. User A loads deadlines.
      final userARanked = await container.read(rankedDeadlinesProvider.future);
      final userACompleted = await container.read(
        deadlinesListProvider(const DeadlineListFilter(status: 'completed')).future,
      );
      expect(userARanked.rankedDeadlines.map((e) => e.deadline.id), ['user-a-task']);
      expect(userACompleted.map((e) => e.id), ['done-a']);

      // 2. User A logs out -> cached deadlines must clear immediately.
      await container.read(authControllerProvider.notifier).logout();
      final afterLogoutRanked = await container.read(rankedDeadlinesProvider.future);
      final afterLogoutCompleted = await container.read(
        deadlinesListProvider(const DeadlineListFilter(status: 'completed')).future,
      );
      expect(afterLogoutRanked.rankedDeadlines, isEmpty);
      expect(afterLogoutCompleted, isEmpty);

      // 3. User B logs in -> loads ONLY User B's deadlines.
      final loggedIn = await container.read(authControllerProvider.notifier).login(
            email: 'b@college.edu',
            password: 'Password123!',
          );
      expect(loggedIn, isTrue);

      final userBRanked = await container.read(rankedDeadlinesProvider.future);
      final userBCompleted = await container.read(
        deadlinesListProvider(const DeadlineListFilter(status: 'completed')).future,
      );
      expect(userBRanked.rankedDeadlines.map((e) => e.deadline.id), ['user-b-task']);
      expect(userBCompleted, isEmpty);
    });

    test('R2-M-01: late refresh from User A cannot overwrite User B state after account switch', () async {
      repo.rankedByUserId = {
        'user-a': [_sampleRanked('user-a-task', rank: 1)],
        'user-b': [_sampleRanked('user-b-task', rank: 1)],
      };
      await container.read(rankedDeadlinesProvider.future);

      final userARefreshCompleter = Completer<RankedNextResponse>();
      repo.nextCompleter = userARefreshCompleter;

      final refreshA = container.read(rankedDeadlinesProvider.notifier).refresh();

      // Switch User A -> Logout -> User B Login while refreshA is still in flight.
      await container.read(authControllerProvider.notifier).logout();
      await container.read(authControllerProvider.notifier).login(
            email: 'b@college.edu',
            password: 'Password123!',
          );
      final userBState = await container.read(rankedDeadlinesProvider.future);
      expect(userBState.rankedDeadlines.map((e) => e.deadline.id), ['user-b-task']);

      // Now User A's stale refresh resolves late -> must be ignored!
      userARefreshCompleter.complete(
        RankedNextResponse(
          rankedDeadlines: [_sampleRanked('stale-user-a-task', rank: 1)],
          overdueCount: 0,
        ),
      );
      await refreshA;

      final afterLate = container.read(rankedDeadlinesProvider).requireValue;
      expect(afterLate.rankedDeadlines.map((e) => e.deadline.id), ['user-b-task']);
    });

    test('R2-M-01: late completeDeadline from User A cannot overwrite User B state', () async {
      repo.rankedByUserId = {
        'user-a': [_sampleRanked('user-a-task', rank: 1)],
        'user-b': [_sampleRanked('user-b-task', rank: 1)],
      };
      await container.read(rankedDeadlinesProvider.future);

      final patchA = Completer<void>();
      repo.updateCompleters['user-a-task'] = patchA;

      final completeA = container
          .read(rankedDeadlinesProvider.notifier)
          .completeDeadline('user-a-task');

      await container.read(authControllerProvider.notifier).logout();
      await container.read(authControllerProvider.notifier).login(
            email: 'b@college.edu',
            password: 'Password123!',
          );
      await container.read(rankedDeadlinesProvider.future);

      patchA.complete();
      expect(await completeA, isNull);

      final finalState = container.read(rankedDeadlinesProvider).requireValue;
      expect(finalState.rankedDeadlines.map((e) => e.deadline.id), ['user-b-task']);
    });

    test('R2-M-01: late undoCompleteDeadline from User A cannot overwrite User B state or clear User B undo guard', () async {
      repo.rankedByUserId = {
        'user-a': [_sampleRanked('shared-id', rank: 1)],
        'user-b': [_sampleRanked('user-b-task', rank: 1)],
      };
      await container.read(rankedDeadlinesProvider.future);

      final undoACompleter = Completer<void>();
      repo.updateCompleters['shared-id'] = undoACompleter;

      final undoA = container
          .read(rankedDeadlinesProvider.notifier)
          .undoCompleteDeadline('shared-id');

      // Switch to User B.
      await container.read(authControllerProvider.notifier).logout();
      await container.read(authControllerProvider.notifier).login(
            email: 'b@college.edu',
            password: 'Password123!',
          );
      await container.read(rankedDeadlinesProvider.future);

      // User B starts an undo on the same deadline ID ('shared-id').
      final undoBCompleter = Completer<void>();
      repo.updateCompleters['shared-id'] = undoBCompleter;
      final callsBeforeB = repo.updateCalls;
      final undoB = container
          .read(rankedDeadlinesProvider.notifier)
          .undoCompleteDeadline('shared-id');

      // User A's old undo finishes -> its finally block must NOT clear User B's guard!
      undoACompleter.complete();
      expect(await undoA, isNull);

      // A duplicate Undo tap by User B must still be blocked by User B's active guard!
      final dupUndoB = container
          .read(rankedDeadlinesProvider.notifier)
          .undoCompleteDeadline('shared-id');
      expect(await dupUndoB, isNull);
      expect(repo.updateCalls, callsBeforeB + 1);

      undoBCompleter.complete();
      expect(await undoB, isNull);
    });

    test('R2-L-01: when PATCH succeeds but getNext() fails, completed task is NOT restored to active list', () async {
      repo.ranked = [
        _sampleRanked('task-done', rank: 1),
        _sampleRanked('task-other', rank: 2),
      ];
      await container.read(rankedDeadlinesProvider.future);

      repo.getNextError = const ApiException(
        message: 'Transient refresh error',
        statusCode: 503,
      );

      final err = await container
          .read(rankedDeadlinesProvider.notifier)
          .completeDeadline('task-done');

      expect(err, isNull);
      final state = container.read(rankedDeadlinesProvider).requireValue;
      expect(state.rankedDeadlines.map((e) => e.deadline.id).toList(), ['task-other']);
      expect(state.optimisticCompletedDelta, 0);
    });

    test('concurrent refresh while completeDeadline is in flight does not re-introduce completing task', () async {
      repo.ranked = [
        _sampleRanked('task-completing', rank: 1),
        _sampleRanked('task-staying', rank: 2),
      ];
      await container.read(rankedDeadlinesProvider.future);

      final patchCompleter = Completer<void>();
      repo.updateCompleters['task-completing'] = patchCompleter;

      final notifier = container.read(rankedDeadlinesProvider.notifier);
      final completeFuture = notifier.completeDeadline('task-completing');

      // Pull-to-refresh runs while PATCH is still in flight (server still returns both tasks).
      await notifier.refresh();

      final duringFlight = container.read(rankedDeadlinesProvider).requireValue;
      expect(
        duringFlight.rankedDeadlines.map((e) => e.deadline.id).toList(),
        ['task-staying'],
      );
      expect(duringFlight.optimisticCompletedDelta, 1);

      patchCompleter.complete();
      expect(await completeFuture, isNull);
    });

    test('TaskCaptureController enforces parse preview before explicit confirmAndSave', () async {
      final notifier = container.read(taskCaptureControllerProvider.notifier);

      final parsedOk = await notifier.parseText(
        'DBMS Lab 25/10 5pm ~2h',
        timezone: 'Asia/Kolkata',
      );
      expect(parsedOk, isTrue);
      expect(repo.createCalls, 0);
      expect(
        container.read(taskCaptureControllerProvider).step,
        CaptureStep.previewReady,
      );

      final saved = await notifier.confirmAndSave(
        title: 'DBMS Lab',
        subject: 'DBMS',
        dueAt: DateTime.utc(2026, 10, 25, 11, 30),
        hasDueTime: true,
        effortHours: 2.0,
      );
      expect(saved, isNotNull);
      expect(saved?.remindersScheduled, 3);
      expect(repo.createCalls, 1);
      expect(
        container.read(taskCaptureControllerProvider).step,
        CaptureStep.saved,
      );
    });

    test('TaskCaptureController account switch resets draft and discards late parseText response', () async {
      final storage = _TestTokenStorage()..token = 'tok-user-a';
      final authRepo = _SwitchableAuthRepository();
      final isolatedRepo = _FakeDeadlineRepository();
      final isolatedContainer = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          authRepositoryProvider.overrideWithValue(authRepo),
          deadlineRepositoryProvider.overrideWithValue(isolatedRepo),
        ],
      );
      addTearDown(isolatedContainer.dispose);

      await isolatedContainer.read(authControllerProvider.notifier).bootstrap();

      final completer = Completer<ParsedDeadlinePreview>();
      isolatedRepo.parseCompleter = completer;

      final captureNotifier =
          isolatedContainer.read(taskCaptureControllerProvider.notifier);
      final parseFuture = captureNotifier.parseText('User A secret task');
      expect(
        isolatedContainer.read(taskCaptureControllerProvider).step,
        CaptureStep.parsing,
      );

      // User A logs out and User B logs in while User A's parse is still in flight.
      await isolatedContainer.read(authControllerProvider.notifier).logout();
      await isolatedContainer.read(authControllerProvider.notifier).login(
            email: 'b@college.edu',
            password: 'Password123!',
          );

      // User B sees a clean idle capture state.
      expect(
        isolatedContainer.read(taskCaptureControllerProvider).step,
        CaptureStep.idle,
      );
      expect(
        isolatedContainer.read(taskCaptureControllerProvider).preview,
        isNull,
      );

      // User A's late parse completes — must be discarded.
      completer.complete(
        const ParsedDeadlinePreview(
          title: 'User A secret task',
          hasDueTime: false,
          warnings: [],
        ),
      );
      expect(await parseFuture, isFalse);
      expect(
        isolatedContainer.read(taskCaptureControllerProvider).step,
        CaptureStep.idle,
      );
      expect(
        isolatedContainer.read(taskCaptureControllerProvider).preview,
        isNull,
      );
    });

    test('TaskCaptureController account switch discards late confirmAndSave response', () async {
      final storage = _TestTokenStorage()..token = 'tok-user-a';
      final authRepo = _SwitchableAuthRepository();
      final isolatedRepo = _FakeDeadlineRepository();
      final isolatedContainer = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          authRepositoryProvider.overrideWithValue(authRepo),
          deadlineRepositoryProvider.overrideWithValue(isolatedRepo),
        ],
      );
      addTearDown(isolatedContainer.dispose);

      await isolatedContainer.read(authControllerProvider.notifier).bootstrap();

      final completer = Completer<CreateDeadlineResult>();
      isolatedRepo.createCompleter = completer;

      final captureNotifier =
          isolatedContainer.read(taskCaptureControllerProvider.notifier);
      final saveFuture = captureNotifier.confirmAndSave(
        title: 'User A late save',
      );

      await isolatedContainer.read(authControllerProvider.notifier).logout();
      await isolatedContainer.read(authControllerProvider.notifier).login(
            email: 'b@college.edu',
            password: 'Password123!',
          );

      completer.complete(
        CreateDeadlineResult(
          deadline: DeadlineModel(
            id: 'd-late-a',
            title: 'User A late save',
            hasDueTime: false,
            status: 'active',
            createdAt: DateTime.utc(2026, 12, 11),
            updatedAt: DateTime.utc(2026, 12, 11),
          ),
          remindersScheduled: 1,
        ),
      );
      expect(await saveFuture, isNull);
      expect(
        isolatedContainer.read(taskCaptureControllerProvider).step,
        CaptureStep.idle,
      );
      expect(
        isolatedContainer.read(taskCaptureControllerProvider).lastSavedResult,
        isNull,
      );
    });

    test('DeadlineMutationController ignores duplicate in-flight updates and isolates account switches', () async {
      final storage = _TestTokenStorage()..token = 'tok-user-a';
      final authRepo = _SwitchableAuthRepository();
      final isolatedRepo = _FakeDeadlineRepository();
      final isolatedContainer = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          authRepositoryProvider.overrideWithValue(authRepo),
          deadlineRepositoryProvider.overrideWithValue(isolatedRepo),
        ],
      );
      addTearDown(isolatedContainer.dispose);

      await isolatedContainer.read(authControllerProvider.notifier).bootstrap();

      final completer = Completer<void>();
      isolatedRepo.updateCompleters['d-mut-1'] = completer;

      final mutNotifier =
          isolatedContainer.read(deadlineMutationControllerProvider.notifier);
      final firstFuture = mutNotifier.updateDeadline('d-mut-1', title: 'Updated A');
      // Duplicate call for same ID while in flight is ignored.
      final dupResult =
          await mutNotifier.updateDeadline('d-mut-1', title: 'Dup A');
      expect(dupResult.ignored, isTrue);
      expect(isolatedRepo.updateCalls, 1);

      // Account switches from User A to User B while User A's PATCH is in flight.
      await isolatedContainer.read(authControllerProvider.notifier).logout();
      await isolatedContainer.read(authControllerProvider.notifier).login(
            email: 'b@college.edu',
            password: 'Password123!',
          );

      // User A's late PATCH completes -> must be ignored cleanly.
      completer.complete();
      final firstResult = await firstFuture;
      expect(firstResult.ignored, isTrue);
      expect(firstResult.succeeded, isFalse);
    });

    test('DeadlineMutationController isolates late deleteDeadline across account switch and resets plannerTab', () async {
      final storage = _TestTokenStorage()..token = 'tok-user-a';
      final authRepo = _SwitchableAuthRepository();
      final isolatedRepo = _FakeDeadlineRepository();
      final isolatedContainer = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          authRepositoryProvider.overrideWithValue(authRepo),
          deadlineRepositoryProvider.overrideWithValue(isolatedRepo),
        ],
      );
      addTearDown(isolatedContainer.dispose);

      await isolatedContainer.read(authControllerProvider.notifier).bootstrap();
      isolatedContainer
          .read(plannerTabProvider.notifier)
          .select(PlannerTab.overdue);
      expect(isolatedContainer.read(plannerTabProvider), PlannerTab.overdue);

      final delCompleter = Completer<void>();
      isolatedRepo.deleteCompleter = delCompleter;

      final mutNotifier =
          isolatedContainer.read(deadlineMutationControllerProvider.notifier);
      final deleteFuture = mutNotifier.deleteDeadline('d-del-a');

      // Switch account from User A to User B.
      await isolatedContainer.read(authControllerProvider.notifier).logout();
      await isolatedContainer.read(authControllerProvider.notifier).login(
            email: 'b@college.edu',
            password: 'Password123!',
          );

      // Planner tab resets to upcoming for User B.
      expect(isolatedContainer.read(plannerTabProvider), PlannerTab.upcoming);

      delCompleter.complete();
      final delResult = await deleteFuture;
      expect(delResult.ignored, isTrue);
      expect(delResult.succeeded, isFalse);
    });
  });
}
