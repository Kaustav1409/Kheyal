import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/kheyal_colors.dart';
import '../../../../core/theme/kheyal_spacing.dart';
import '../../../../core/utils/date_format_utils.dart';
import '../../../../core/widgets/kheyal_button.dart';
import '../../../../core/widgets/kheyal_error_banner.dart';
import '../../data/deadline_model.dart';
import '../../providers/deadlines_providers.dart';
import 'parse_preview_card.dart';

/// Outcome returned when [DeadlineEditSheet] closes.
enum DeadlineEditOutcome { unchanged, saved, deleted }

/// Typed result returned by [DeadlineEditSheet], carrying [savedTitle] when
/// [outcome] is [DeadlineEditOutcome.saved] so confirmation feedback shows the
/// newly saved title rather than the pre-edit title (PD-M24-01).
class DeadlineEditResult {
  const DeadlineEditResult({
    required this.outcome,
    this.savedTitle,
  });

  final DeadlineEditOutcome outcome;
  final String? savedTitle;
}

/// Pure changed-fields diff between an existing [DeadlineModel] and edited draft.
///
/// Prevents sending an empty `{}` `PATCH` when the user taps Save without
/// modifying any field (matching `updateDeadlineSchema`'s `>= 1 field` rule).
class DeadlineEditDiff {
  const DeadlineEditDiff({
    this.title,
    this.subject,
    this.clearSubject = false,
    this.dueAt,
    this.clearDueAt = false,
    this.hasDueTime,
    this.effortHours,
    this.clearEffortHours = false,
  });

  final String? title;
  final String? subject;
  final bool clearSubject;
  final DateTime? dueAt;
  final bool clearDueAt;
  final bool? hasDueTime;
  final double? effortHours;
  final bool clearEffortHours;

  bool get hasChanges =>
      title != null ||
      subject != null ||
      clearSubject ||
      dueAt != null ||
      clearDueAt ||
      hasDueTime != null ||
      effortHours != null ||
      clearEffortHours;

  static DeadlineEditDiff compute({
    required DeadlineModel original,
    required String draftTitle,
    required String? draftSubject,
    required DateTime? draftDueAt,
    required bool draftHasDueTime,
    required double? draftEffortHours,
  }) {
    final normOrigTitle = original.title.trim();
    final normDraftTitle = draftTitle.trim();
    final changedTitle =
        normDraftTitle != normOrigTitle ? normDraftTitle : null;

    final normOrigSubject = (original.subject?.trim().isEmpty ?? true)
        ? null
        : original.subject!.trim();
    final normDraftSubject = (draftSubject?.trim().isEmpty ?? true)
        ? null
        : draftSubject!.trim();
    final bool clearSubject =
        normOrigSubject != null && normDraftSubject == null;
    final String? changedSubject =
        (!clearSubject && normDraftSubject != normOrigSubject)
            ? normDraftSubject
            : null;

    final origDueUtc = original.dueAt?.toUtc();
    final draftDueUtc = draftDueAt?.toUtc();
    final bool dueChanged = origDueUtc != draftDueUtc;
    final bool clearDueAt = origDueUtc != null && draftDueUtc == null;
    final DateTime? changedDueAt =
        (!clearDueAt && dueChanged) ? draftDueAt : null;

    final effectiveOrigHasDueTime =
        original.dueAt != null ? original.hasDueTime : false;
    final effectiveDraftHasDueTime =
        draftDueAt != null ? draftHasDueTime : false;
    final bool? changedHasDueTime =
        effectiveDraftHasDueTime != effectiveOrigHasDueTime
            ? effectiveDraftHasDueTime
            : null;

    final bool effortChanged = original.effortHours != draftEffortHours;
    final bool clearEffortHours =
        original.effortHours != null && draftEffortHours == null;
    final double? changedEffortHours =
        (!clearEffortHours && effortChanged) ? draftEffortHours : null;

    return DeadlineEditDiff(
      title: changedTitle,
      subject: changedSubject,
      clearSubject: clearSubject,
      dueAt: changedDueAt,
      clearDueAt: clearDueAt,
      hasDueTime: changedHasDueTime,
      effortHours: changedEffortHours,
      clearEffortHours: clearEffortHours,
    );
  }
}

/// Modal bottom sheet for editing, rescheduling, or deleting a deadline.
class DeadlineEditSheet extends ConsumerStatefulWidget {
  const DeadlineEditSheet({
    super.key,
    required this.deadline,
  });

  final DeadlineModel deadline;

  static Future<DeadlineEditResult?> show(
    BuildContext context, {
    required DeadlineModel deadline,
  }) {
    return showModalBottomSheet<DeadlineEditResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: KheyalColors.surfaceLowest,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(KheyalSpacing.radiusLg),
        ),
      ),
      builder: (_) => DeadlineEditSheet(deadline: deadline),
    );
  }

  @override
  ConsumerState<DeadlineEditSheet> createState() => _DeadlineEditSheetState();
}

class _DeadlineEditSheetState extends ConsumerState<DeadlineEditSheet> {
  static const List<double> _quickEfforts = [0.5, 1, 2, 3, 4];

  late final TextEditingController _titleController;
  late final TextEditingController _subjectController;
  late final TextEditingController _effortController;

  DateTime? _dueAt;
  bool _hasDueTime = false;
  bool _isSaving = false;
  bool _isDeleting = false;
  String? _errorMessage;
  Map<String, String> _serverFieldErrors = const {};
  String? _titleError;
  String? _subjectError;
  String? _effortError;

  bool get _isBusy => _isSaving || _isDeleting;

  @override
  void initState() {
    super.initState();
    final d = widget.deadline;
    _titleController = TextEditingController(text: d.title);
    _subjectController = TextEditingController(text: d.subject ?? '');
    _effortController = TextEditingController(
      text: d.effortHours != null ? _formatEffortInput(d.effortHours!) : '',
    );
    _dueAt = d.dueAt?.toLocal();
    _hasDueTime = d.dueAt != null ? d.hasDueTime : false;
  }

  static String _formatEffortInput(double hours) {
    if (hours == hours.roundToDouble()) {
      return hours.toInt().toString();
    }
    return hours.toString();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _subjectController.dispose();
    _effortController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    if (_isBusy) return;
    final now = DateTime.now();
    final initial = _dueAt?.toLocal() ?? now;
    final firstDate = DateTime(now.year - 1, 1, 1);
    final lastDate = DateTime(now.year + 5, 12, 31);
    final clampedInitial = initial.isBefore(firstDate)
        ? firstDate
        : (initial.isAfter(lastDate) ? lastDate : initial);

    final picked = await showDatePicker(
      context: context,
      initialDate: clampedInitial,
      firstDate: firstDate,
      lastDate: lastDate,
    );
    if (picked == null || !mounted) return;

    final resolved = ParsePreviewCard.resolvePickedDate(
      pickedDate: picked,
      currentDueAt: _dueAt,
      currentHasDueTime: _hasDueTime,
    );
    setState(() {
      _dueAt = resolved.dueAt;
      _hasDueTime = resolved.hasDueTime;
      _errorMessage = null;
    });
  }

  Future<void> _pickTime() async {
    if (_isBusy) return;
    final initial = _dueAt != null
        ? TimeOfDay.fromDateTime(_dueAt!.toLocal())
        : const TimeOfDay(hour: 17, minute: 0);

    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
    );
    if (picked == null || !mounted) return;

    final resolved = ParsePreviewCard.resolvePickedTime(
      pickedTime: picked,
      currentDueAt: _dueAt,
    );
    setState(() {
      _dueAt = resolved.dueAt;
      _hasDueTime = resolved.hasDueTime;
      _errorMessage = null;
    });
  }

  void _toggleEndOfDay(bool useEndOfDay) {
    if (_isBusy || _dueAt == null) return;
    final resolved = ParsePreviewCard.resolveEndOfDayToggle(
      useEndOfDay: useEndOfDay,
      currentDueAt: _dueAt!,
    );
    setState(() {
      _dueAt = resolved.dueAt;
      _hasDueTime = resolved.hasDueTime;
      _errorMessage = null;
    });
  }

  void _clearDueDate() {
    if (_isBusy) return;
    setState(() {
      _dueAt = null;
      _hasDueTime = false;
      _errorMessage = null;
    });
  }

  void _selectEffortChip(double hours) {
    if (_isBusy) return;
    setState(() {
      _effortController.text = _formatEffortInput(hours);
      _effortError = null;
      _errorMessage = null;
    });
  }

  void _clearEffort() {
    if (_isBusy) return;
    setState(() {
      _effortController.clear();
      _effortError = null;
      _errorMessage = null;
    });
  }

  Future<void> _handleSave() async {
    if (_isBusy) return;

    final title = _titleController.text.trim();
    final subjectRaw = _subjectController.text.trim();
    final effortRaw = _effortController.text.trim();

    String? titleErr;
    if (title.isEmpty) {
      titleErr = 'Title is required.';
    } else if (title.length > 255) {
      titleErr = 'Title cannot exceed 255 characters.';
    }

    String? subjectErr;
    if (subjectRaw.length > 100) {
      subjectErr = 'Subject cannot exceed 100 characters.';
    }

    String? effortErr;
    double? parsedEffort;
    if (effortRaw.isNotEmpty) {
      final value = double.tryParse(effortRaw);
      if (value == null || !value.isFinite || value <= 0) {
        effortErr = 'Enter a positive number of hours.';
      } else if (value > 1000) {
        effortErr = 'Effort cannot exceed 1000 hours.';
      } else {
        parsedEffort = value;
      }
    }

    setState(() {
      _titleError = titleErr;
      _subjectError = subjectErr;
      _effortError = effortErr;
      _errorMessage = null;
      _serverFieldErrors = const {};
    });

    if (titleErr != null || subjectErr != null || effortErr != null) {
      return;
    }

    final diff = DeadlineEditDiff.compute(
      original: widget.deadline,
      draftTitle: title,
      draftSubject: subjectRaw.isEmpty ? null : subjectRaw,
      draftDueAt: _dueAt,
      draftHasDueTime: _hasDueTime,
      draftEffortHours: parsedEffort,
    );

    if (!diff.hasChanges) {
      if (mounted) {
        Navigator.of(context).pop(
          const DeadlineEditResult(outcome: DeadlineEditOutcome.unchanged),
        );
      }
      return;
    }

    setState(() => _isSaving = true);
    final result = await ref
        .read(deadlineMutationControllerProvider.notifier)
        .updateDeadline(
          widget.deadline.id,
          title: diff.title,
          subject: diff.subject,
          clearSubject: diff.clearSubject,
          dueAt: diff.dueAt,
          clearDueAt: diff.clearDueAt,
          hasDueTime: diff.hasDueTime,
          effortHours: diff.effortHours,
          clearEffortHours: diff.clearEffortHours,
        );

    if (!mounted) return;
    if (result.succeeded) {
      Navigator.of(context).pop(
        DeadlineEditResult(
          outcome: DeadlineEditOutcome.saved,
          savedTitle: title,
        ),
      );
      return;
    }
    if (result.ignored) {
      setState(() => _isSaving = false);
      return;
    }
    setState(() {
      _isSaving = false;
      _errorMessage = result.errorMessage;
      _serverFieldErrors = result.fieldErrors;
    });
  }

  Future<void> _handleDelete() async {
    if (_isBusy) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete deadline?'),
        content: Text(
          'Delete "${widget.deadline.title}"? This cancels any pending reminders and cannot be undone.',
        ),
        actions: [
          TextButton(
            key: const ValueKey('delete_cancel_button'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('delete_confirm_button'),
            style: FilledButton.styleFrom(
              backgroundColor: KheyalColors.error,
              foregroundColor: KheyalColors.onError,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() {
      _isDeleting = true;
      _errorMessage = null;
    });

    final result = await ref
        .read(deadlineMutationControllerProvider.notifier)
        .deleteDeadline(widget.deadline.id);

    if (!mounted) return;
    if (result.succeeded) {
      Navigator.of(context).pop(
        const DeadlineEditResult(outcome: DeadlineEditOutcome.deleted),
      );
      return;
    }
    if (result.ignored) {
      setState(() => _isDeleting = false);
      return;
    }
    setState(() {
      _isDeleting = false;
      _errorMessage = result.errorMessage;
    });
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final viewInsets = MediaQuery.of(context).viewInsets;
    final effectiveTitleError = _titleError ?? _serverFieldErrors['title'];
    final effectiveSubjectError =
        _subjectError ?? _serverFieldErrors['subject'];
    final effectiveEffortError =
        _effortError ?? _serverFieldErrors['effortHours'];
    final currentEffort = double.tryParse(_effortController.text.trim());

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          KheyalSpacing.screenMargin,
          KheyalSpacing.sm + 4,
          KheyalSpacing.screenMargin,
          KheyalSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Drag handle
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: KheyalColors.outlineVariant,
                  borderRadius: BorderRadius.circular(KheyalSpacing.radiusFull),
                ),
              ),
            ),
            const SizedBox(height: KheyalSpacing.md),

            // Header
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Edit deadline',
                    style: textTheme.headlineSmall?.copyWith(
                      color: KheyalColors.onSurface,
                    ),
                  ),
                ),
                IconButton(
                  key: const ValueKey('edit_sheet_close_button'),
                  tooltip: 'Close',
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  onPressed: _isBusy
                      ? null
                      : () => Navigator.of(context).pop(
                            const DeadlineEditResult(
                              outcome: DeadlineEditOutcome.unchanged,
                            ),
                          ),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),

            if (_errorMessage != null) ...[
              const SizedBox(height: KheyalSpacing.sm),
              KheyalErrorBanner(message: _errorMessage!),
            ],

            const SizedBox(height: KheyalSpacing.md),

            // Title
            Text(
              'Task title',
              style: textTheme.labelMedium?.copyWith(
                color: KheyalColors.onSurface,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: KheyalSpacing.xs + 2),
            TextField(
              key: const ValueKey('edit_title_field'),
              controller: _titleController,
              enabled: !_isBusy,
              textInputAction: TextInputAction.next,
              onChanged: (_) {
                if (_titleError != null) setState(() => _titleError = null);
              },
              decoration: InputDecoration(
                hintText: 'Task title',
                errorText: effectiveTitleError,
              ),
            ),

            const SizedBox(height: KheyalSpacing.md),

            // Subject
            Text(
              'Subject (optional)',
              style: textTheme.labelMedium?.copyWith(
                color: KheyalColors.onSurface,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: KheyalSpacing.xs + 2),
            TextField(
              key: const ValueKey('edit_subject_field'),
              controller: _subjectController,
              enabled: !_isBusy,
              textInputAction: TextInputAction.next,
              onChanged: (_) {
                if (_subjectError != null) setState(() => _subjectError = null);
              },
              decoration: InputDecoration(
                hintText: 'e.g. DBMS, CN, Algorithms',
                errorText: effectiveSubjectError,
              ),
            ),

            const SizedBox(height: KheyalSpacing.md),

            // Due date & time section
            Container(
              padding: const EdgeInsets.all(KheyalSpacing.sm + 4),
              decoration: BoxDecoration(
                color: KheyalColors.surfaceLow,
                borderRadius: BorderRadius.circular(KheyalSpacing.radiusMd),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Due date & time',
                    style: textTheme.labelMedium?.copyWith(
                      color: KheyalColors.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    KheyalDateUtils.formatDueDate(
                      _dueAt,
                      hasDueTime: _hasDueTime,
                    ),
                    key: const ValueKey('edit_due_summary'),
                    style: textTheme.titleMedium?.copyWith(
                      color: KheyalColors.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: KheyalSpacing.sm),
                  Wrap(
                    spacing: KheyalSpacing.xs + 2,
                    runSpacing: KheyalSpacing.xs + 2,
                    children: [
                      OutlinedButton.icon(
                        key: const ValueKey('edit_pick_date_button'),
                        onPressed: _isBusy ? null : _pickDate,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(48, 48),
                        ),
                        icon: const Icon(Icons.event_outlined, size: 16),
                        label: Text(
                          _dueAt == null ? 'Set date' : 'Change date',
                        ),
                      ),
                      OutlinedButton.icon(
                        key: const ValueKey('edit_pick_time_button'),
                        onPressed: _isBusy ? null : _pickTime,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(48, 48),
                        ),
                        icon: const Icon(Icons.access_time_rounded, size: 16),
                        label: Text(
                          _hasDueTime && _dueAt != null
                              ? 'Change time'
                              : 'Set time',
                        ),
                      ),
                      if (_dueAt != null)
                        OutlinedButton.icon(
                          key: const ValueKey('edit_clear_due_button'),
                          onPressed: _isBusy ? null : _clearDueDate,
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(48, 48),
                          ),
                          icon: const Icon(Icons.close_rounded, size: 16),
                          label: const Text('Clear'),
                        ),
                    ],
                  ),
                  if (_dueAt != null) ...[
                    const SizedBox(height: KheyalSpacing.xs),
                    InkWell(
                      key: const ValueKey('edit_end_of_day_toggle'),
                      borderRadius: BorderRadius.circular(
                        KheyalSpacing.radiusSm,
                      ),
                      onTap: _isBusy ? null : () => _toggleEndOfDay(_hasDueTime),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Row(
                          children: [
                            Checkbox(
                              value: !_hasDueTime,
                              onChanged: _isBusy
                                  ? null
                                  : (val) => _toggleEndOfDay(val ?? false),
                              visualDensity: VisualDensity.compact,
                              activeColor: KheyalColors.primary,
                            ),
                            Expanded(
                              child: Text(
                                'End of day (11:59 PM)',
                                style: textTheme.bodySmall?.copyWith(
                                  color: KheyalColors.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: KheyalSpacing.md),

            // Effort hours
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Estimated effort (hours, optional)',
                    style: textTheme.labelMedium?.copyWith(
                      color: KheyalColors.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (_effortController.text.isNotEmpty)
                  TextButton(
                    key: const ValueKey('edit_clear_effort_button'),
                    onPressed: _isBusy ? null : _clearEffort,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    child: const Text('Clear'),
                  ),
              ],
            ),
            Wrap(
              spacing: KheyalSpacing.xs + 2,
              runSpacing: KheyalSpacing.xs + 2,
              children: [
                for (final hours in _quickEfforts)
                  ChoiceChip(
                    label: Text('${_formatEffortInput(hours)}h'),
                    selected: currentEffort == hours,
                    selectedColor: KheyalColors.primaryFixed,
                    onSelected:
                        _isBusy ? null : (_) => _selectEffortChip(hours),
                  ),
              ],
            ),
            const SizedBox(height: KheyalSpacing.sm),
            TextField(
              key: const ValueKey('edit_effort_field'),
              controller: _effortController,
              enabled: !_isBusy,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() => _effortError = null),
              decoration: InputDecoration(
                hintText: 'Custom hours (e.g. 2.5)',
                errorText: effectiveEffortError,
              ),
            ),

            const SizedBox(height: KheyalSpacing.lg),

            // Save Changes CTA
            KheyalButton(
              key: const ValueKey('edit_save_button'),
              label: 'Save changes',
              isLoading: _isSaving,
              onPressed: _isBusy ? null : _handleSave,
            ),

            const SizedBox(height: KheyalSpacing.sm),

            // Destructive Delete button (opens confirmation dialog)
            OutlinedButton.icon(
              key: const ValueKey('edit_delete_button'),
              onPressed: _isBusy ? null : _handleDelete,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(double.infinity, 48),
                foregroundColor: KheyalColors.error,
                side: const BorderSide(color: KheyalColors.error),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(KheyalSpacing.radiusLg),
                ),
              ),
              icon: _isDeleting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: KheyalColors.error,
                      ),
                    )
                  : const Icon(Icons.delete_outline_rounded, size: 20),
              label: Text(_isDeleting ? 'Deleting...' : 'Delete deadline'),
            ),
          ],
        ),
      ),
    );
  }
}
