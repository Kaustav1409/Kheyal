import 'package:flutter/material.dart';
import 'kheyal_colors.dart';
import 'kheyal_spacing.dart';
import 'kheyal_typography.dart';

/// Material 3 theme implementing Kheyal's Academic Blue mobile design system.
class KheyalTheme {
  KheyalTheme._();

  static ThemeData light({bool useGoogleFonts = true}) {
    const colorScheme = ColorScheme.light(
      primary: KheyalColors.primary,
      onPrimary: KheyalColors.onPrimary,
      primaryContainer: KheyalColors.primaryContainer,
      onPrimaryContainer: KheyalColors.onPrimaryContainer,
      secondary: KheyalColors.secondary,
      onSecondary: KheyalColors.onSecondary,
      secondaryContainer: KheyalColors.secondaryContainer,
      onSecondaryContainer: KheyalColors.onSecondaryContainer,
      tertiary: KheyalColors.tertiary,
      onTertiary: KheyalColors.onTertiary,
      tertiaryContainer: KheyalColors.tertiaryContainer,
      onTertiaryContainer: KheyalColors.onTertiaryContainer,
      error: KheyalColors.error,
      onError: KheyalColors.onError,
      errorContainer: KheyalColors.errorContainer,
      onErrorContainer: KheyalColors.onErrorContainer,
      surface: KheyalColors.surface,
      onSurface: KheyalColors.onSurface,
      onSurfaceVariant: KheyalColors.onSurfaceVariant,
      outline: KheyalColors.outline,
      outlineVariant: KheyalColors.outlineVariant,
      surfaceContainerLowest: KheyalColors.surfaceLowest,
      surfaceContainerLow: KheyalColors.surfaceLow,
      surfaceContainer: KheyalColors.surfaceDefault,
      surfaceContainerHigh: KheyalColors.surfaceHigh,
      surfaceContainerHighest: KheyalColors.surfaceHighest,
    );

    final textTheme = KheyalTypography.buildTextTheme(
      useGoogleFonts: useGoogleFonts,
    );

    final defaultBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(KheyalSpacing.radiusMd),
      borderSide: BorderSide(
        color: KheyalColors.outlineVariant.withValues(alpha: 0.75),
      ),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: KheyalColors.background,
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: KheyalColors.background,
        foregroundColor: KheyalColors.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: textTheme.titleLarge,
      ),
      cardTheme: CardThemeData(
        color: KheyalColors.surfaceLowest,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(KheyalSpacing.radiusMd),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: KheyalColors.primaryContainer,
          foregroundColor: KheyalColors.onPrimary,
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(KheyalSpacing.radiusMd),
          ),
          textStyle: textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: KheyalColors.surfaceLowest,
          foregroundColor: KheyalColors.onSurface,
          minimumSize: const Size.fromHeight(52),
          side: BorderSide(
            color: KheyalColors.outlineVariant.withValues(alpha: 0.8),
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(KheyalSpacing.radiusMd),
          ),
          textStyle: textTheme.labelLarge,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: KheyalColors.surfaceLowest,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: KheyalSpacing.md,
          vertical: 14,
        ),
        border: defaultBorder,
        enabledBorder: defaultBorder,
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(KheyalSpacing.radiusMd),
          borderSide: const BorderSide(
            color: KheyalColors.primaryContainer,
            width: 1.5,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(KheyalSpacing.radiusMd),
          borderSide: const BorderSide(color: KheyalColors.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(KheyalSpacing.radiusMd),
          borderSide: const BorderSide(color: KheyalColors.error, width: 1.5),
        ),
      ),
    );
  }
}
