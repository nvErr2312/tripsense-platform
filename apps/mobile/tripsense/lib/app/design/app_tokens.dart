import 'package:flutter/material.dart';

/// Mobile design tokens. Direction and usage rules: `DESIGN.md`.
abstract final class AppRadius {
  static const double sm = 6; // radius - 4px
  static const double md = 8; // radius - 2px
  static const double lg = 10; // --radius (0.625rem)
  static const double xl = 14; // radius + 4px
  static const double control = 16; // fields; buttons are pills
  static const double thumb = 14; // photos inside a card or row
  static const double card = 20; // content cards
  static const double hero = 24; // photo cards and covers
  static const double xxl = 28; // sheets, dialogs, the Explore sheet
  static const double pill = 999;
}

abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;

  /// Horizontal page gutter.
  static const double page = 16;
}

/// Semantic palette (light/dark): the web's monochrome variables plus one
/// orange accent.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.background,
    required this.foreground,
    required this.card,
    required this.primary,
    required this.primaryForeground,
    required this.secondary,
    required this.muted,
    required this.mutedForeground,
    required this.accent,
    required this.border,
    required this.input,
    required this.ring,
    required this.destructive,
    required this.brand,
    required this.brandText,
    required this.brandSoft,
    required this.brandDeep,
    required this.emerald,
    required this.emeraldSoft,
    required this.amber,
    required this.amberSoft,
    required this.star,
    required this.blue,
  });

  final Color background;
  final Color foreground;
  final Color card;
  final Color primary;
  final Color primaryForeground;
  final Color secondary;
  final Color muted;
  final Color mutedForeground;
  final Color accent;
  final Color border;
  final Color input;
  final Color ring;
  final Color destructive;

  /// Orange accent for icons and marks; [brandText] for orange words.
  final Color brand;
  final Color brandText;
  final Color brandSoft;

  /// Orange surface that carries white text (5.2:1): the Explore band.
  final Color brandDeep;

  /// Status colours, dark enough to be used as text.
  final Color emerald;
  final Color emeraldSoft;
  final Color amber;
  final Color amberSoft;

  /// Rating stars only.
  final Color star;
  final Color blue;

  static const light = AppColors(
    background: Color(0xFFFFFFFF),
    foreground: Color(0xFF0A0A0A),
    card: Color(0xFFFFFFFF),
    primary: Color(0xFF171717),
    primaryForeground: Color(0xFFFAFAFA),
    secondary: Color(0xFFF5F5F5),
    muted: Color(0xFFF5F5F5),
    mutedForeground: Color(0xFF6B6B6B),
    accent: Color(0xFFF5F5F5),
    border: Color(0xFFE5E5E5),
    input: Color(0xFF8A8A8A), // field edge, 3.45:1 on white
    ring: Color(0xFFA1A1A1),
    destructive: Color(0xFFC8000A),
    brand: Color(0xFFEA580C),
    brandText: Color(0xFFC2410C),
    brandSoft: Color(0xFFFFF1E7),
    brandDeep: Color(0xFFC2410C),
    emerald: Color(0xFF047857),
    emeraldSoft: Color(0xFFECFDF5),
    amber: Color(0xFF92400E),
    amberSoft: Color(0xFFFEF3C7),
    star: Color(0xFFF59E0B),
    blue: Color(0xFF1D4ED8),
  );

  static const dark = AppColors(
    background: Color(0xFF0A0A0A),
    foreground: Color(0xFFFAFAFA),
    card: Color(0xFF171717),
    primary: Color(0xFFE5E5E5),
    primaryForeground: Color(0xFF171717),
    secondary: Color(0xFF262626),
    muted: Color(0xFF262626),
    mutedForeground: Color(0xFFA1A1A1),
    accent: Color(0xFF404040),
    border: Color(0xFF282828),
    input: Color(0xFF6B6B6B), // field edge, 3.6:1 on the dark page
    ring: Color(0xFF737373),
    destructive: Color(0xFFFF6467),
    brand: Color(0xFFFB923C),
    brandText: Color(0xFFFDBA74),
    brandSoft: Color(0xFF2A1A10),
    brandDeep: Color(0xFF9A3412),
    emerald: Color(0xFF34D399),
    emeraldSoft: Color(0xFF0B2A20),
    amber: Color(0xFFFBBF24),
    amberSoft: Color(0xFF2E2208),
    star: Color(0xFFFBBF24),
    blue: Color(0xFF60A5FA),
  );

  @override
  AppColors copyWith() => this;

  @override
  AppColors lerp(AppColors? other, double t) =>
      t < 0.5 ? this : (other ?? this);
}

extension AppColorsContext on BuildContext {
  AppColors get colors =>
      Theme.of(this).extension<AppColors>() ?? AppColors.light;
}

/// Depth is for things floating over content; cards use borders.
abstract final class AppShadows {
  static const float = [
    BoxShadow(
      color: Color(0x1A000000),
      blurRadius: 24,
      spreadRadius: -6,
      offset: Offset(0, 8),
    ),
    BoxShadow(
      color: Color(0x0A000000),
      blurRadius: 8,
      spreadRadius: -2,
      offset: Offset(0, 2),
    ),
  ];
}

/// Soft fill and strong mark pairs that tell neighbouring things apart:
/// service shortcuts, menu rows, people and list art. Never for buttons or
/// text blocks; black stays the action colour, orange the brand.
enum AppTone {
  orange(0xFFFFF1E7, 0xFFC2410C, 0xFF2A1A10, 0xFFFDBA74),
  rose(0xFFFDECEF, 0xFFBE123C, 0xFF2E1219, 0xFFFDA4AF),
  teal(0xFFE3F5F2, 0xFF0F766E, 0xFF0C2623, 0xFF5EEAD4),
  blue(0xFFE9F1FE, 0xFF1D4ED8, 0xFF111D36, 0xFF93C5FD),
  amber(0xFFFEF3C7, 0xFF92400E, 0xFF2A2008, 0xFFFCD34D);

  const AppTone(this._soft, this._strong, this._softDark, this._strongDark);

  final int _soft;
  final int _strong;
  final int _softDark;
  final int _strongDark;

  /// The same name or id always gets the same tone.
  static AppTone of(String seed) =>
      values[seed.codeUnits.fold(0, (a, b) => a + b) % values.length];

  Color soft(BuildContext context) => Color(
    Theme.of(context).brightness == Brightness.dark ? _softDark : _soft,
  );

  Color strong(BuildContext context) => Color(
    Theme.of(context).brightness == Brightness.dark ? _strongDark : _strong,
  );
}
