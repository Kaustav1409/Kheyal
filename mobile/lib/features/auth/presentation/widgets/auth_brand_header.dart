import 'package:flutter/material.dart';
import '../../../../core/theme/kheyal_colors.dart';
import '../../../../core/theme/kheyal_spacing.dart';

/// Shared brand header for Stitch-matched Auth screens (`03` Login & `04` Sign Up).
class AuthBrandHeader extends StatelessWidget {
  const AuthBrandHeader({
    super.key,
    required this.title,
    required this.subtitle,
  });

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            ClipOval(
              child: Image.asset(
                'assets/images/kheyal_logo_circle.png',
                width: 44,
                height: 44,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: KheyalSpacing.sm + 4),
            Text(
              'Kheyal',
              style: textTheme.headlineSmall?.copyWith(
                color: KheyalColors.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: KheyalSpacing.lg),
        Text(
          title,
          style: textTheme.headlineLarge?.copyWith(
            color: KheyalColors.onSurface,
          ),
        ),
        const SizedBox(height: KheyalSpacing.xs + 2),
        Text(
          subtitle,
          style: textTheme.bodyMedium?.copyWith(
            color: KheyalColors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
