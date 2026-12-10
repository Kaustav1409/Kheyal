import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/router/route_paths.dart';
import '../../../core/theme/kheyal_colors.dart';
import '../../../core/theme/kheyal_spacing.dart';
import '../../../core/utils/date_format_utils.dart';
import '../../../core/widgets/kheyal_ambient_background.dart';
import '../../../core/widgets/kheyal_button.dart';
import '../../../core/widgets/kheyal_card.dart';
import '../../../core/widgets/kheyal_error_banner.dart';
import '../../auth/providers/auth_controller.dart';
import '../data/deadline_model.dart';
import '../providers/deadlines_providers.dart';
import 'widgets/parse_preview_card.dart';

/// Stitch Screen `07 — Smart Task Capture` (`dee19d9c005b4fe8a443bab19a1bcaf9`).
///
/// Implements the mandatory two-step capture contract (PRD FR-01 & FR-02):
/// 1. User types a natural-language task and taps **Parse deadline** (`POST /deadlines/parse`).
/// 2. User reviews/edits the parsed preview (including clear English warnings) and
///    explicitly taps **Confirm & Save** (`POST /deadlines`).
class SmartCaptureScreen extends ConsumerStatefulWidget {
  const SmartCaptureScreen({super.key});

  @override
  ConsumerState<SmartCaptureScreen> createState() => _SmartCaptureScreenState();
}

class _SmartCaptureScreenState extends ConsumerState<SmartCaptureScreen> {
  static const List<String> _examplePrompts = [
    'DBMS assignment tomorrow 5pm 2h',
    'CN lab report 25/10 3h',
    'Review DSA concepts 1.5h',
  ];

  late final TextEditingController _inputController;

  @override
  void initState() {
    super.initState();
    _inputController = TextEditingController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final current = ref.read(taskCaptureControllerProvider);
      if (current.step == CaptureStep.saved) {
        ref.read(taskCaptureControllerProvider.notifier).reset();
      } else if (current.rawText.isNotEmpty && _inputController.text.isEmpty) {
        _inputController.text = current.rawText;
      }
    });
  }

  @override
  void dispose() {
    _inputController.dispose();
    super.dispose();
  }

  Future<void> _handleParse() async {
    FocusScope.of(context).unfocus();
    final timezone =
        ref.read(authControllerProvider).user?.timezone ?? 'Asia/Kolkata';
    await ref
        .read(taskCaptureControllerProvider.notifier)
        .parseText(_inputController.text, timezone: timezone);
  }

  Future<void> _handleConfirm(ConfirmedDeadlineDraft draft) async {
    FocusScope.of(context).unfocus();
    await ref.read(taskCaptureControllerProvider.notifier).confirmAndSave(
          title: draft.title,
          subject: draft.subject,
          dueAt: draft.dueAt,
          hasDueTime: draft.hasDueTime,
          effortHours: draft.effortHours,
        );
  }

  void _handleClearInput() {
    _inputController.clear();
    ref.read(taskCaptureControllerProvider.notifier).clearError();
    setState(() {});
  }

  void _handleStartOver() {
    _inputController.clear();
    ref.read(taskCaptureControllerProvider.notifier).reset();
    setState(() {});
  }

  void _handleUseExample(String example) {
    _inputController.text = example;
    _inputController.selection = TextSelection.fromPosition(
      TextPosition(offset: example.length),
    );
    ref.read(taskCaptureControllerProvider.notifier).clearError();
    setState(() {});
  }

  void _handleBackToHome() {
    final capture = ref.read(taskCaptureControllerProvider);
    if (!capture.isBusy) {
      ref.read(taskCaptureControllerProvider.notifier).reset();
    }
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      if (router.canPop()) {
        router.pop();
      } else {
        router.go(RoutePaths.home);
      }
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final captureState = ref.watch(taskCaptureControllerProvider);
    final isParsing = captureState.step == CaptureStep.parsing;
    final isSaving = captureState.step == CaptureStep.saving;
    final isSaved = captureState.step == CaptureStep.saved &&
        captureState.lastSavedResult != null;

    return Scaffold(
      body: KheyalAmbientBackground(
        child: SafeArea(
          child: SingleChildScrollView(
            padding: KheyalSpacing.screenPadding.copyWith(
              bottom: KheyalSpacing.xl,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    IconButton(
                      key: const ValueKey('capture_back_button'),
                      tooltip: 'Go back',
                      onPressed: isSaving ? null : _handleBackToHome,
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      icon: const Icon(
                        Icons.arrow_back_rounded,
                        color: KheyalColors.onSurface,
                      ),
                    ),
                    const SizedBox(width: KheyalSpacing.xs),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Create a task',
                              style: textTheme.headlineMedium?.copyWith(
                                color: KheyalColors.onSurface,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Just describe what you need to get done.',
                              style: textTheme.bodySmall?.copyWith(
                                color: KheyalColors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: KheyalSpacing.md),

                if (isSaved)
                  _TaskSavedCard(
                    result: captureState.lastSavedResult!,
                    onReturnHome: _handleBackToHome,
                    onAddAnother: _handleStartOver,
                  )
                else ...[
                  // Natural-language input card
                  KheyalCard(
                    padding: const EdgeInsets.all(KheyalSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.edit_note_rounded,
                              size: 20,
                              color: KheyalColors.primary,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Natural language',
                                style: textTheme.labelMedium?.copyWith(
                                  color: KheyalColors.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (_inputController.text.isNotEmpty)
                              TextButton.icon(
                                key: const ValueKey('capture_clear_button'),
                                onPressed: captureState.isBusy
                                    ? null
                                    : _handleClearInput,
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(48, 48),
                                  foregroundColor:
                                      KheyalColors.onSurfaceVariant,
                                ),
                                icon: const Icon(Icons.close_rounded, size: 16),
                                label: const Text('Clear'),
                              ),
                          ],
                        ),
                        const SizedBox(height: KheyalSpacing.xs),
                        TextField(
                          key: const ValueKey('capture_nl_input'),
                          controller: _inputController,
                          enabled: !captureState.isBusy,
                          minLines: 3,
                          maxLines: 5,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) {
                            if (!captureState.isBusy) _handleParse();
                          },
                          onChanged: (_) {
                            ref
                                .read(taskCaptureControllerProvider.notifier)
                                .clearError();
                            setState(() {});
                          },
                          decoration: InputDecoration(
                            hintText:
                                'Example: Submit DBMS assignment tomorrow 5pm 2h',
                            filled: true,
                            fillColor: KheyalColors.surfaceLow,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(
                                KheyalSpacing.radiusMd,
                              ),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                        const SizedBox(height: KheyalSpacing.sm + 2),
                        Text(
                          'Try an example',
                          style: textTheme.bodySmall?.copyWith(
                            color: KheyalColors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: KheyalSpacing.xs + 2),
                        Wrap(
                          spacing: KheyalSpacing.xs + 2,
                          runSpacing: KheyalSpacing.xs + 2,
                          children: [
                            for (final prompt in _examplePrompts)
                              ActionChip(
                                label: Text(
                                  prompt,
                                  style: textTheme.bodySmall?.copyWith(
                                    color: KheyalColors.primary,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                backgroundColor: KheyalColors.surfaceLow,
                                side: const BorderSide(
                                  color: KheyalColors.outlineVariant,
                                ),
                                onPressed: captureState.isBusy
                                    ? null
                                    : () => _handleUseExample(prompt),
                              ),
                          ],
                        ),
                        const SizedBox(height: KheyalSpacing.md),
                        KheyalButton(
                          key: const ValueKey('parse_deadline_button'),
                          label: captureState.preview == null
                              ? 'Parse deadline'
                              : 'Re-parse deadline',
                          isLoading: isParsing,
                          onPressed: captureState.isBusy ? null : _handleParse,
                        ),
                      ],
                    ),
                  ),

                  if (captureState.errorMessage != null) ...[
                    const SizedBox(height: KheyalSpacing.md),
                    KheyalErrorBanner(message: captureState.errorMessage!),
                  ],

                  if (captureState.preview != null) ...[
                    const SizedBox(height: KheyalSpacing.md),
                    ParsePreviewCard(
                      preview: captureState.preview!,
                      isSaving: isSaving,
                      fieldErrors: captureState.fieldErrors,
                      onConfirm: _handleConfirm,
                      onStartOver: _handleStartOver,
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TaskSavedCard extends StatelessWidget {
  const _TaskSavedCard({
    required this.result,
    required this.onReturnHome,
    required this.onAddAnother,
  });

  final CreateDeadlineResult result;
  final VoidCallback onReturnHome;
  final VoidCallback onAddAnother;

  String _remindersSubtitle() {
    final count = result.remindersScheduled;
    if (count <= 0) {
      return 'Your deadline has been added to your workspace.';
    }
    final noun = count == 1 ? 'reminder' : 'reminders';
    return 'Your schedule has been updated with $count $noun scheduled.';
  }

  static String _formatEffort(double hours) {
    if (hours == hours.roundToDouble()) {
      return '${hours.toInt()}h';
    }
    return '${hours.toStringAsFixed(1)}h';
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final deadline = result.deadline;

    return KheyalCard(
      key: const ValueKey('capture_saved_card'),
      padding: const EdgeInsets.all(KheyalSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(
                color: KheyalColors.primaryFixed,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_circle_rounded,
                size: 36,
                color: KheyalColors.primary,
              ),
            ),
          ),
          const SizedBox(height: KheyalSpacing.md),
          Text(
            'Task saved',
            textAlign: TextAlign.center,
            style: textTheme.headlineMedium?.copyWith(
              color: KheyalColors.onSurface,
            ),
          ),
          const SizedBox(height: KheyalSpacing.xs),
          Text(
            _remindersSubtitle(),
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium?.copyWith(
              color: KheyalColors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: KheyalSpacing.lg),
          Container(
            padding: const EdgeInsets.all(KheyalSpacing.md),
            decoration: BoxDecoration(
              color: KheyalColors.surfaceLow,
              borderRadius: BorderRadius.circular(KheyalSpacing.radiusLg),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (deadline.subject != null &&
                    deadline.subject!.trim().isNotEmpty) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: KheyalColors.primaryFixed,
                      borderRadius: BorderRadius.circular(
                        KheyalSpacing.radiusFull,
                      ),
                    ),
                    child: Text(
                      deadline.subject!,
                      style: textTheme.labelSmall?.copyWith(
                        color: KheyalColors.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: KheyalSpacing.xs + 2),
                ],
                Text(
                  deadline.title,
                  style: textTheme.titleLarge?.copyWith(
                    color: KheyalColors.onSurface,
                  ),
                ),
                const SizedBox(height: KheyalSpacing.xs + 2),
                Row(
                  children: [
                    const Icon(
                      Icons.event_outlined,
                      size: 16,
                      color: KheyalColors.primary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        deadline.effortHours != null
                            ? '${KheyalDateUtils.formatDueDate(deadline.dueAt, hasDueTime: deadline.hasDueTime)} · ${_formatEffort(deadline.effortHours!)}'
                            : KheyalDateUtils.formatDueDate(
                                deadline.dueAt,
                                hasDueTime: deadline.hasDueTime,
                              ),
                        style: textTheme.bodySmall?.copyWith(
                          color: KheyalColors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: KheyalSpacing.lg),
          KheyalButton(
            key: const ValueKey('return_home_button'),
            label: 'Return to Home',
            onPressed: onReturnHome,
          ),
          const SizedBox(height: KheyalSpacing.sm + 2),
          OutlinedButton(
            key: const ValueKey('add_another_task_button'),
            onPressed: onAddAnother,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(double.infinity, 48),
              foregroundColor: KheyalColors.onSurface,
              side: const BorderSide(color: KheyalColors.outlineVariant),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(KheyalSpacing.radiusLg),
              ),
            ),
            child: const Text('Add another task'),
          ),
        ],
      ),
    );
  }
}
