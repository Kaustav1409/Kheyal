import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/router/route_paths.dart';
import '../../../core/theme/kheyal_colors.dart';
import '../../../core/theme/kheyal_spacing.dart';
import '../../../core/widgets/kheyal_button.dart';
import '../providers/auth_controller.dart';

/// Stitch `02. Personalised Onboarding (Refined)` (`06fa88d8c8c8429892a1624cd24e693c`).
///
/// Faithfully implements the Stitch top step bar (`Step 1 of 3` + `Skip` +
/// thin progress bar), `Let's make Kheyal yours.` DM Serif Display heading,
/// 3 selectable role cards (`Student`, `Working Professional`, `Independent
/// Learner`), helper caption, and full-width `Continue →` CTA.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  static const List<_RoleOption> _roles = [
    _RoleOption(
      id: 'student',
      title: 'Student',
      description: 'Learn, organise your studies and prepare for exams.',
      icon: Icons.school_outlined,
    ),
    _RoleOption(
      id: 'professional',
      title: 'Working Professional',
      description: 'Build skills, manage knowledge and grow your career.',
      icon: Icons.work_outline_rounded,
    ),
    _RoleOption(
      id: 'independent',
      title: 'Independent Learner',
      description: 'Explore topics and develop new skills at your own pace.',
      icon: Icons.menu_book_outlined,
    ),
  ];

  String _selectedRoleId = 'student';

  Future<void> _continueTo(String routePath) async {
    await ref.read(authControllerProvider.notifier).completeOnboarding();
    if (!mounted) return;
    context.go(routePath);
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: KheyalColors.surface,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: KheyalSpacing.screenMargin,
                vertical: KheyalSpacing.md,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight - (KheyalSpacing.md * 2),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Top bar: Step 1 of 3 + Skip
                        SizedBox(
                          height: 44,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Center(
                                child: Text(
                                  'Step 1 of 3',
                                  style: textTheme.bodySmall?.copyWith(
                                    color: KheyalColors.onSurfaceVariant,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton(
                                  onPressed: () =>
                                      _continueTo(RoutePaths.login),
                                  style: TextButton.styleFrom(
                                    foregroundColor:
                                        KheyalColors.primaryContainer,
                                    minimumSize: const Size(48, 44),
                                  ),
                                  child: const Text('Skip'),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: KheyalSpacing.xs),
                        // Thin progress bar (1/3)
                        ClipRRect(
                          borderRadius:
                              BorderRadius.circular(KheyalSpacing.radiusFull),
                          child: const LinearProgressIndicator(
                            value: 1 / 3,
                            minHeight: 4,
                            backgroundColor: KheyalColors.surfaceDefault,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              KheyalColors.primaryContainer,
                            ),
                          ),
                        ),
                        const SizedBox(height: KheyalSpacing.lg + 4),
                        Text(
                          'Let’s make Kheyal yours.',
                          style: textTheme.headlineMedium?.copyWith(
                            fontSize: 28,
                            height: 34 / 28,
                            color: KheyalColors.onSurface,
                          ),
                        ),
                        const SizedBox(height: KheyalSpacing.xs + 2),
                        Text(
                          'Tell us a little about yourself.',
                          style: textTheme.bodyMedium?.copyWith(
                            color: KheyalColors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: KheyalSpacing.lg),
                        for (final role in _roles) ...[
                          _RoleCard(
                            role: role,
                            selected: _selectedRoleId == role.id,
                            onTap: () =>
                                setState(() => _selectedRoleId = role.id),
                          ),
                          const SizedBox(height: KheyalSpacing.sm + 6),
                        ],
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: KheyalSpacing.lg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'You can always change this later in settings.',
                            textAlign: TextAlign.center,
                            style: textTheme.bodySmall?.copyWith(
                              color: KheyalColors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: KheyalSpacing.sm + 4),
                          KheyalButton(
                            label: 'Continue',
                            trailing: const Icon(
                              Icons.arrow_forward_rounded,
                              size: 18,
                            ),
                            onPressed: () => _continueTo(RoutePaths.signup),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _RoleOption {
  const _RoleOption({
    required this.id,
    required this.title,
    required this.description,
    required this.icon,
  });

  final String id;
  final String title;
  final String description;
  final IconData icon;
}

class _RoleCard extends StatelessWidget {
  const _RoleCard({
    required this.role,
    required this.selected,
    required this.onTap,
  });

  final _RoleOption role;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Material(
      color: selected
          ? KheyalColors.primaryFixed.withValues(alpha: 0.55)
          : KheyalColors.surfaceLowest,
      borderRadius: BorderRadius.circular(KheyalSpacing.radiusMd),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(KheyalSpacing.radiusMd),
        child: Container(
          padding: const EdgeInsets.all(KheyalSpacing.md),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(KheyalSpacing.radiusMd),
            border: Border.all(
              color: selected
                  ? KheyalColors.primaryContainer
                  : KheyalColors.outlineVariant.withValues(alpha: 0.45),
              width: selected ? 1.3 : 1.0,
            ),
            boxShadow: selected
                ? null
                : [
                    BoxShadow(
                      color: KheyalColors.primary.withValues(alpha: 0.04),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: selected
                      ? KheyalColors.primaryContainer
                      : KheyalColors.surfaceLow,
                  borderRadius: BorderRadius.circular(KheyalSpacing.radiusMd),
                ),
                child: Icon(
                  role.icon,
                  size: 24,
                  color: selected
                      ? KheyalColors.onPrimary
                      : KheyalColors.primaryContainer,
                ),
              ),
              const SizedBox(width: KheyalSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      role.title,
                      style: textTheme.titleMedium?.copyWith(
                        color: KheyalColors.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      role.description,
                      style: textTheme.bodySmall?.copyWith(
                        color: selected
                            ? KheyalColors.primary
                            : KheyalColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (selected) ...[
                const SizedBox(width: KheyalSpacing.sm),
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(
                    Icons.check_circle_rounded,
                    size: 22,
                    color: KheyalColors.primaryContainer,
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
