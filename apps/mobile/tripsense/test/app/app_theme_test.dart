import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip/app/app_theme.dart';
import 'package:trip/app/design/app_tokens.dart';
import 'package:trip/app/design/app_typography.dart';

/// Guards the mobile brand palette (orange, a deliberate departure from the
/// web's monochrome tokens) and that button text stays readable on it.
void main() {
  double contrast(Color a, Color b) {
    final hi = a.computeLuminance() > b.computeLuminance() ? a : b;
    final lo = hi == a ? b : a;
    return (hi.computeLuminance() + 0.05) / (lo.computeLuminance() + 0.05);
  }

  test('orange is the brand colour in both modes', () {
    expect(AppColors.light.primary, const Color(0xFFD9480F));
    expect(AppColors.dark.primary, const Color(0xFFFF8A3D));
  });

  test('text on the brand colour and on the background is readable', () {
    for (final c in [AppColors.light, AppColors.dark]) {
      expect(contrast(c.primary, c.primaryForeground), greaterThan(4));
      expect(contrast(c.background, c.foreground), greaterThan(7));
      expect(contrast(c.background, c.mutedForeground), greaterThan(4.5));
    }
  });

  test('radius scale follows --radius = 0.625rem', () {
    expect(AppRadius.lg, 10);
    expect(AppRadius.md, AppRadius.lg - 2);
    expect(AppRadius.sm, AppRadius.lg - 4);
    expect(AppRadius.xl, AppRadius.lg + 4);
  });

  testWidgets('theme exposes tokens through ThemeExtension in both modes', (
    tester,
  ) async {
    for (final brightness in Brightness.values) {
      final theme = buildTripSenseTheme(brightness: brightness);
      final colors = theme.extension<AppColors>()!;
      final expected = brightness == Brightness.dark
          ? AppColors.dark
          : AppColors.light;

      expect(colors.background, expected.background);
      expect(theme.scaffoldBackgroundColor, expected.background);
      expect(theme.colorScheme.primary, expected.primary);
      expect(theme.colorScheme.outlineVariant, expected.border);
    }
  });

  test('Nunito is bundled (works offline) and used by every text role', () {
    expect(File('assets/fonts/Nunito.ttf').existsSync(), isTrue);
    expect(File('assets/fonts/OFL-Nunito.txt').existsSync(), isTrue);
    expect(appFontFamily, 'Nunito');

    final text = buildTripSenseTheme().textTheme;
    for (final style in [
      text.displayLarge,
      text.headlineSmall,
      text.titleLarge,
      text.bodyMedium,
      text.labelLarge,
      text.labelSmall,
    ]) {
      expect(style?.fontFamily, appFontFamily);
    }
    expect(text.headlineSmall?.fontWeight, FontWeight.w800);
  });
}
