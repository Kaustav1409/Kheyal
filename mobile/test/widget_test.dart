import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kheyal_mobile/app.dart';
import 'package:kheyal_mobile/core/config/env.dart';
import 'package:kheyal_mobile/core/theme/kheyal_colors.dart';
import 'package:kheyal_mobile/core/theme/kheyal_theme.dart';
import 'package:kheyal_mobile/core/widgets/kheyal_button.dart';
import 'package:kheyal_mobile/core/widgets/kheyal_error_banner.dart';
import 'package:kheyal_mobile/core/widgets/kheyal_text_field.dart';

void main() {
  group('M1 Stage 2: Flutter Foundation, Theme & Core Widgets', () {
    test('Academic Blue theme tokens match Stitch design system', () {
      final theme = KheyalTheme.light(useGoogleFonts: false);

      expect(theme.useMaterial3, isTrue);
      expect(theme.colorScheme.primary, KheyalColors.primary);
      expect(theme.colorScheme.primaryContainer, KheyalColors.primaryContainer);
      expect(theme.scaffoldBackgroundColor, KheyalColors.background);
      expect(Env.apiBaseUrl, isNotEmpty);
    });

    testWidgets('KheyalApp renders logo, brand title, and tagline', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: KheyalApp(useGoogleFonts: false, autoBootstrap: false),
        ),
      );

      expect(find.text('Kheyal'), findsOneWidget);
      expect(
        find.text('Your learning. Your ideas. Your people. One workspace.'),
        findsOneWidget,
      );
      expect(find.byType(Image), findsOneWidget);
    });

    testWidgets('KheyalButton handles tap and loading state', (tester) async {
      var tapped = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: KheyalTheme.light(useGoogleFonts: false),
          home: Scaffold(
            body: KheyalButton(
              label: 'Continue',
              onPressed: () => tapped = true,
            ),
          ),
        ),
      );

      await tester.tap(find.text('Continue'));
      expect(tapped, isTrue);

      await tester.pumpWidget(
        MaterialApp(
          theme: KheyalTheme.light(useGoogleFonts: false),
          home: Scaffold(
            body: KheyalButton(
              label: 'Continue',
              isLoading: true,
              onPressed: () {},
            ),
          ),
        ),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Continue'), findsNothing);
    });

    testWidgets('KheyalTextField and KheyalErrorBanner render labels and errors', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: KheyalTheme.light(useGoogleFonts: false),
          home: const Scaffold(
            body: Column(
              children: [
                KheyalTextField(
                  label: 'Email',
                  hintText: 'student@college.edu',
                ),
                KheyalErrorBanner(message: 'Invalid email or password.'),
              ],
            ),
          ),
        ),
      );

      expect(find.text('Email'), findsOneWidget);
      expect(find.text('Invalid email or password.'), findsOneWidget);
    });

    testWidgets('KheyalApp renders cleanly at 393x852 without overflow', (tester) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const ProviderScope(
          child: KheyalApp(useGoogleFonts: false, autoBootstrap: false),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('Kheyal'), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);
    });
  });
}
