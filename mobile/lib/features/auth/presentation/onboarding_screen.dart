import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/router/route_paths.dart';
import '../../../core/theme/kheyal_colors.dart';
import '../../../core/theme/kheyal_spacing.dart';
import '../../../core/widgets/kheyal_ambient_background.dart';
import '../../../core/widgets/kheyal_button.dart';
import '../../../core/widgets/kheyal_card.dart';
import '../providers/auth_controller.dart';

/// Stitch `02. Personalised Onboarding (Refined)` (`06fa88d8c8c8429892a1624cd24e693c`).
///
/// Introduces Kheyal's core productivity loop and persists local onboarding
/// completion in [SecureTokenStorage] (M1). Preference syncing to PostgreSQL
/// is deferred to Milestone M3 (`PATCH /me/preferences`).
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  static const List<String> _focusOptions = [
    'Assignments',
    'Exams & Quizzes',
    'Lab Submissions',
    'Project Milestones',
  ];

  final Set<String> _selectedFocus = {'Assignments', 'Exams & Quizzes'};

  Future<void> _continueTo(String routePath) async {
    await ref.read(authControllerProvider.notifier).completeOnboarding();
    if (!mounted) return;
    context.go(routePath);
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      body: KheyalAmbientBackground(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                padding: KheyalSpacing.screenPadding,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: constraints.maxHeight - (KheyalSpacing.md * 2),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Row(
                                  children: [
                                    ClipOval(
                                      child: Image.asset(
                                        'assets/images/kheyal_logo_circle.png',
                                        width: 40,
                                        height: 40,
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                    const SizedBox(width: KheyalSpacing.sm + 2),
                                    Flexible(
                                      child: Text(
                                        'Kheyal',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style:
                                            textTheme.headlineSmall?.copyWith(
                                          color: KheyalColors.primary,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              TextButton(
                                onPressed: () => _continueTo(RoutePaths.login),
                                child: const Text('Log In'),
                              ),
                            ],
                          ),
                          const SizedBox(height: KheyalSpacing.lg),
                          Text(
                            'Stay ahead of every deadline.',
                            style: textTheme.headlineLarge?.copyWith(
                              color: KheyalColors.onSurface,
                            ),
                          ),
                          const SizedBox(height: KheyalSpacing.sm),
                          Text(
                            'Capture tasks in one line, know what to do next, and get calm reminders before things get urgent.',
                            style: textTheme.bodyMedium?.copyWith(
                              color: KheyalColors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: KheyalSpacing.lg),
                          const _FeatureHighlightCard(
                            icon: Icons.bolt_rounded,
                            title: 'One-Line Smart Capture',
                            description:
                                'Type a deadline naturally and confirm parsed details in seconds.',
                          ),
                          const SizedBox(height: KheyalSpacing.sm + 4),
                          const _FeatureHighlightCard(
                            icon: Icons.auto_awesome_mosaic_rounded,
                            title: 'Clear "Do This Next" Ranking',
                            description:
                                'Prioritizes tasks by real slack time and suggests when to start.',
                          ),
                          const SizedBox(height: KheyalSpacing.lg),
                          Text(
                            'What are you tracking this semester?',
                            style: textTheme.titleMedium?.copyWith(
                              color: KheyalColors.onSurface,
                            ),
                          ),
                          const SizedBox(height: KheyalSpacing.sm + 2),
                          Wrap(
                            spacing: KheyalSpacing.sm,
                            runSpacing: KheyalSpacing.sm,
                            children: _focusOptions.map((option) {
                              final selected = _selectedFocus.contains(option);
                              return FilterChip(
                                label: Text(option),
                                selected: selected,
                                selectedColor: KheyalColors.primaryFixed,
                                checkmarkColor: KheyalColors.primary,
                                backgroundColor: KheyalColors.surfaceLowest,
                                side: BorderSide(
                                  color: selected
                                      ? KheyalColors.primaryContainer
                                      : KheyalColors.outlineVariant,
                                ),
                                labelStyle: textTheme.labelMedium?.copyWith(
                                  color: selected
                                      ? KheyalColors.primary
                                      : KheyalColors.onSurfaceVariant,
                                ),
                                onSelected: (value) {
                                  setState(() {
                                    if (value) {
                                      _selectedFocus.add(option);
                                    } else {
                                      _selectedFocus.remove(option);
                                    }
                                  });
                                },
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsets.only(top: KheyalSpacing.xl),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            KheyalButton(
                              label: 'Get Started',
                              onPressed: () => _continueTo(RoutePaths.signup),
                            ),
                            const SizedBox(height: KheyalSpacing.sm + 2),
                            KheyalButton(
                              label: 'I Already Have an Account',
                              variant: KheyalButtonVariant.secondary,
                              onPressed: () => _continueTo(RoutePaths.login),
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
      ),
    );
  }
}

class _FeatureHighlightCard extends StatelessWidget {
  const _FeatureHighlightCard({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return KheyalCard(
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
            child: Icon(
              icon,
              color: KheyalColors.primary,
              size: 22,
            ),
          ),
          const SizedBox(width: KheyalSpacing.sm + 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: textTheme.titleMedium?.copyWith(
                    color: KheyalColors.onSurface,
                  ),
                ),
                const SizedBox(height: KheyalSpacing.xs),
                Text(
                  description,
                  style: textTheme.bodySmall?.copyWith(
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
