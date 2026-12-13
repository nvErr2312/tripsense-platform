import 'package:flutter/material.dart';

/// Bundled Nunito (variable, assets/fonts, SIL OFL): rounded terminals and full
/// Vietnamese coverage. The app keeps its own typeface; only colours follow web.
const appFontFamily = 'Nunito';

/// Type scale from `DESIGN.md`.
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

  // Nunito is round and light-stroked: heavier titles, body at w500.
  final title = role(26, 32, FontWeight.w800, letterSpacingEm: -0.01);
  final section = role(19, 26, FontWeight.w800);
  return TextTheme(
    displayLarge: role(32, 38, FontWeight.w800, letterSpacingEm: -0.015),
    displayMedium: title,
    displaySmall: role(23, 30, FontWeight.w800, letterSpacingEm: -0.01),
    headlineMedium: title,
    headlineSmall: role(23, 30, FontWeight.w800, letterSpacingEm: -0.01),
    titleLarge: section,
    titleMedium: role(16, 22, FontWeight.w700),
    titleSmall: role(14.5, 20, FontWeight.w700),
    bodyLarge: role(16, 24, FontWeight.w500),
    bodyMedium: role(15, 22, FontWeight.w500),
    bodySmall: role(13, 18, FontWeight.w500),
    labelLarge: role(14.5, 20, FontWeight.w700),
    labelMedium: role(13, 18, FontWeight.w600),
    labelSmall: role(12, 16, FontWeight.w600),
  );
}
