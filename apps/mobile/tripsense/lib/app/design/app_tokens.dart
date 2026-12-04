import 'package:flutter/material.dart';

/// Mobile design tokens. Orange is the brand colour of the app (the web keeps
/// its monochrome palette), with sea teal as the supporting accent.
abstract final class AppRadius {
  static const double sm = 6; // radius - 4px
  static const double md = 8; // radius - 2px
  static const double lg = 10; // --radius (0.625rem)
  static const double xl = 14; // radius + 4px
  static const double xxl = 24; // rounded-3xl (modals, sheets)
  static const double card = 20; // content cards (places, trips)
  static const double hero = 32; // hero banners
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

/// Semantic palette (light/dark) from the web CSS variables.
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
    required this.emerald,
    required this.emeraldSoft,
    required this.amber,
    required this.amberSoft,
    required this.blue,
    required this.rose,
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

  /// Brand highlights used across the web (emerald-500/600, amber-500).
  final Color emerald;
  final Color emeraldSoft;
  final Color amber;
  final Color amberSoft;
  final Color blue;
  final Color rose;

  static const light = AppColors(
    background: Color(0xFFFFFCFA),
    foreground: Color(0xFF2B1A12),
    card: Color(0xFFFFFFFF),
    primary: Color(0xFFD9480F),
    primaryForeground: Color(0xFFFFFFFF),
    secondary: Color(0xFFFFF1E8),
    muted: Color(0xFFF7F0EB),
    mutedForeground: Color(0xFF7A6A62),
    accent: Color(0xFFFFE4D1),
    border: Color(0xFFF0E3DA),
    input: Color(0xFFF0E3DA),
    ring: Color(0xFFC9A996),
    destructive: Color(0xFFD4183D),
    emerald: Color(0xFF0E8F6E),
    emeraldSoft: Color(0xFFE7F7F1),
    amber: Color(0xFFF59F0B),
    amberSoft: Color(0xFFFFF6E0),
    blue: Color(0xFF0E7C9B),
    rose: Color(0xFFF0445A),
  );

  static const dark = AppColors(
    background: Color(0xFF17110E),
    foreground: Color(0xFFFBF1EB),
    card: Color(0xFF221A15),
    primary: Color(0xFFFF8A3D),
    primaryForeground: Color(0xFF2B1000),
    secondary: Color(0xFF35241A),
    muted: Color(0xFF2A201A),
    mutedForeground: Color(0xFFBBA89D),
    accent: Color(0xFF45301F),
    border: Color(0xFF35281F),
    input: Color(0xFF45342A),
    ring: Color(0xFF8A6E5E),
    destructive: Color(0xFFFF6B7F),
    emerald: Color(0xFF4FD1AE),
    emeraldSoft: Color(0xFF0E2A22),
    amber: Color(0xFFFBBF3A),
    amberSoft: Color(0xFF2E2208),
    blue: Color(0xFF5BC0DE),
    rose: Color(0xFFFF7A8B),
  );

  @override
  AppColors copyWith() => this;

  @override
  AppColors lerp(AppColors? other, double t) =>
      t < 0.5 ? this : (other ?? this);
}

extension AppColorsContext on BuildContext {
  AppColors get colors => Theme.of(this).extension<AppColors>()!;
}

/// Shadows: --shadow-card / --shadow-float.
abstract final class AppShadows {
  /// Soft lift for content cards: replaces heavy outlines on photo cards.
  static const soft = [
    BoxShadow(color: Color(0x1FB4531B), blurRadius: 20, offset: Offset(0, 8)),
    BoxShadow(color: Color(0x0A000000), blurRadius: 3, offset: Offset(0, 1)),
  ];

  static const card = [
    BoxShadow(color: Color(0x0D000000), blurRadius: 3, offset: Offset(0, 1)),
  ];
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

/// Brand sunset gradient (hero headers, photo fallbacks, logo).
abstract final class AppGradients {
  static const hero = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFF9A3D), Color(0xFFF76A12), Color(0xFFD9480F)],
  );

  /// Soft white glow at the top-right + dark fade, as on the web hero.
  static const heroOverlay = RadialGradient(
    center: Alignment.topRight,
    radius: 1.2,
    colors: [Color(0x33FFFFFF), Color(0x00000000), Color(0x1F000000)],
    stops: [0, 0.5, 1],
  );
}
