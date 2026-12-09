import 'package:flutter/material.dart';

/// Spacing & shape tokens matching Stitch (`ROUND_EIGHT`, spacing scale 2).
class KheyalSpacing {
  KheyalSpacing._();

  static const double xs = 4.0;
  static const double sm = 8.0;
  static const double md = 16.0;
  static const double screenMargin = 20.0;
  static const double lg = 24.0;
  static const double xl = 32.0;

  static const double radiusSm = 8.0;
  static const double radiusMd = 12.0;
  static const double radiusLg = 16.0;
  static const double radiusFull = 999.0;

  static const EdgeInsets screenPadding = EdgeInsets.symmetric(
    horizontal: screenMargin,
    vertical: md,
  );
}
