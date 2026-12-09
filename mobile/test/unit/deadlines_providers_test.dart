import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kheyal_mobile/core/network/api_exception.dart';
import 'package:kheyal_mobile/features/deadlines/data/deadline_model.dart';
import 'package:kheyal_mobile/features/deadlines/data/deadline_repository.dart';
import 'package:kheyal_mobile/features/deadlines/providers/deadlines_providers.dart';

class _FakeDeadlineRepository implements DeadlineRepository {
  List<RankedDeadlineModel> ranked = [];
  int overdueCount = 0;
  ApiException? updateError;
  ApiException? parseError;
  int createCalls = 0;
  int updateCalls = 0;
  final List<String> updateStatuses = [];
  final Map<String, Completer<void>> updateCompleters = {};
  final Set<String> failUpdateIds = {};

  @override
  Future<RankedNextResponse> getNext() async {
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
  }) async =>
      const [];

  @override
  Future<DeadlineModel> getById(String id) async {
    throw UnimplementedError();
  }

  @override
  Future<void> delete(String id) async {}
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
  group('Deadlines Riverpod Providers (M2.1)', () {
    late _FakeDeadlineRepository repo;
    late ProviderContainer container;

    setUp(() {
      repo = _FakeDeadlineRepository();
      container = ProviderContainer(
        overrides: [
          deadlineRepositoryProvider.overrideWithValue(repo),
        ],
      );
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

      // Both removed optimistically while in flight.
      expect(
        container.read(rankedDeadlinesProvider).requireValue.rankedDeadlines,
        isEmpty,
      );

      // Task B succeeds first; Task A fails later.
      completerB.complete();
      expect(await futureB, isNull);

      completerA.complete();
      expect(await futureA, 'Failed to update task.');

      // Only task-a is restored; task-b remains completed!
      final finalItems =
          container.read(rankedDeadlinesProvider).requireValue.rankedDeadlines;
      expect(finalItems.map((e) => e.deadline.id).toList(), ['task-a']);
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
  });
}
