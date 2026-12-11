import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../../core/widgets/kheyal_button.dart';

/// Stitch-styled Google Sign-In CTA placeholder with multi-color Google G mark.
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
      leading: const SizedBox(
        width: 20,
        height: 20,
        child: CustomPaint(painter: _GoogleGMarkPainter()),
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

class _GoogleGMarkPainter extends CustomPainter {
  const _GoogleGMarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.19;
    final rect = Rect.fromCircle(
      center: Offset(size.width / 2, size.height / 2),
      radius: (size.width - stroke) / 2,
    );

    final red = Paint()
      ..color = const Color(0xFFEA4335)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    final yellow = Paint()
      ..color = const Color(0xFFFBBC05)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    final green = Paint()
      ..color = const Color(0xFF34A853)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    final blue = Paint()
      ..color = const Color(0xFF4285F4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;

    // Top-left red arc
    canvas.drawArc(rect, -math.pi * 0.85, math.pi * 0.62, false, red);
    // Left yellow arc
    canvas.drawArc(rect, math.pi * 0.72, math.pi * 0.43, false, yellow);
    // Bottom green arc
    canvas.drawArc(rect, math.pi * 0.14, math.pi * 0.58, false, green);
    // Right blue arc + horizontal bar
    canvas.drawArc(rect, -math.pi * 0.04, math.pi * 0.22, false, blue);
    canvas.drawLine(
      Offset(size.width * 0.52, size.height * 0.50),
      Offset(size.width * 0.96, size.height * 0.50),
      blue,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
