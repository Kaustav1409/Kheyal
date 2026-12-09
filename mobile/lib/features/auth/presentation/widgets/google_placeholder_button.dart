import 'package:flutter/material.dart';
import '../../../../core/theme/kheyal_colors.dart';
import '../../../../core/widgets/kheyal_button.dart';

/// Stitch-styled Google Sign-In CTA placeholder.
///
/// Per owner decision for Milestone M1, live Google OAuth (`google_sign_in`)
/// is deferred until Android/Web OAuth client credentials are configured.
class GooglePlaceholderButton extends StatelessWidget {
  const GooglePlaceholderButton({
    super.key,
    this.enabled = true,
  });

  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return KheyalButton(
      label: 'Continue with Google',
      variant: KheyalButtonVariant.secondary,
      leading: Container(
        width: 20,
        height: 20,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          color: KheyalColors.primaryFixed,
          shape: BoxShape.circle,
        ),
        child: const Text(
          'G',
          style: TextStyle(
            color: KheyalColors.primary,
            fontWeight: FontWeight.w700,
            fontSize: 12,
          ),
        ),
      ),
      onPressed: enabled
          ? () {
              final messenger = ScaffoldMessenger.maybeOf(context);
              messenger?.hideCurrentSnackBar();
              messenger?.showSnackBar(
                const SnackBar(
                  content: Text(
                    'Google Sign-In is coming soon. Please use email and password for now.',
                  ),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            }
          : null,
    );
  }
}
