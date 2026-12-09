import 'package:flutter/material.dart';

/// Kheyal Mobile Academic Blue design tokens extracted from Stitch project
/// `Kheyal Mobile UI/UX Design` (`9837260838639297335`, Decision D-15).
class KheyalColors {
  KheyalColors._();

  // Brand Primary (Academic Blue)
  static const Color primary = Color(0xFF00426B);
  static const Color primaryContainer = Color(0xFF245A85);
  static const Color onPrimary = Color(0xFFFFFFFF);
  static const Color onPrimaryContainer = Color(0xFFA3D1FF);
  static const Color primaryFixed = Color(0xFFCEE5FF);
  static const Color primaryFixedDim = Color(0xFF9ACBFC);

  // Secondary & Tertiary
  static const Color secondary = Color(0xFF536068);
  static const Color onSecondary = Color(0xFFFFFFFF);
  static const Color secondaryContainer = Color(0xFFD4E2EB);
  static const Color secondarySoft = Color(0xFFDCEAF3);
  static const Color onSecondaryContainer = Color(0xFF57656C);

  static const Color tertiary = Color(0xFF274259);
  static const Color tertiaryDeep = Color(0xFF18344B);
  static const Color onTertiary = Color(0xFFFFFFFF);
  static const Color tertiaryContainer = Color(0xFF3F5972);
  static const Color onTertiaryContainer = Color(0xFFB4CFEC);

  // Surfaces & Background
  static const Color background = Color(0xFFF6FAFF);
  static const Color surface = Color(0xFFF6FAFF);
  static const Color surfaceLowest = Color(0xFFFFFFFF);
  static const Color surfaceLow = Color(0xFFEFF4FB);
  static const Color surfaceDefault = Color(0xFFE9EEF5);
  static const Color surfaceHigh = Color(0xFFE3E9EF);
  static const Color surfaceHighest = Color(0xFFDDE3EA);

  // Text & Outlines
  static const Color onSurface = Color(0xFF161C21);
  static const Color onSurfaceVariant = Color(0xFF41474E);
  static const Color outline = Color(0xFF72787F);
  static const Color outlineVariant = Color(0xFFC1C7CF);

  // Semantic Error
  static const Color error = Color(0xFFBA1A1A);
  static const Color onError = Color(0xFFFFFFFF);
  static const Color errorContainer = Color(0xFFFFDAD6);
  static const Color onErrorContainer = Color(0xFF93000A);

  // Stitch Ambient Shader Stops (Shader asset 4db64db1ea4140cd9d9cee33d2d7688d)
  static const Color shaderSoftBlue = Color(0xFFDCEBFA);
  static const Color shaderAccentBlue = Color(0xFFBFD9F2);
}
