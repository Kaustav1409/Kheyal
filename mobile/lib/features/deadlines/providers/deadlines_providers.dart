import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_exception.dart';
import '../../auth/providers/auth_controller.dart';
import '../data/deadline_model.dart';
import '../data/deadline_repository.dart';

final deadlineRepositoryProvider = Provider<DeadlineRepository>((ref) {
  final dio = ref.watch(dioProvider);
  return DioDeadlineRepository(dio: dio);
});

/// Filter key for [deadlinesListProvider].
class DeadlineListFilter {
  const DeadlineListFilter({
    this.status = 'active',
    this.subject,
  });

  final String status;
  final String? subject;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DeadlineListFilter &&
          other.status == status &&
          other.subject == subject;

  @override
  int get hashCode => Object.hash(status, subject);
}

final rankedDeadlinesProvider =
    AsyncNotifierProvider<RankedDeadlinesNotifier, RankedNextResponse>(
  RankedDeadlinesNotifier.new,
);

class RankedDeadlinesNotifier extends AsyncNotifier<RankedNextResponse> {
  int _accountEpoch = 0;
  final Set<String> _inFlightCompleteIds = <String>{};
  final Set<String> _inFlightUndoIds = <String>{};

  DeadlineRepository get _repository => ref.read(deadlineRepositoryProvider);

  @override
  Future<RankedNextResponse> build() async {
    final userId = ref.watch(
      authControllerProvider.select((state) => state.user?.id),
    );
    _accountEpoch++;
    _inFlightCompleteIds.clear();
    _inFlightUndoIds.clear();
    if (userId == null) {
      return const RankedNextResponse(rankedDeadlines: [], overdueCount: 0);
    }
    return _repository.getNext();
  }

  Future<void> refresh() async {
    final epoch = _accountEpoch;
    final userId = ref.read(authControllerProvider).user?.id;
    if (userId == null) {
      state = const AsyncData(
        RankedNextResponse(rankedDeadlines: [], overdueCount: 0),
      );
      return;
    }
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() => _repository.getNext());
    if (epoch != _accountEpoch) return;
    final data = result.asData?.value;
    if (data != null && _inFlightCompleteIds.isNotEmpty) {
      final filtered = data.rankedDeadlines
          .where((item) => !_inFlightCompleteIds.contains(item.deadline.id))
          .toList();
      state = AsyncData(
        RankedNextResponse(
          rankedDeadlines: filtered,
          overdueCount: filtered.where((item) => item.isOverdue).length,
          optimisticCompletedDelta: _inFlightCompleteIds.length,
        ),
      );
      return;
    }
    state = result;
  }

  /// Optimistically removes [deadlineId] from the ranked list and marks it completed.
  ///
  /// Concurrency & account-epoch safe (M-01 / R2-M-01 / R2-L-01):
  /// - Ignores duplicate in-flight requests for the same [deadlineId].
  /// - Aborts without mutating state or new-account guards if the account changes mid-flight.
  /// - Rolls back only when PATCH itself fails; preserves optimistic removal if the
  ///   subsequent GET `/deadlines/next` refresh fails transiently.
  Future<String?> completeDeadline(String deadlineId) async {
    if (_inFlightCompleteIds.contains(deadlineId)) {
      return null;
    }

    final epoch = _accountEpoch;
    _inFlightCompleteIds.add(deadlineId);
    RankedDeadlineModel? removedItem;

    final current = state.asData?.value;
    if (current != null) {
      for (final item in current.rankedDeadlines) {
        if (item.deadline.id == deadlineId) {
          removedItem = item;
          break;
        }
      }
      if (removedItem != null) {
        final remaining = current.rankedDeadlines
            .where((item) => item.deadline.id != deadlineId)
            .toList();
        state = AsyncData(
          RankedNextResponse(
            rankedDeadlines: remaining,
            overdueCount: remaining.where((item) => item.isOverdue).length,
            optimisticCompletedDelta: _inFlightCompleteIds.length,
          ),
        );
      }
    }

    // Step 1: Server PATCH — only a PATCH failure triggers per-item rollback.
    try {
      await _repository.update(deadlineId, status: 'completed');
    } on ApiException catch (err) {
      if (epoch != _accountEpoch) return null;
      _inFlightCompleteIds.remove(deadlineId);
      _restoreFailedItem(removedItem);
      return err.message;
    } catch (_) {
      if (epoch != _accountEpoch) return null;
      _inFlightCompleteIds.remove(deadlineId);
      _restoreFailedItem(removedItem);
      return 'Unable to complete deadline. Please try again.';
    }

    if (epoch != _accountEpoch) return null;
    _inFlightCompleteIds.remove(deadlineId);

    // Step 2: Authoritative GET refresh — never roll back an already-completed task.
    try {
      final fresh = await _repository.getNext();
      if (epoch != _accountEpoch) return null;
      final filtered = _inFlightCompleteIds.isEmpty
          ? fresh.rankedDeadlines
          : fresh.rankedDeadlines
              .where((item) => !_inFlightCompleteIds.contains(item.deadline.id))
              .toList();
      state = AsyncData(
        RankedNextResponse(
          rankedDeadlines: filtered,
          overdueCount: filtered.where((item) => item.isOverdue).length,
          optimisticCompletedDelta: _inFlightCompleteIds.length,
        ),
      );
    } catch (_) {
      if (epoch != _accountEpoch) return null;
      final latest = state.asData?.value;
      if (latest != null) {
        state = AsyncData(
          RankedNextResponse(
            rankedDeadlines: latest.rankedDeadlines,
            overdueCount: latest.overdueCount,
            optimisticCompletedDelta: _inFlightCompleteIds.length,
          ),
        );
      }
    }

    if (epoch != _accountEpoch) return null;
    ref.invalidate(deadlinesListProvider);
    return null;
  }

  void _restoreFailedItem(RankedDeadlineModel? failedItem) {
    if (failedItem == null) return;
    final latest = state.asData?.value;
    if (latest == null) return;

    final alreadyPresent = latest.rankedDeadlines
        .any((item) => item.deadline.id == failedItem.deadline.id);
    if (alreadyPresent) return;

    final restored = [...latest.rankedDeadlines, failedItem]
      ..sort((a, b) => a.urgencyRank.compareTo(b.urgencyRank));
    state = AsyncData(
      RankedNextResponse(
        rankedDeadlines: restored,
        overdueCount: restored.where((item) => item.isOverdue).length,
        optimisticCompletedDelta: _inFlightCompleteIds.length,
      ),
    );
  }

  /// Re-activates a recently completed deadline (5-second Undo SnackBar).
  ///
  /// Concurrency & account-epoch safe (M-02 / R2-M-01): ignores duplicate
  /// in-flight Undo requests, filters out concurrently completing tasks, and
  /// never mutates state or clears a new account's guards after an account switch.
  Future<String?> undoCompleteDeadline(String deadlineId) async {
    if (_inFlightUndoIds.contains(deadlineId)) {
      return null;
    }

    final epoch = _accountEpoch;
    _inFlightUndoIds.add(deadlineId);
    try {
      await _repository.update(deadlineId, status: 'active');
      if (epoch != _accountEpoch) return null;

      final fresh = await _repository.getNext();
      if (epoch != _accountEpoch) return null;

      final filtered = _inFlightCompleteIds.isEmpty
          ? fresh.rankedDeadlines
          : fresh.rankedDeadlines
              .where((item) => !_inFlightCompleteIds.contains(item.deadline.id))
              .toList();
      state = AsyncData(
        RankedNextResponse(
          rankedDeadlines: filtered,
          overdueCount: filtered.where((item) => item.isOverdue).length,
          optimisticCompletedDelta: _inFlightCompleteIds.length,
        ),
      );
      ref.invalidate(deadlinesListProvider);
      return null;
    } on ApiException catch (err) {
      if (epoch != _accountEpoch) return null;
      return err.message;
    } catch (_) {
      if (epoch != _accountEpoch) return null;
      return 'Unable to undo completion. Please try again.';
    } finally {
      if (epoch == _accountEpoch) {
        _inFlightUndoIds.remove(deadlineId);
      }
    }
  }
}

final deadlinesListProvider =
    FutureProvider.family<List<DeadlineModel>, DeadlineListFilter>(
  (ref, filter) async {
    final userId = ref.watch(
      authControllerProvider.select((state) => state.user?.id),
    );
    if (userId == null) {
      return const [];
    }
    final repository = ref.watch(deadlineRepositoryProvider);
    return repository.list(status: filter.status, subject: filter.subject);
  },
);

enum CaptureStep { idle, parsing, previewReady, saving, saved }

class TaskCaptureState {
  const TaskCaptureState({
    this.step = CaptureStep.idle,
    this.rawText = '',
    this.preview,
    this.lastSavedResult,
    this.errorMessage,
    this.fieldErrors = const {},
  });

  final CaptureStep step;
  final String rawText;
  final ParsedDeadlinePreview? preview;
  final CreateDeadlineResult? lastSavedResult;
  final String? errorMessage;
  final Map<String, String> fieldErrors;

  bool get isBusy => step == CaptureStep.parsing || step == CaptureStep.saving;

  TaskCaptureState copyWith({
    CaptureStep? step,
    String? rawText,
    ParsedDeadlinePreview? preview,
    bool clearPreview = false,
    CreateDeadlineResult? lastSavedResult,
    bool clearLastSaved = false,
    String? errorMessage,
    bool clearError = false,
    Map<String, String>? fieldErrors,
  }) {
    return TaskCaptureState(
      step: step ?? this.step,
      rawText: rawText ?? this.rawText,
      preview: clearPreview ? null : (preview ?? this.preview),
      lastSavedResult:
          clearLastSaved ? null : (lastSavedResult ?? this.lastSavedResult),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      fieldErrors: clearError ? const {} : (fieldErrors ?? this.fieldErrors),
    );
  }
}

final taskCaptureControllerProvider =
    NotifierProvider<TaskCaptureController, TaskCaptureState>(
  TaskCaptureController.new,
);

class TaskCaptureController extends Notifier<TaskCaptureState> {
  int _accountEpoch = 0;

  @override
  TaskCaptureState build() {
    // Watch authenticated user identity so logout / account switch immediately
    // resets any draft/preview and invalidates in-flight parse/save requests.
    ref.watch(authControllerProvider.select((s) => s.user?.id));
    _accountEpoch++;
    return const TaskCaptureState();
  }

  DeadlineRepository get _repository => ref.read(deadlineRepositoryProvider);

  bool _isStaleAccount(int epoch, String? capturedUserId) {
    if (epoch != _accountEpoch) return true;
    return ref.read(authControllerProvider).user?.id != capturedUserId;
  }

  /// Calls `POST /deadlines/parse` without saving to PostgreSQL (mandatory preview step).
  Future<bool> parseText(String text, {String? timezone}) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      state = state.copyWith(
        step: CaptureStep.idle,
        errorMessage: 'Enter a task or deadline first.',
      );
      return false;
    }
    if (state.isBusy) return false;

    final epoch = _accountEpoch;
    final capturedUserId = ref.read(authControllerProvider).user?.id;
    state = state.copyWith(
      step: CaptureStep.parsing,
      rawText: trimmed,
      clearError: true,
      clearLastSaved: true,
    );

    try {
      final preview = await _repository.parse(text: trimmed, timezone: timezone);
      if (_isStaleAccount(epoch, capturedUserId)) return false;
      state = state.copyWith(
        step: CaptureStep.previewReady,
        preview: preview,
      );
      return true;
    } on ApiException catch (err) {
      if (_isStaleAccount(epoch, capturedUserId)) return false;
      state = state.copyWith(
        step: state.preview != null ? CaptureStep.previewReady : CaptureStep.idle,
        errorMessage: err.message,
        fieldErrors: err.fieldErrors,
      );
      return false;
    } catch (_) {
      if (_isStaleAccount(epoch, capturedUserId)) return false;
      state = state.copyWith(
        step: state.preview != null ? CaptureStep.previewReady : CaptureStep.idle,
        errorMessage: 'Unable to parse deadline. Please try again.',
      );
      return false;
    }
  }

  /// Explicitly saves the confirmed preview via `POST /deadlines`.
  Future<CreateDeadlineResult?> confirmAndSave({
    required String title,
    String? subject,
    DateTime? dueAt,
    bool hasDueTime = true,
    double? effortHours,
  }) async {
    if (state.isBusy) return null;

    final epoch = _accountEpoch;
    final capturedUserId = ref.read(authControllerProvider).user?.id;
    state = state.copyWith(step: CaptureStep.saving, clearError: true);

    try {
      final result = await _repository.create(
        title: title,
        subject: subject,
        dueAt: dueAt,
        hasDueTime: hasDueTime,
        effortHours: effortHours,
      );
      if (_isStaleAccount(epoch, capturedUserId)) return null;
      state = state.copyWith(
        step: CaptureStep.saved,
        lastSavedResult: result,
      );
      ref.invalidate(rankedDeadlinesProvider);
      ref.invalidate(deadlinesListProvider);
      return result;
    } on ApiException catch (err) {
      if (_isStaleAccount(epoch, capturedUserId)) return null;
      state = state.copyWith(
        step: CaptureStep.previewReady,
        errorMessage: err.message,
        fieldErrors: err.fieldErrors,
      );
      return null;
    } catch (_) {
      if (_isStaleAccount(epoch, capturedUserId)) return null;
      state = state.copyWith(
        step: CaptureStep.previewReady,
        errorMessage: 'Unable to save deadline. Please try again.',
      );
      return null;
    }
  }

  void clearError() {
    if (state.errorMessage == null && state.fieldErrors.isEmpty) return;
    state = state.copyWith(clearError: true);
  }

  void reset() {
    state = const TaskCaptureState();
  }
}

/// Active tab inside Stitch Screen `13 — Study Planner`.
enum PlannerTab { upcoming, overdue, completed }

final plannerTabProvider =
    NotifierProvider<PlannerTabNotifier, PlannerTab>(PlannerTabNotifier.new);

class PlannerTabNotifier extends Notifier<PlannerTab> {
  @override
  PlannerTab build() {
    ref.watch(authControllerProvider.select((s) => s.user?.id));
    return PlannerTab.upcoming;
  }

  void select(PlannerTab tab) {
    state = tab;
  }
}

/// Result returned by [DeadlineMutationController] for edit/reschedule & delete.
class DeadlineMutationResult {
  const DeadlineMutationResult._({
    required this.succeeded,
    this.ignored = false,
    this.errorMessage,
    this.fieldErrors = const {},
  });

  const DeadlineMutationResult.ok() : this._(succeeded: true);

  const DeadlineMutationResult.ignored()
      : this._(succeeded: false, ignored: true);

  const DeadlineMutationResult.failure({
    required String message,
    Map<String, String> fieldErrors = const {},
  }) : this._(
          succeeded: false,
          errorMessage: message,
          fieldErrors: fieldErrors,
        );

  final bool succeeded;
  final bool ignored;
  final String? errorMessage;
  final Map<String, String> fieldErrors;
}

final deadlineMutationControllerProvider =
    NotifierProvider<DeadlineMutationController, int>(
  DeadlineMutationController.new,
);

/// Account-isolated, concurrency-safe controller for `PATCH` (edit/reschedule)
/// and `DELETE` deadline mutations from Study Planner (`13`).
///
/// Completion and 5-second Undo remain owned by [RankedDeadlinesNotifier] so
/// Home Dashboard and Study Planner share a single source of truth with zero
/// conflicting mutation states.
class DeadlineMutationController extends Notifier<int> {
  int _accountEpoch = 0;
  final Set<String> _inFlightUpdateIds = <String>{};
  final Set<String> _inFlightDeleteIds = <String>{};

  @override
  int build() {
    ref.watch(authControllerProvider.select((s) => s.user?.id));
    _accountEpoch++;
    _inFlightUpdateIds.clear();
    _inFlightDeleteIds.clear();
    return _accountEpoch;
  }

  DeadlineRepository get _repository => ref.read(deadlineRepositoryProvider);

  bool _isStaleAccount(int epoch, String? capturedUserId) {
    if (epoch != _accountEpoch) return true;
    return ref.read(authControllerProvider).user?.id != capturedUserId;
  }

  bool isMutating(String deadlineId) =>
      _inFlightUpdateIds.contains(deadlineId) ||
      _inFlightDeleteIds.contains(deadlineId);

  Future<DeadlineMutationResult> updateDeadline(
    String id, {
    String? title,
    String? subject,
    bool clearSubject = false,
    DateTime? dueAt,
    bool clearDueAt = false,
    bool? hasDueTime,
    double? effortHours,
    bool clearEffortHours = false,
  }) async {
    if (_inFlightUpdateIds.contains(id) || _inFlightDeleteIds.contains(id)) {
      return const DeadlineMutationResult.ignored();
    }

    final epoch = _accountEpoch;
    final capturedUserId = ref.read(authControllerProvider).user?.id;
    _inFlightUpdateIds.add(id);

    try {
      await _repository.update(
        id,
        title: title,
        subject: subject,
        clearSubject: clearSubject,
        dueAt: dueAt,
        clearDueAt: clearDueAt,
        hasDueTime: hasDueTime,
        effortHours: effortHours,
        clearEffortHours: clearEffortHours,
      );
      if (_isStaleAccount(epoch, capturedUserId)) {
        return const DeadlineMutationResult.ignored();
      }
      ref.invalidate(rankedDeadlinesProvider);
      ref.invalidate(deadlinesListProvider);
      return const DeadlineMutationResult.ok();
    } on ApiException catch (err) {
      if (_isStaleAccount(epoch, capturedUserId)) {
        return const DeadlineMutationResult.ignored();
      }
      return DeadlineMutationResult.failure(
        message: err.message,
        fieldErrors: err.fieldErrors,
      );
    } catch (_) {
      if (_isStaleAccount(epoch, capturedUserId)) {
        return const DeadlineMutationResult.ignored();
      }
      return const DeadlineMutationResult.failure(
        message: 'Unable to update deadline. Please try again.',
      );
    } finally {
      if (!_isStaleAccount(epoch, capturedUserId)) {
        _inFlightUpdateIds.remove(id);
      }
    }
  }

  Future<DeadlineMutationResult> deleteDeadline(String id) async {
    if (_inFlightDeleteIds.contains(id) || _inFlightUpdateIds.contains(id)) {
      return const DeadlineMutationResult.ignored();
    }

    final epoch = _accountEpoch;
    final capturedUserId = ref.read(authControllerProvider).user?.id;
    _inFlightDeleteIds.add(id);

    try {
      await _repository.delete(id);
      if (_isStaleAccount(epoch, capturedUserId)) {
        return const DeadlineMutationResult.ignored();
      }
      ref.invalidate(rankedDeadlinesProvider);
      ref.invalidate(deadlinesListProvider);
      return const DeadlineMutationResult.ok();
    } on ApiException catch (err) {
      if (_isStaleAccount(epoch, capturedUserId)) {
        return const DeadlineMutationResult.ignored();
      }
      return DeadlineMutationResult.failure(message: err.message);
    } catch (_) {
      if (_isStaleAccount(epoch, capturedUserId)) {
        return const DeadlineMutationResult.ignored();
      }
      return const DeadlineMutationResult.failure(
        message: 'Unable to delete deadline. Please try again.',
      );
    } finally {
      if (!_isStaleAccount(epoch, capturedUserId)) {
        _inFlightDeleteIds.remove(id);
      }
    }
  }
}
