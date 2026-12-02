import 'package:flutter/material.dart';

/// Bundled Nunito (variable, assets/fonts, SIL OFL): rounded terminals, full Vietnamese coverage.
const appFontFamily = 'Nunito';

/// Product type roles from `globals.css` (display, page-title, ... overline).
/// Web uses fractional weights (450/550/650); mapped to the nearest static weight.
TextTheme buildAppTextTheme(Color color) {
  TextStyle role(
    double size,
    double lineHeightPx,
    FontWeight weight, {
    double letterSpacingEm = 0,
  }) => TextStyle(
    fontFamily: appFontFamily,
    fontSize: size,
    height: lineHeightPx / size,
    fontWeight: weight,
    letterSpacing: size * letterSpacingEm,
    color: color,
  );

  return TextTheme(
    // Nunito is wider and rounder than Inter: heavier headlines, lighter
    // tracking, body at w500 so thin rounded strokes stay legible on phones.
    displayLarge: role(34, 42, FontWeight.w800, letterSpacingEm: -0.015),
    displayMedium: role(28, 34, FontWeight.w800, letterSpacingEm: -0.01),
    displaySmall: role(24, 30, FontWeight.w800, letterSpacingEm: -0.01),
    headlineMedium: role(28, 34, FontWeight.w800, letterSpacingEm: -0.01),
    headlineSmall: role(24, 30, FontWeight.w800, letterSpacingEm: -0.01),
    titleLarge: role(19, 26, FontWeight.w800),
    titleMedium: role(16, 24, FontWeight.w700),
    titleSmall: role(14, 20, FontWeight.w700),
    bodyLarge: role(16, 24, FontWeight.w500),
    bodyMedium: role(15, 22, FontWeight.w500),
    bodySmall: role(13, 18, FontWeight.w500),
    labelLarge: role(14, 20, FontWeight.w700),
    labelMedium: role(13, 18, FontWeight.w600),
    labelSmall: role(11.5, 16, FontWeight.w700, letterSpacingEm: 0.04),
  );
}
