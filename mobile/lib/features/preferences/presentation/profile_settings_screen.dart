import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/kheyal_colors.dart';
import '../../../core/theme/kheyal_spacing.dart';
import '../../../core/widgets/kheyal_button.dart';
import '../../../core/widgets/kheyal_card.dart';
import '../../../core/widgets/kheyal_error_banner.dart';
import '../data/user_preferences_model.dart';
import '../../notifications/providers/push_providers.dart';
import '../providers/preferences_providers.dart';

/// Stitch `17 — Profile & Settings` (`fcce8e2364fd4429aa3e0e469170faec`)
/// — Milestone M3.2 live Profile & Planning Preferences screen.
///
/// Connects to `GET` / `PATCH /me/preferences` for display name, IANA timezone,
/// dynamic start-by buffer, and DST-safe quiet hours, while showing accurate
/// push-registration status (FCM arrives in M3.4) and preserving secure logout.
class ProfileSettingsScreen extends ConsumerStatefulWidget {
  const ProfileSettingsScreen({
    super.key,
    required this.isLoggingOut,
    required this.onLogout,
  });

  final bool isLoggingOut;
  final VoidCallback onLogout;

  @override
  ConsumerState<ProfileSettingsScreen> createState() =>
      _ProfileSettingsScreenState();
}

class _ProfileSettingsScreenState extends ConsumerState<ProfileSettingsScreen> {
  static const List<String> _commonTimezones = [
    'Asia/Kolkata',
    'UTC',
    'America/New_York',
    'America/Chicago',
    'America/Los_Angeles',
    'Europe/London',
    'Europe/Berlin',
    'Asia/Singapore',
    'Asia/Tokyo',
    'Australia/Sydney',
  ];

  static const List<double> _quickBuffers = [0, 1, 2, 4, 6];

  double? _draggingBuffer;

  static String _errorMessageFrom(Object error) {
    if (error is ApiException) return error.message;
    return 'Unable to load your preferences. Please try again.';
  }

  Future<void> _applyUpdate({
    String? displayName,
    bool clearDisplayName = false,
    String? timezone,
    double? startByBufferHours,
    String? quietHoursStart,
    String? quietHoursEnd,
    required String successMessage,
  }) async {
    final err = await ref
        .read(preferencesControllerProvider.notifier)
        .updatePreferences(
          displayName: displayName,
          clearDisplayName: clearDisplayName,
          timezone: timezone,
          startByBufferHours: startByBufferHours,
          quietHoursStart: quietHoursStart,
          quietHoursEnd: quietHoursEnd,
        );
    if (!mounted) return;

    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: err != null ? KheyalColors.error : null,
        content: Text(err ?? successMessage),
      ),
    );
  }

  Future<void> _openEditProfileSheet(UserPreferencesModel prefs) async {
    final submitted = await showModalBottomSheet<({String? name, bool clear})>(
      context: context,
      isScrollControlled: true,
      backgroundColor: KheyalColors.surfaceLowest,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(KheyalSpacing.radiusLg),
        ),
      ),
      builder: (_) => _EditProfileSheet(initialName: prefs.displayName ?? ''),
    );

    if (submitted == null || !mounted) return;

    await _applyUpdate(
      displayName: submitted.name,
      clearDisplayName: submitted.clear,
      successMessage: submitted.clear
          ? 'Display name cleared'
          : 'Profile updated',
    );
  }

  Future<void> _openTimezoneSheet(UserPreferencesModel prefs) async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: KheyalColors.surfaceLowest,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(KheyalSpacing.radiusLg),
        ),
      ),
      builder: (_) => _TimezonePickerSheet(currentTimezone: prefs.timezone),
    );

    if (selected == null || selected == prefs.timezone || !mounted) return;

    await _applyUpdate(
      timezone: selected,
      successMessage: 'Timezone updated to $selected',
    );
  }

  Future<void> _pickQuietTime({
    required UserPreferencesModel prefs,
    required bool isStart,
  }) async {
    final current = isStart ? prefs.quietHoursStart : prefs.quietHoursEnd;
    final picked = await showTimePicker(
      context: context,
      initialTime: UserPreferencesModel.parseTimeOfDay(current),
    );
    if (picked == null || !mounted) return;

    final formatted = UserPreferencesModel.formatTimeOfDay24h(picked);
    if (formatted == current) return;

    await _applyUpdate(
      quietHoursStart: isStart ? formatted : null,
      quietHoursEnd: isStart ? null : formatted,
      successMessage: isStart
          ? 'Quiet hours start updated to ${UserPreferencesModel.formatTime12h(formatted)}'
          : 'Quiet hours end updated to ${UserPreferencesModel.formatTime12h(formatted)}',
    );
  }

  Future<void> _toggleQuietHours(UserPreferencesModel prefs) async {
    if (prefs.isQuietHoursEnabled) {
      await _applyUpdate(
        quietHoursStart: '07:00',
        quietHoursEnd: '07:00',
        successMessage: 'Quiet hours disabled',
      );
    } else {
      await _applyUpdate(
        quietHoursStart: '23:00',
        quietHoursEnd: '07:00',
        successMessage: 'Quiet hours restored (11:00 PM – 7:00 AM)',
      );
    }
  }

  Future<void> _handleEnablePush() async {
    final err = await ref
        .read(pushNotificationControllerProvider.notifier)
        .enableNotifications();
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: err != null ? KheyalColors.error : null,
        content: Text(err ?? 'Push notifications enabled for this device'),
      ),
    );
  }

  Future<void> _handleSendTestPush() async {
    final result = await ref
        .read(pushNotificationControllerProvider.notifier)
        .sendTestPush();
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: result.ok ? null : KheyalColors.error,
        content: Text(result.message),
      ),
    );
  }

  static ({String label, bool highlighted, String subtitle}) _pushCopy(
    PushRegistrationState pushState,
  ) {
    switch (pushState.status) {
      case PushRegistrationStatus.enabled:
        final count = pushState.registeredDeviceCount;
        final deviceLabel = count <= 1 ? '1 device registered' : '$count devices registered';
        return (
          label: 'Enabled',
          highlighted: true,
          subtitle: pushState.backendConfigured
              ? '$deviceLabel for instant deadline reminders.'
              : '$deviceLabel. Waiting for server Firebase configuration.',
        );
      case PushRegistrationStatus.permissionDenied:
        return (
          label: 'Denied',
          highlighted: false,
          subtitle:
              'Notification permission is denied. Allow notifications in system settings to receive alerts.',
        );
      case PushRegistrationStatus.notRegistered:
        return (
          label: 'Off',
          highlighted: false,
          subtitle: pushState.diagnosticMessage ??
              'Enable notifications to receive 48h, 24h, and 6h deadline reminders on this device.',
        );
      case PushRegistrationStatus.loading:
        return (
          label: 'Checking',
          highlighted: false,
          subtitle: 'Checking device notification permission and registration...',
        );
      case PushRegistrationStatus.notConfigured:
        return (
          label: 'Not configured',
          highlighted: false,
          subtitle:
              'Mobile push notifications are not configured on this build.',
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final prefsAsync = ref.watch(preferencesControllerProvider);
    final isSaving = ref.watch(preferencesSavingProvider);
    final pushState = ref.watch(pushNotificationControllerProvider);
    final pushCopy = _pushCopy(pushState);

    return Column(
      children: [
        // Frosted top app bar matching Stitch 17 & Home 06
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: KheyalSpacing.screenMargin,
            vertical: 12,
          ),
          decoration: BoxDecoration(
            color: KheyalColors.surfaceLowest.withValues(alpha: 0.84),
            border: Border(
              bottom: BorderSide(
                color: KheyalColors.outlineVariant.withValues(alpha: 0.22),
                width: 1,
              ),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Profile & Settings',
                  style: textTheme.titleLarge?.copyWith(
                    color: KheyalColors.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (isSaving)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: KheyalColors.primary,
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            color: KheyalColors.primary,
            onRefresh: () =>
                ref.read(preferencesControllerProvider.notifier).refresh(),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                KheyalSpacing.screenMargin,
                KheyalSpacing.md,
                KheyalSpacing.screenMargin,
                32,
              ),
              children: [
                prefsAsync.when(
                  loading: () => const KheyalCard(
                    padding: EdgeInsets.all(KheyalSpacing.xl),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 28,
                          height: 28,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: KheyalColors.primaryContainer,
                          ),
                        ),
                        SizedBox(height: KheyalSpacing.md),
                        Text('Loading your preferences...'),
                      ],
                    ),
                  ),
                  error: (err, _) => KheyalCard(
                    padding: const EdgeInsets.all(KheyalSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        KheyalErrorBanner(message: _errorMessageFrom(err)),
                        const SizedBox(height: KheyalSpacing.md),
                        KheyalButton(
                          label: 'Retry',
                          backgroundColor: KheyalColors.primary,
                          onPressed: () => ref
                              .read(preferencesControllerProvider.notifier)
                              .refresh(),
                        ),
                      ],
                    ),
                  ),
                  data: (prefs) {
                    if (prefs == null) {
                      return const SizedBox.shrink();
                    }
                    final effectiveBuffer =
                        _draggingBuffer ?? prefs.startByBufferHours;
                    final sliderValue = effectiveBuffer.clamp(0.0, 12.0);

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Profile Hero Card (Stitch 17)
                        KheyalCard(
                          padding: const EdgeInsets.all(KheyalSpacing.md + 2),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Stack(
                                    clipBehavior: Clip.none,
                                    children: [
                                      Container(
                                        width: 56,
                                        height: 56,
                                        decoration: const BoxDecoration(
                                          color: KheyalColors.primaryFixed,
                                          shape: BoxShape.circle,
                                        ),
                                        alignment: Alignment.center,
                                        child: Text(
                                          prefs.initials,
                                          style: textTheme.titleLarge?.copyWith(
                                            color: KheyalColors.primary,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      Positioned(
                                        right: -2,
                                        bottom: -2,
                                        child: Container(
                                          width: 20,
                                          height: 20,
                                          decoration: BoxDecoration(
                                            color: KheyalColors.primary,
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: KheyalColors.surfaceLowest,
                                              width: 2,
                                            ),
                                          ),
                                          child: const Icon(
                                            Icons.check_rounded,
                                            size: 11,
                                            color: KheyalColors.onPrimary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(width: KheyalSpacing.md),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          prefs.displayName ?? 'Kheyal Student',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: textTheme.headlineSmall
                                              ?.copyWith(
                                            color: KheyalColors.onSurface,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          prefs.email,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: textTheme.bodySmall?.copyWith(
                                            color:
                                                KheyalColors.onSurfaceVariant,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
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
                                            prefs.timezone,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: textTheme.labelSmall
                                                ?.copyWith(
                                              color: KheyalColors.primary,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: KheyalSpacing.md),
                              Align(
                                alignment: Alignment.centerRight,
                                child: FilledButton.icon(
                                  key: const ValueKey(
                                    'settings_edit_profile_button',
                                  ),
                                  onPressed: isSaving
                                      ? null
                                      : () => _openEditProfileSheet(prefs),
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size(48, 44),
                                    backgroundColor: KheyalColors.primary,
                                    foregroundColor: KheyalColors.onPrimary,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(
                                        KheyalSpacing.radiusFull,
                                      ),
                                    ),
                                  ),
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    size: 16,
                                  ),
                                  label: const Text('Edit Profile'),
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: KheyalSpacing.lg),
                        const _SectionHeader(label: 'PLANNING PREFERENCES'),
                        const SizedBox(height: KheyalSpacing.sm),

                        KheyalCard(
                          padding: EdgeInsets.zero,
                          child: Column(
                            children: [
                              _SettingsRow(
                                key: const ValueKey('settings_timezone_row'),
                                icon: Icons.public_rounded,
                                title: 'Timezone',
                                subtitle: prefs.timezone,
                                trailing: const Icon(
                                  Icons.chevron_right_rounded,
                                  color: KheyalColors.onSurfaceVariant,
                                ),
                                onTap: isSaving
                                    ? null
                                    : () => _openTimezoneSheet(prefs),
                              ),
                              Divider(
                                height: 1,
                                color: KheyalColors.outlineVariant
                                    .withValues(alpha: 0.25),
                              ),
                              Padding(
                                padding: const EdgeInsets.all(KheyalSpacing.md),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        const _CircleIconBadge(
                                          icon: Icons.hourglass_bottom_rounded,
                                        ),
                                        const SizedBox(width: KheyalSpacing.sm + 4),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'Start-by Buffer',
                                                style: textTheme.titleMedium
                                                    ?.copyWith(
                                                  fontSize: 15,
                                                  color: KheyalColors.onSurface,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                              Text(
                                                'Extra buffer before effort in start-by suggestions',
                                                style: textTheme.bodySmall
                                                    ?.copyWith(
                                                  color: KheyalColors
                                                      .onSurfaceVariant,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: KheyalSpacing.sm),
                                        Container(
                                          key: const ValueKey(
                                            'settings_buffer_badge',
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: KheyalColors.primaryFixed,
                                            borderRadius: BorderRadius.circular(
                                              KheyalSpacing.radiusFull,
                                            ),
                                          ),
                                          child: Text(
                                            UserPreferencesModel
                                                .formatBufferHours(
                                              effectiveBuffer,
                                            ),
                                            style: textTheme.labelMedium
                                                ?.copyWith(
                                              color: KheyalColors.primary,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: KheyalSpacing.xs),
                                    Slider(
                                      key: const ValueKey(
                                        'settings_buffer_slider',
                                      ),
                                      value: sliderValue,
                                      min: 0,
                                      max: 12,
                                      divisions: 24,
                                      activeColor: KheyalColors.primary,
                                      inactiveColor: KheyalColors.surfaceHighest,
                                      onChanged: isSaving
                                          ? null
                                          : (val) {
                                              setState(
                                                () => _draggingBuffer = val,
                                              );
                                            },
                                      onChangeEnd: isSaving
                                          ? null
                                          : (val) async {
                                              setState(
                                                () => _draggingBuffer = null,
                                              );
                                              if (val ==
                                                  prefs.startByBufferHours) {
                                                return;
                                              }
                                              await _applyUpdate(
                                                startByBufferHours: val,
                                                successMessage:
                                                    'Start-by buffer updated to ${UserPreferencesModel.formatBufferHours(val)}',
                                              );
                                            },
                                    ),
                                    Wrap(
                                      spacing: KheyalSpacing.xs + 2,
                                      runSpacing: KheyalSpacing.xs,
                                      children: [
                                        for (final hours in _quickBuffers)
                                          ChoiceChip(
                                            key: ValueKey(
                                              'settings_buffer_chip_${hours.toInt()}',
                                            ),
                                            label: Text('${hours.toInt()}h'),
                                            selected:
                                                prefs.startByBufferHours ==
                                                    hours,
                                            showCheckmark: false,
                                            selectedColor:
                                                KheyalColors.primaryFixed,
                                            backgroundColor:
                                                KheyalColors.surfaceLow,
                                            side: BorderSide.none,
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(
                                                KheyalSpacing.radiusFull,
                                              ),
                                            ),
                                            onSelected: isSaving
                                                ? null
                                                : (_) async {
                                                    if (hours ==
                                                        prefs
                                                            .startByBufferHours) {
                                                      return;
                                                    }
                                                    await _applyUpdate(
                                                      startByBufferHours: hours,
                                                      successMessage:
                                                          'Start-by buffer updated to ${hours.toInt()}h',
                                                    );
                                                  },
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: KheyalSpacing.lg),
                        const _SectionHeader(label: 'QUIET HOURS'),
                        const SizedBox(height: KheyalSpacing.sm),

                        KheyalCard(
                          padding: EdgeInsets.zero,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  KheyalSpacing.md,
                                  KheyalSpacing.md,
                                  KheyalSpacing.md,
                                  KheyalSpacing.sm,
                                ),
                                child: Row(
                                  children: [
                                    const _CircleIconBadge(
                                      icon: Icons.bedtime_outlined,
                                    ),
                                    const SizedBox(
                                      width: KheyalSpacing.sm + 4,
                                    ),
                                    Expanded(
                                      child: Text(
                                        prefs.isQuietHoursEnabled
                                            ? 'Reminders during quiet hours are held until ${UserPreferencesModel.formatTime12h(prefs.quietHoursEnd)} local time.'
                                            : 'Quiet hours are off. Reminders send at their scheduled time.',
                                        style: textTheme.bodySmall?.copyWith(
                                          color: KheyalColors.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: KheyalSpacing.sm),
                                    _StatusPill(
                                      label: prefs.isQuietHoursEnabled
                                          ? 'Active'
                                          : 'Off',
                                      highlighted: prefs.isQuietHoursEnabled,
                                    ),
                                  ],
                                ),
                              ),
                              Divider(
                                height: 1,
                                color: KheyalColors.outlineVariant
                                    .withValues(alpha: 0.25),
                              ),
                              _SettingsRow(
                                key: const ValueKey('settings_quiet_start_row'),
                                icon: Icons.nights_stay_outlined,
                                title: 'Quiet hours start',
                                subtitle: UserPreferencesModel.formatTime12h(
                                  prefs.quietHoursStart,
                                ),
                                trailing: const Icon(
                                  Icons.chevron_right_rounded,
                                  color: KheyalColors.onSurfaceVariant,
                                ),
                                onTap: isSaving
                                    ? null
                                    : () => _pickQuietTime(
                                          prefs: prefs,
                                          isStart: true,
                                        ),
                              ),
                              Divider(
                                height: 1,
                                color: KheyalColors.outlineVariant
                                    .withValues(alpha: 0.25),
                              ),
                              _SettingsRow(
                                key: const ValueKey('settings_quiet_end_row'),
                                icon: Icons.wb_sunny_outlined,
                                title: 'Quiet hours end',
                                subtitle: UserPreferencesModel.formatTime12h(
                                  prefs.quietHoursEnd,
                                ),
                                trailing: const Icon(
                                  Icons.chevron_right_rounded,
                                  color: KheyalColors.onSurfaceVariant,
                                ),
                                onTap: isSaving
                                    ? null
                                    : () => _pickQuietTime(
                                          prefs: prefs,
                                          isStart: false,
                                        ),
                              ),
                              Divider(
                                height: 1,
                                color: KheyalColors.outlineVariant
                                    .withValues(alpha: 0.25),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: KheyalSpacing.sm,
                                  vertical: 4,
                                ),
                                child: TextButton(
                                  key: const ValueKey(
                                    'settings_toggle_quiet_hours_button',
                                  ),
                                  onPressed: isSaving
                                      ? null
                                      : () => _toggleQuietHours(prefs),
                                  style: TextButton.styleFrom(
                                    minimumSize: const Size(double.infinity, 48),
                                    foregroundColor: KheyalColors.primary,
                                  ),
                                  child: Text(
                                    prefs.isQuietHoursEnabled
                                        ? 'Disable quiet hours'
                                        : 'Enable default quiet hours (11:00 PM – 7:00 AM)',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: KheyalSpacing.lg),
                        const _SectionHeader(label: 'NOTIFICATIONS & PUSH'),
                        const SizedBox(height: KheyalSpacing.sm),

                        KheyalCard(
                          padding: EdgeInsets.zero,
                          child: Column(
                            children: [
                              _SettingsRow(
                                key: const ValueKey('settings_push_status_row'),
                                icon: Icons.notifications_outlined,
                                title: 'Device push registration',
                                subtitle: pushCopy.subtitle,
                                trailing: _StatusPill(
                                  label: pushCopy.label,
                                  highlighted: pushCopy.highlighted,
                                ),
                              ),
                              if (pushState.status ==
                                      PushRegistrationStatus.notRegistered ||
                                  pushState.status ==
                                      PushRegistrationStatus
                                          .permissionDenied) ...[
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    KheyalSpacing.md,
                                    0,
                                    KheyalSpacing.md,
                                    KheyalSpacing.sm,
                                  ),
                                  child: TextButton(
                                    key: const ValueKey(
                                      'settings_enable_push_button',
                                    ),
                                    onPressed: pushState.isBusy
                                        ? null
                                        : _handleEnablePush,
                                    style: TextButton.styleFrom(
                                      minimumSize:
                                          const Size(double.infinity, 48),
                                      foregroundColor: KheyalColors.primary,
                                    ),
                                    child: Text(
                                      pushState.status ==
                                              PushRegistrationStatus
                                                  .permissionDenied
                                          ? 'Request notification permission'
                                          : 'Enable push notifications',
                                    ),
                                  ),
                                ),
                              ] else if (pushState.status ==
                                  PushRegistrationStatus.enabled) ...[
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    KheyalSpacing.md,
                                    0,
                                    KheyalSpacing.md,
                                    KheyalSpacing.sm,
                                  ),
                                  child: TextButton(
                                    key: const ValueKey(
                                      'settings_test_push_button',
                                    ),
                                    onPressed: pushState.isBusy
                                        ? null
                                        : _handleSendTestPush,
                                    style: TextButton.styleFrom(
                                      minimumSize:
                                          const Size(double.infinity, 48),
                                      foregroundColor: KheyalColors.primary,
                                    ),
                                    child: const Text('Send test notification'),
                                  ),
                                ),
                              ],
                              Divider(
                                height: 1,
                                color: KheyalColors.outlineVariant
                                    .withValues(alpha: 0.25),
                              ),
                              const _SettingsRow(
                                icon: Icons.schedule_send_outlined,
                                title: 'Server-side reminders',
                                subtitle:
                                    '48h, 24h, 6h & date-only reminders scheduled using your timezone.',
                                trailing: _StatusPill(
                                  label: 'Active',
                                  highlighted: true,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),

                const SizedBox(height: KheyalSpacing.xl),
                // Primary #00426B Log Out CTA matching Stitch 17
                KheyalButton(
                  key: const ValueKey('settings_logout_button'),
                  label: 'Log Out',
                  backgroundColor: KheyalColors.primary,
                  leading: const Icon(Icons.logout_rounded, size: 18),
                  isLoading: widget.isLoggingOut,
                  onPressed: widget.onLogout,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: KheyalColors.onSurfaceVariant,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
            ),
      ),
    );
  }
}

class _CircleIconBadge extends StatelessWidget {
  const _CircleIconBadge({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 38,
      height: 38,
      decoration: const BoxDecoration(
        color: KheyalColors.surfaceLow,
        shape: BoxShape.circle,
      ),
      child: Icon(
        icon,
        size: 19,
        color: KheyalColors.primary,
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.label,
    required this.highlighted,
  });

  final String label;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: highlighted ? KheyalColors.primaryFixed : KheyalColors.surfaceLow,
        borderRadius: BorderRadius.circular(KheyalSpacing.radiusFull),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: highlighted
                  ? KheyalColors.primary
                  : KheyalColors.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: KheyalSpacing.md,
            vertical: KheyalSpacing.sm + 4,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _CircleIconBadge(icon: icon),
              const SizedBox(width: KheyalSpacing.sm + 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: textTheme.titleMedium?.copyWith(
                        fontSize: 15,
                        color: KheyalColors.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: textTheme.bodySmall?.copyWith(
                        color: KheyalColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: KheyalSpacing.sm),
                Flexible(
                  flex: 0,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 112),
                    child: trailing!,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _EditProfileSheet extends StatefulWidget {
  const _EditProfileSheet({required this.initialName});

  final String initialName;

  @override
  State<_EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends State<_EditProfileSheet> {
  late final TextEditingController _controller;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final trimmed = _controller.text.trim();
    if (trimmed.length > 120) {
      setState(() => _validationError = 'Name must not exceed 120 characters.');
      return;
    }
    Navigator.of(context).pop(
      (
        name: trimmed.isEmpty ? null : trimmed,
        clear: trimmed.isEmpty,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        KheyalSpacing.screenMargin,
        KheyalSpacing.lg,
        KheyalSpacing.screenMargin,
        KheyalSpacing.lg + bottomInset,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Edit Profile',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  color: KheyalColors.onSurface,
                ),
          ),
          const SizedBox(height: KheyalSpacing.xs),
          Text(
            'Your first name appears in your Home greeting.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: KheyalColors.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: KheyalSpacing.md),
          TextField(
            key: const ValueKey('settings_display_name_input'),
            controller: _controller,
            maxLength: 120,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: 'Full name',
              hintText: 'Your Name',
              errorText: _validationError,
            ),
            onChanged: (_) {
              if (_validationError != null) {
                setState(() => _validationError = null);
              }
            },
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: KheyalSpacing.md),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                  ),
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: KheyalSpacing.sm + 4),
              Expanded(
                flex: 2,
                child: KheyalButton(
                  key: const ValueKey('settings_save_name_button'),
                  label: 'Save',
                  backgroundColor: KheyalColors.primary,
                  onPressed: _submit,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TimezonePickerSheet extends StatefulWidget {
  const _TimezonePickerSheet({required this.currentTimezone});

  final String currentTimezone;

  @override
  State<_TimezonePickerSheet> createState() => _TimezonePickerSheetState();
}

class _TimezonePickerSheetState extends State<_TimezonePickerSheet> {
  late final TextEditingController _customController;

  @override
  void initState() {
    super.initState();
    _customController = TextEditingController();
  }

  @override
  void dispose() {
    _customController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          KheyalSpacing.screenMargin,
          KheyalSpacing.lg,
          KheyalSpacing.screenMargin,
          KheyalSpacing.md + bottomInset,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.7,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Select Timezone',
                style: Theme.of(context)
                    .textTheme
                    .headlineSmall
                    ?.copyWith(color: KheyalColors.onSurface),
              ),
              const SizedBox(height: KheyalSpacing.xs),
              Text(
                'Changing your timezone updates pending reminder schedules automatically.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: KheyalColors.onSurfaceVariant,
                    ),
              ),
              const SizedBox(height: KheyalSpacing.md),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final tz in _ProfileSettingsScreenState._commonTimezones)
                      ListTile(
                        key: ValueKey('tz_option_$tz'),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: KheyalSpacing.sm,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            KheyalSpacing.radiusMd,
                          ),
                        ),
                        title: Text(tz),
                        trailing: widget.currentTimezone == tz
                            ? const Icon(
                                Icons.check_circle_rounded,
                                color: KheyalColors.primary,
                              )
                            : null,
                        onTap: () => Navigator.of(context).pop(tz),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: KheyalSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('settings_custom_tz_input'),
                      controller: _customController,
                      decoration: const InputDecoration(
                        hintText: 'Or enter IANA (e.g. Asia/Dubai)',
                      ),
                    ),
                  ),
                  const SizedBox(width: KheyalSpacing.sm),
                  FilledButton(
                    key: const ValueKey('settings_apply_custom_tz'),
                    onPressed: () {
                      final trimmed = _customController.text.trim();
                      if (trimmed.isNotEmpty) {
                        Navigator.of(context).pop(trimmed);
                      }
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: KheyalColors.primary,
                      minimumSize: const Size(64, 48),
                    ),
                    child: const Text('Apply'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
