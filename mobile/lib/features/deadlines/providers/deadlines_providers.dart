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
  final Set<String> _inFlightCompleteIds = <String>{};

  DeadlineRepository get _repository => ref.read(deadlineRepositoryProvider);

  @override
  Future<RankedNextResponse> build() async {
    _inFlightCompleteIds.clear();
    return _repository.getNext();
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => _repository.getNext());
  }

  /// Optimistically removes [deadlineId] from the ranked list and marks it completed.
  ///
  /// Concurrency-safe (L-01): ignores duplicate in-flight requests for the same
  /// [deadlineId], preserves other concurrent successful completions, and rolls
  /// back only the failed task if the server request fails.
  Future<String?> completeDeadline(String deadlineId) async {
    if (_inFlightCompleteIds.contains(deadlineId)) {
      return null;
    }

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
          ),
        );
      }
    }

    try {
      await _repository.update(deadlineId, status: 'completed');
      _inFlightCompleteIds.remove(deadlineId);

      // Refresh authoritative ranking from server without re-introducing
      // any other tasks that are still mid-flight.
      final fresh = await _repository.getNext();
      final filtered = _inFlightCompleteIds.isEmpty
          ? fresh.rankedDeadlines
          : fresh.rankedDeadlines
              .where((item) => !_inFlightCompleteIds.contains(item.deadline.id))
              .toList();
      state = AsyncData(
        RankedNextResponse(
          rankedDeadlines: filtered,
          overdueCount: filtered.where((item) => item.isOverdue).length,
        ),
      );
      ref.invalidate(deadlinesListProvider);
      return null;
    } on ApiException catch (err) {
      _inFlightCompleteIds.remove(deadlineId);
      _restoreFailedItem(removedItem);
      return err.message;
    } catch (_) {
      _inFlightCompleteIds.remove(deadlineId);
      _restoreFailedItem(removedItem);
      return 'Unable to complete deadline. Please try again.';
    }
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
      ),
    );
  }

  /// Re-activates a recently completed deadline (5-second Undo SnackBar).
  Future<String?> undoCompleteDeadline(String deadlineId) async {
    try {
      await _repository.update(deadlineId, status: 'active');
      final fresh = await _repository.getNext();
      state = AsyncData(fresh);
      ref.invalidate(deadlinesListProvider);
      return null;
    } on ApiException catch (err) {
      return err.message;
    } catch (_) {
      return 'Unable to undo completion. Please try again.';
    }
  }
}

final deadlinesListProvider =
    FutureProvider.family<List<DeadlineModel>, DeadlineListFilter>(
  (ref, filter) async {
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
  @override
  TaskCaptureState build() => const TaskCaptureState();

  DeadlineRepository get _repository => ref.read(deadlineRepositoryProvider);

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

    state = state.copyWith(
      step: CaptureStep.parsing,
      rawText: trimmed,
      clearError: true,
      clearLastSaved: true,
    );

    try {
      final preview = await _repository.parse(text: trimmed, timezone: timezone);
      state = state.copyWith(
        step: CaptureStep.previewReady,
        preview: preview,
      );
      return true;
    } on ApiException catch (err) {
      state = state.copyWith(
        step: state.preview != null ? CaptureStep.previewReady : CaptureStep.idle,
        errorMessage: err.message,
        fieldErrors: err.fieldErrors,
      );
      return false;
    } catch (_) {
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

    state = state.copyWith(step: CaptureStep.saving, clearError: true);

    try {
      final result = await _repository.create(
        title: title,
        subject: subject,
        dueAt: dueAt,
        hasDueTime: hasDueTime,
        effortHours: effortHours,
      );
      state = state.copyWith(
        step: CaptureStep.saved,
        lastSavedResult: result,
      );
      ref.invalidate(rankedDeadlinesProvider);
      ref.invalidate(deadlinesListProvider);
      return result;
    } on ApiException catch (err) {
      state = state.copyWith(
        step: CaptureStep.previewReady,
        errorMessage: err.message,
        fieldErrors: err.fieldErrors,
      );
      return null;
    } catch (_) {
      state = state.copyWith(
        step: CaptureStep.previewReady,
        errorMessage: 'Unable to save deadline. Please try again.',
      );
      return null;
    }
  }

  void reset() {
    state = const TaskCaptureState();
  }
}
