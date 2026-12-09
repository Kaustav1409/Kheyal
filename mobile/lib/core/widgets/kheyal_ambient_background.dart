import 'package:flutter/material.dart';
import '../theme/kheyal_colors.dart';

/// Soft flowing Academic Blue ambient background matching Stitch Shader asset
/// (`4db64db1ea4140cd9d9cee33d2d7688d`: `#F6FAFF`, `#DCEBFA`, `#BFD9F2`).
class KheyalAmbientBackground extends StatelessWidget {
  const KheyalAmbientBackground({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  KheyalColors.background,
                  KheyalColors.shaderSoftBlue,
                  KheyalColors.background,
                ],
                stops: [0.0, 0.55, 1.0],
              ),
            ),
          ),
        ),
        Positioned(
          top: -90,
          left: -70,
          child: Container(
            width: 260,
            height: 260,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  KheyalColors.shaderAccentBlue.withValues(alpha: 0.45),
                  KheyalColors.background.withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          bottom: -110,
          right: -60,
          child: Container(
            width: 300,
            height: 300,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  KheyalColors.shaderAccentBlue.withValues(alpha: 0.35),
                  KheyalColors.background.withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}
