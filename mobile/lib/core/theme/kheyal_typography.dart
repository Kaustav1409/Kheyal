import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'kheyal_colors.dart';

/// Typography scale matching Stitch:
/// - Headings (`headlineLarge`, `headlineMedium`): DM Serif Display
/// - UI & Body: DM Sans
class KheyalTypography {
  KheyalTypography._();

  static TextTheme buildTextTheme({bool useGoogleFonts = true}) {
    TextStyle heading(double size, double height, double letterSpacing) {
      final base = TextStyle(
        fontSize: size,
        height: height / size,
        fontWeight: FontWeight.w400,
        letterSpacing: letterSpacing,
        color: KheyalColors.onSurface,
      );
      return useGoogleFonts ? GoogleFonts.dmSerifDisplay(textStyle: base) : base;
    }

    TextStyle body(
      double size,
      double height, {
      FontWeight weight = FontWeight.w400,
      double letterSpacing = 0.0,
      Color color = KheyalColors.onSurface,
    }) {
      final base = TextStyle(
        fontSize: size,
        height: height / size,
        fontWeight: weight,
        letterSpacing: letterSpacing,
        color: color,
      );
      return useGoogleFonts ? GoogleFonts.dmSans(textStyle: base) : base;
    }

    return TextTheme(
      headlineLarge: heading(32, 38, -0.64),
      headlineMedium: heading(28, 34, -0.42),
      headlineSmall: body(22, 28, weight: FontWeight.w600, letterSpacing: -0.22),
      titleLarge: body(18, 24, weight: FontWeight.w600, letterSpacing: -0.09),
      titleMedium: body(16, 22, weight: FontWeight.w600),
      bodyLarge: body(16, 24),
      bodyMedium: body(15, 22),
      bodySmall: body(14, 20, color: KheyalColors.onSurfaceVariant),
      labelLarge: body(16, 20, weight: FontWeight.w500),
      labelMedium: body(14, 18, weight: FontWeight.w500),
      labelSmall: body(13, 16, weight: FontWeight.w500, color: KheyalColors.onSurfaceVariant),
    );
  }
}
