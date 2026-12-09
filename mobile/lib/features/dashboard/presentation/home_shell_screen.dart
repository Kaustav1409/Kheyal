import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/kheyal_colors.dart';
import '../../../core/theme/kheyal_spacing.dart';
import '../../../core/widgets/kheyal_ambient_background.dart';
import '../../../core/widgets/kheyal_button.dart';
import '../../../core/widgets/kheyal_card.dart';
import '../../auth/providers/auth_controller.dart';

/// Stitch `06. Home Dashboard (Refined)` (`f941abf93a364bdfade637329ec35b62`)
/// — Milestone M1 Authenticated Home Shell.
///
/// Confirms authenticated session state and provides server-backed logout.
/// Deadlines, Smart Task Capture, and Study Planner belong to Milestone M2;
/// Notification Centre, Preferences, and Push Settings belong to Milestone M3.
class HomeShellScreen extends ConsumerStatefulWidget {
  const HomeShellScreen({super.key});

  @override
  ConsumerState<HomeShellScreen> createState() => _HomeShellScreenState();
}

class _HomeShellScreenState extends ConsumerState<HomeShellScreen> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final user = authState.user;
    final isLoggingOut = authState.isSubmitting;

    return Scaffold(
      body: KheyalAmbientBackground(
        child: SafeArea(
          child: IndexedStack(
            index: _selectedIndex,
            children: [
              _HomeTabPlaceholder(
                email: user?.email ?? 'Signed-in student',
                timezone: user?.timezone ?? 'Asia/Kolkata',
                isLoggingOut: isLoggingOut,
                onLogout: () =>
                    ref.read(authControllerProvider.notifier).logout(),
              ),
              const _UpcomingMilestoneTab(
                badge: 'Upcoming — Milestone M2',
                icon: Icons.event_note_rounded,
                title: 'Study Planner',
                description:
                    'Upcoming, Overdue, and Completed deadline lists, subject filters, and quick edits will be implemented in Milestone M2.',
              ),
              _UpcomingSettingsTab(
                email: user?.email ?? 'Signed-in student',
                timezone: user?.timezone ?? 'Asia/Kolkata',
                isLoggingOut: isLoggingOut,
                onLogout: () =>
                    ref.read(authControllerProvider.notifier).logout(),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        backgroundColor: KheyalColors.surfaceLowest,
        indicatorColor: KheyalColors.primaryFixed,
        onDestinationSelected: (index) {
          setState(() => _selectedIndex = index);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded, color: KheyalColors.primary),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.event_note_outlined),
            selectedIcon:
                Icon(Icons.event_note_rounded, color: KheyalColors.primary),
            label: 'Planner',
          ),
          NavigationDestination(
            icon: Icon(Icons.tune_outlined),
            selectedIcon: Icon(Icons.tune_rounded, color: KheyalColors.primary),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}

class _HomeTabPlaceholder extends StatelessWidget {
  const _HomeTabPlaceholder({
    required this.email,
    required this.timezone,
    required this.isLoggingOut,
    required this.onLogout,
  });

  final String email;
  final String timezone;
  final bool isLoggingOut;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return SingleChildScrollView(
      padding: KheyalSpacing.screenPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ClipOval(
                child: Image.asset(
                  'assets/images/kheyal_logo_circle.png',
                  width: 40,
                  height: 40,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(width: KheyalSpacing.sm + 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Kheyal',
                      style: textTheme.titleLarge?.copyWith(
                        color: KheyalColors.primary,
                      ),
                    ),
                    Text(
                      email,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: KheyalColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Log Out',
                onPressed: isLoggingOut ? null : onLogout,
                icon: const Icon(
                  Icons.logout_rounded,
                  color: KheyalColors.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: KheyalSpacing.lg),
          Text(
            'Plan Smart. Move Forward.',
            style: textTheme.headlineMedium?.copyWith(
              color: KheyalColors.onSurface,
            ),
          ),
          const SizedBox(height: KheyalSpacing.xs),
          Text(
            'Signed in securely • Timezone: $timezone',
            style: textTheme.bodySmall?.copyWith(
              color: KheyalColors.secondary,
            ),
          ),
          const SizedBox(height: KheyalSpacing.lg),
          KheyalCard(
            padding: const EdgeInsets.all(KheyalSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _MilestonePill(label: 'Upcoming — Milestone M2'),
                const SizedBox(height: KheyalSpacing.sm + 4),
                Text(
                  'Do This Next',
                  style: textTheme.headlineSmall?.copyWith(
                    color: KheyalColors.primary,
                  ),
                ),
                const SizedBox(height: KheyalSpacing.xs + 2),
                Text(
                  'Your slack-ranked priority card and suggested start-by time will appear here in Milestone M2.',
                  style: textTheme.bodyMedium?.copyWith(
                    color: KheyalColors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: KheyalSpacing.md),
          KheyalCard(
            padding: const EdgeInsets.all(KheyalSpacing.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: KheyalColors.primaryFixed,
                    borderRadius: BorderRadius.circular(KheyalSpacing.radiusSm),
                  ),
                  child: const Icon(
                    Icons.add_task_rounded,
                    color: KheyalColors.primary,
                  ),
                ),
                const SizedBox(width: KheyalSpacing.sm + 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Smart Task Capture (M2)',
                        style: textTheme.titleMedium?.copyWith(
                          color: KheyalColors.onSurface,
                        ),
                      ),
                      const SizedBox(height: KheyalSpacing.xs),
                      Text(
                        'One-line deadline parsing with editable preview confirmation arrives in Milestone M2.',
                        style: textTheme.bodySmall?.copyWith(
                          color: KheyalColors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: KheyalSpacing.lg),
          KheyalButton(
            label: 'Log Out',
            variant: KheyalButtonVariant.secondary,
            isLoading: isLoggingOut,
            onPressed: onLogout,
          ),
        ],
      ),
    );
  }
}

class _UpcomingMilestoneTab extends StatelessWidget {
  const _UpcomingMilestoneTab({
    required this.badge,
    required this.icon,
    required this.title,
    required this.description,
  });

  final String badge;
  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return SingleChildScrollView(
      padding: KheyalSpacing.screenPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: KheyalSpacing.md),
          KheyalCard(
            padding: const EdgeInsets.all(KheyalSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _MilestonePill(label: badge),
                const SizedBox(height: KheyalSpacing.md),
                Icon(icon, size: 36, color: KheyalColors.primary),
                const SizedBox(height: KheyalSpacing.sm + 4),
                Text(
                  title,
                  style: textTheme.headlineMedium?.copyWith(
                    color: KheyalColors.onSurface,
                  ),
                ),
                const SizedBox(height: KheyalSpacing.sm),
                Text(
                  description,
                  style: textTheme.bodyMedium?.copyWith(
                    color: KheyalColors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _UpcomingSettingsTab extends StatelessWidget {
  const _UpcomingSettingsTab({
    required this.email,
    required this.timezone,
    required this.isLoggingOut,
    required this.onLogout,
  });

  final String email;
  final String timezone;
  final bool isLoggingOut;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return SingleChildScrollView(
      padding: KheyalSpacing.screenPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: KheyalSpacing.md),
          KheyalCard(
            padding: const EdgeInsets.all(KheyalSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _MilestonePill(label: 'Upcoming — Milestone M3'),
                const SizedBox(height: KheyalSpacing.md),
                Text(
                  'Profile & Settings',
                  style: textTheme.headlineMedium?.copyWith(
                    color: KheyalColors.onSurface,
                  ),
                ),
                const SizedBox(height: KheyalSpacing.sm),
                Text(
                  'Display name, push notification toggles, quiet hours (hold until 07:00), and start-by buffer preferences will be implemented in Milestone M3.',
                  style: textTheme.bodyMedium?.copyWith(
                    color: KheyalColors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: KheyalSpacing.md),
                Text(
                  'Account: $email',
                  style: textTheme.bodySmall?.copyWith(
                    color: KheyalColors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: KheyalSpacing.xs),
                Text(
                  'Timezone: $timezone',
                  style: textTheme.bodySmall?.copyWith(
                    color: KheyalColors.secondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: KheyalSpacing.lg),
          KheyalButton(
            label: 'Log Out',
            variant: KheyalButtonVariant.secondary,
            isLoading: isLoggingOut,
            onPressed: onLogout,
          ),
        ],
      ),
    );
  }
}

class _MilestonePill extends StatelessWidget {
  const _MilestonePill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: KheyalSpacing.sm + 2,
        vertical: KheyalSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: KheyalColors.primaryFixed,
        borderRadius: BorderRadius.circular(KheyalSpacing.radiusSm),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: KheyalColors.primary,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}
