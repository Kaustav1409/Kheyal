import 'package:flutter/material.dart';
import '../theme/kheyal_spacing.dart';

class KheyalCard extends StatelessWidget {
  const KheyalCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(KheyalSpacing.md),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: padding,
        child: child,
      ),
    );
  }
}
