import 'package:flutter/material.dart';
import '../theme/kheyal_colors.dart';
import '../theme/kheyal_spacing.dart';

enum KheyalButtonVariant { primary, secondary }

class KheyalButton extends StatelessWidget {
  const KheyalButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = KheyalButtonVariant.primary,
    this.isLoading = false,
    this.leading,
    this.trailing,
    this.backgroundColor,
  });

  final String label;
  final VoidCallback? onPressed;
  final KheyalButtonVariant variant;
  final bool isLoading;
  final Widget? leading;
  final Widget? trailing;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final effectiveOnPressed = isLoading ? null : onPressed;

    final content = isLoading
        ? const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              color: KheyalColors.onPrimary,
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (leading != null) ...[
                leading!,
                const SizedBox(width: KheyalSpacing.sm),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: KheyalSpacing.sm),
                trailing!,
              ],
            ],
          );

    if (variant == KheyalButtonVariant.secondary) {
      return OutlinedButton(
        onPressed: effectiveOnPressed,
        child: content,
      );
    }

    return FilledButton(
      onPressed: effectiveOnPressed,
      style: backgroundColor != null
          ? FilledButton.styleFrom(backgroundColor: backgroundColor)
          : null,
      child: content,
    );
  }
}
