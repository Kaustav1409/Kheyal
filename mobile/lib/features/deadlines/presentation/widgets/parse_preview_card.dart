import 'package:flutter/material.dart';
import '../../../../core/theme/kheyal_colors.dart';
import '../../../../core/theme/kheyal_spacing.dart';
import '../../../../core/utils/date_format_utils.dart';
import '../../../../core/widgets/kheyal_button.dart';
import '../../../../core/widgets/kheyal_card.dart';
import '../../data/deadline_model.dart';

/// Confirmed payload emitted when the user explicitly taps "Confirm & Save".
class ConfirmedDeadlineDraft {
  const ConfirmedDeadlineDraft({
    required this.title,
    required this.hasDueTime,
    this.subject,
    this.dueAt,
    this.effortHours,
  });

  final String title;
  final String? subject;
  final DateTime? dueAt;
  final bool hasDueTime;
  final double? effortHours;
}

/// Editable preview card for Stitch Screen `07 — Smart Task Capture`.
///
/// Enforces PRD FR-01 & FR-02: displays parsed fields and English warnings
/// before any write occurs, and invokes [onConfirm] only on explicit tap.
class ParsePreviewCard extends StatefulWidget {
  const ParsePreviewCard({
    super.key,
    required this.preview,
    required this.isSaving,
    required this.onConfirm,
    required this.onStartOver,
    this.fieldErrors = const {},
  });

  final ParsedDeadlinePreview preview;
  final bool isSaving;
  final ValueChanged<ConfirmedDeadlineDraft> onConfirm;
  final VoidCallback onStartOver;
  final Map<String, String> fieldErrors;

  /// Pure date-pick helper for deterministic unit & regression testing.
  ///
  /// Preserves local clock time when [currentDueAt] had an explicit time;
  /// otherwise sets local `23:59` with `hasDueTime = false` (date-only EOD).
  static ({DateTime dueAt, bool hasDueTime}) resolvePickedDate({
    required DateTime pickedDate,
    required DateTime? currentDueAt,
    required bool currentHasDueTime,
  }) {
    if (currentDueAt != null && currentHasDueTime) {
      final local = currentDueAt.toLocal();
      return (
        dueAt: DateTime(
          pickedDate.year,
          pickedDate.month,
          pickedDate.day,
          local.hour,
          local.minute,
        ),
        hasDueTime: true,
      );
    }
    return (
      dueAt: DateTime(
        pickedDate.year,
        pickedDate.month,
        pickedDate.day,
        23,
        59,
      ),
      hasDueTime: false,
    );
  }

  /// Pure time-pick helper combining [pickedTime] with the existing local date
  /// (or today if previously undated) and marking `hasDueTime = true`.
  static ({DateTime dueAt, bool hasDueTime}) resolvePickedTime({
    required TimeOfDay pickedTime,
    required DateTime? currentDueAt,
    DateTime? now,
  }) {
    final base = (currentDueAt ?? now ?? DateTime.now()).toLocal();
    return (
      dueAt: DateTime(
        base.year,
        base.month,
        base.day,
        pickedTime.hour,
        pickedTime.minute,
      ),
      hasDueTime: true,
    );
  }

  /// Pure toggle helper switching between "End of day (11:59 PM)" and
  /// explicit clock time on [currentDueAt].
  static ({DateTime dueAt, bool hasDueTime}) resolveEndOfDayToggle({
    required bool useEndOfDay,
    required DateTime currentDueAt,
  }) {
    final local = currentDueAt.toLocal();
    if (useEndOfDay) {
      return (
        dueAt: DateTime(local.year, local.month, local.day, 23, 59),
        hasDueTime: false,
      );
    }
    return (
      dueAt: DateTime(
        local.year,
        local.month,
        local.day,
        local.hour,
        local.minute,
      ),
      hasDueTime: true,
    );
  }

  @override
  State<ParsePreviewCard> createState() => _ParsePreviewCardState();
}

class _ParsePreviewCardState extends State<ParsePreviewCard> {
  static const List<double> _quickEfforts = [0.5, 1, 2, 3, 4];

  late final TextEditingController _titleController;
  late final TextEditingController _subjectController;
  late final TextEditingController _effortController;

  DateTime? _dueAt;
  bool _hasDueTime = true;
  String? _titleError;
  String? _subjectError;
  String? _effortError;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController();
    _subjectController = TextEditingController();
    _effortController = TextEditingController();
    _syncFromPreview(widget.preview);
  }

  @override
  void didUpdateWidget(covariant ParsePreviewCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.preview, widget.preview)) {
      _syncFromPreview(widget.preview);
    }
  }

  void _syncFromPreview(ParsedDeadlinePreview preview) {
    _titleController.text = preview.title;
    _subjectController.text = preview.subject ?? '';
    _effortController.text = preview.effortHours != null
        ? _formatEffortInput(preview.effortHours!)
        : '';
    _dueAt = preview.dueAt?.toLocal();
    _hasDueTime = preview.dueAt != null ? preview.hasDueTime : false;
    _titleError = null;
    _subjectError = null;
    _effortError = null;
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
    if (widget.isSaving) return;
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
    });
  }

  Future<void> _pickTime() async {
    if (widget.isSaving) return;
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
    });
  }

  void _toggleEndOfDay(bool useEndOfDay) {
    if (widget.isSaving || _dueAt == null) return;
    final resolved = ParsePreviewCard.resolveEndOfDayToggle(
      useEndOfDay: useEndOfDay,
      currentDueAt: _dueAt!,
    );
    setState(() {
      _dueAt = resolved.dueAt;
      _hasDueTime = resolved.hasDueTime;
    });
  }

  void _clearDueDate() {
    if (widget.isSaving) return;
    setState(() {
      _dueAt = null;
      _hasDueTime = false;
    });
  }

  void _selectEffortChip(double hours) {
    if (widget.isSaving) return;
    setState(() {
      _effortController.text = _formatEffortInput(hours);
      _effortError = null;
    });
  }

  void _clearEffort() {
    if (widget.isSaving) return;
    setState(() {
      _effortController.clear();
      _effortError = null;
    });
  }

  void _handleConfirm() {
    if (widget.isSaving) return;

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
      if (value == null || value <= 0) {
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
    });

    if (titleErr != null || subjectErr != null || effortErr != null) {
      return;
    }

    widget.onConfirm(
      ConfirmedDeadlineDraft(
        title: title,
        subject: subjectRaw.isEmpty ? null : subjectRaw,
        dueAt: _dueAt,
        hasDueTime: _dueAt != null ? _hasDueTime : false,
        effortHours: parsedEffort,
      ),
    );
  }

  String _remindersSummary() {
    if (_dueAt == null) {
      return 'Add a due date for reminders';
    }
    if (!_hasDueTime) {
      return '10:30 PM night before & 7:00 AM';
    }
    return '48h, 24h & 6h before due';
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final effectiveTitleError = _titleError ?? widget.fieldErrors['title'];
    final effectiveSubjectError =
        _subjectError ?? widget.fieldErrors['subject'];
    final effectiveEffortError =
        _effortError ?? widget.fieldErrors['effortHours'];
    final currentEffort = double.tryParse(_effortController.text.trim());

    return KheyalCard(
      padding: const EdgeInsets.all(KheyalSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: const BoxDecoration(
                  color: KheyalColors.primaryFixed,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.fact_check_outlined,
                  size: 16,
                  color: KheyalColors.primary,
                ),
              ),
              const SizedBox(width: KheyalSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Parsed preview',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelLarge?.copyWith(
                        color: KheyalColors.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'Review before saving',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: KheyalColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          // English parse warnings banner
          if (widget.preview.warnings.isNotEmpty) ...[
            const SizedBox(height: KheyalSpacing.sm + 4),
            Container(
              key: const ValueKey('parse_warnings_banner'),
              padding: const EdgeInsets.all(KheyalSpacing.sm + 4),
              decoration: BoxDecoration(
                color: KheyalColors.primaryFixed.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(KheyalSpacing.radiusMd),
                border: Border.all(
                  color: KheyalColors.primaryContainer.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(
                      Icons.info_outline_rounded,
                      size: 18,
                      color: KheyalColors.primary,
                    ),
                  ),
                  const SizedBox(width: KheyalSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final warning in widget.preview.warnings)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 2),
                            child: Text(
                              warning,
                              style: textTheme.bodySmall?.copyWith(
                                color: KheyalColors.primary,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: KheyalSpacing.md),

          // Editable Task Title
          Text(
            'Task title',
            style: textTheme.labelMedium?.copyWith(
              color: KheyalColors.onSurface,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: KheyalSpacing.xs + 2),
          TextField(
            key: const ValueKey('preview_title_field'),
            controller: _titleController,
            enabled: !widget.isSaving,
            textInputAction: TextInputAction.next,
            onChanged: (_) {
              if (_titleError != null) {
                setState(() => _titleError = null);
              }
            },
            decoration: InputDecoration(
              hintText: 'e.g. Submit DBMS assignment',
              errorText: effectiveTitleError,
              suffixIcon: const Icon(
                Icons.edit_outlined,
                size: 18,
                color: KheyalColors.onSurfaceVariant,
              ),
            ),
          ),

          const SizedBox(height: KheyalSpacing.md),

          // Editable Subject
          Text(
            'Subject (optional)',
            style: textTheme.labelMedium?.copyWith(
              color: KheyalColors.onSurface,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: KheyalSpacing.xs + 2),
          TextField(
            key: const ValueKey('preview_subject_field'),
            controller: _subjectController,
            enabled: !widget.isSaving,
            textInputAction: TextInputAction.next,
            onChanged: (_) {
              if (_subjectError != null) {
                setState(() => _subjectError = null);
              }
            },
            decoration: InputDecoration(
              hintText: 'e.g. DBMS, CN, Algorithms',
              errorText: effectiveSubjectError,
              prefixIcon: const Icon(
                Icons.folder_outlined,
                size: 18,
                color: KheyalColors.primary,
              ),
            ),
          ),

          const SizedBox(height: KheyalSpacing.md),

          // Due date & time + Auto-reminders metadata tiles
          LayoutBuilder(
            builder: (context, constraints) {
              final useTwoColumns = constraints.maxWidth >= 340;
              final dueTile = _MetadataPanel(
                icon: Icons.calendar_today_outlined,
                label: 'Due date & time',
                value: KheyalDateUtils.formatDueDate(
                  _dueAt,
                  hasDueTime: _hasDueTime,
                ),
                footer: Wrap(
                  spacing: KheyalSpacing.xs,
                  runSpacing: KheyalSpacing.xs,
                  children: [
                    _MiniActionChip(
                      key: const ValueKey('pick_date_button'),
                      label: _dueAt == null ? 'Set date' : 'Change date',
                      icon: Icons.event_outlined,
                      onPressed: widget.isSaving ? null : _pickDate,
                    ),
                    _MiniActionChip(
                      key: const ValueKey('pick_time_button'),
                      label: _hasDueTime && _dueAt != null
                          ? 'Change time'
                          : 'Set time',
                      icon: Icons.access_time_rounded,
                      onPressed: widget.isSaving ? null : _pickTime,
                    ),
                    if (_dueAt != null)
                      _MiniActionChip(
                        key: const ValueKey('clear_due_date_button'),
                        label: 'Clear',
                        icon: Icons.close_rounded,
                        onPressed: widget.isSaving ? null : _clearDueDate,
                      ),
                  ],
                ),
              );

              final remindersTile = _MetadataPanel(
                icon: Icons.notifications_active_outlined,
                label: 'Auto-reminders',
                value: _remindersSummary(),
                footer: _dueAt != null
                    ? InkWell(
                        key: const ValueKey('end_of_day_toggle'),
                        borderRadius: BorderRadius.circular(
                          KheyalSpacing.radiusSm,
                        ),
                        onTap: widget.isSaving
                            ? null
                            : () => _toggleEndOfDay(_hasDueTime),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 48),
                          child: Row(
                            children: [
                              Checkbox(
                                value: !_hasDueTime,
                                onChanged: widget.isSaving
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
                      )
                    : null,
              );

              if (useTwoColumns) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: dueTile),
                    const SizedBox(width: KheyalSpacing.sm + 2),
                    Expanded(child: remindersTile),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  dueTile,
                  const SizedBox(height: KheyalSpacing.sm + 2),
                  remindersTile,
                ],
              );
            },
          ),

          const SizedBox(height: KheyalSpacing.md),

          // Effort hours selector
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
                  onPressed: widget.isSaving ? null : _clearEffort,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    tapTargetSize: MaterialTapTargetSize.padded,
                  ),
                  child: const Text('Clear'),
                ),
            ],
          ),
          const SizedBox(height: KheyalSpacing.xs),
          Wrap(
            spacing: KheyalSpacing.xs + 2,
            runSpacing: KheyalSpacing.xs + 2,
            children: [
              for (final hours in _quickEfforts)
                ChoiceChip(
                  label: Text('${_formatEffortInput(hours)}h'),
                  selected: currentEffort == hours,
                  selectedColor: KheyalColors.primaryFixed,
                  labelStyle: textTheme.labelMedium?.copyWith(
                    color: currentEffort == hours
                        ? KheyalColors.primary
                        : KheyalColors.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                  onSelected: widget.isSaving
                      ? null
                      : (_) => _selectEffortChip(hours),
                ),
            ],
          ),
          const SizedBox(height: KheyalSpacing.sm),
          TextField(
            key: const ValueKey('preview_effort_field'),
            controller: _effortController,
            enabled: !widget.isSaving,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.done,
            onChanged: (_) {
              setState(() => _effortError = null);
            },
            decoration: InputDecoration(
              hintText: 'Custom hours (e.g. 2.5)',
              errorText: effectiveEffortError,
              prefixIcon: const Icon(
                Icons.hourglass_bottom_rounded,
                size: 18,
                color: KheyalColors.primary,
              ),
            ),
          ),

          const SizedBox(height: KheyalSpacing.lg),

          // Explicit confirmation actions (PRD FR-02)
          LayoutBuilder(
            builder: (context, constraints) {
              final startOverBtn = FilledButton.tonal(
                key: const ValueKey('capture_start_over_button'),
                onPressed: widget.isSaving ? null : widget.onStartOver,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(double.infinity, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  backgroundColor: KheyalColors.surfaceDefault,
                  foregroundColor: KheyalColors.onSurface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(
                      KheyalSpacing.radiusMd,
                    ),
                  ),
                ),
                child: const Text(
                  'Start over',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              );
              final confirmBtn = KheyalButton(
                key: const ValueKey('confirm_save_button'),
                label: 'Confirm & Save',
                backgroundColor: KheyalColors.primary,
                isLoading: widget.isSaving,
                onPressed: widget.isSaving ? null : _handleConfirm,
              );

              if (constraints.maxWidth < 290) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    confirmBtn,
                    const SizedBox(height: KheyalSpacing.sm),
                    startOverBtn,
                  ],
                );
              }

              return Row(
                children: [
                  Expanded(child: startOverBtn),
                  const SizedBox(width: KheyalSpacing.sm + 4),
                  Expanded(flex: 2, child: confirmBtn),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _MetadataPanel extends StatelessWidget {
  const _MetadataPanel({
    required this.icon,
    required this.label,
    required this.value,
    this.footer,
  });

  final IconData icon;
  final String label;
  final String value;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(KheyalSpacing.sm + 4),
      decoration: BoxDecoration(
        color: KheyalColors.surfaceLow,
        borderRadius: BorderRadius.circular(KheyalSpacing.radiusMd),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: KheyalColors.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall?.copyWith(
                    color: KheyalColors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: textTheme.labelLarge?.copyWith(
              color: KheyalColors.onSurface,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (footer != null) ...[
            const SizedBox(height: KheyalSpacing.sm),
            footer!,
          ],
        ],
      ),
    );
  }
}

class _MiniActionChip extends StatelessWidget {
  const _MiniActionChip({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Material(
      color: KheyalColors.surfaceLowest,
      borderRadius: BorderRadius.circular(KheyalSpacing.radiusFull),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(KheyalSpacing.radiusFull),
        child: Container(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(KheyalSpacing.radiusFull),
            border: Border.all(color: KheyalColors.outlineVariant),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: KheyalColors.primary),
              const SizedBox(width: 4),
              Text(
                label,
                style: textTheme.labelSmall?.copyWith(
                  color: KheyalColors.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
