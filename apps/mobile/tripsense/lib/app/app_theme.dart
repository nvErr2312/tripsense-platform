import 'package:flutter/material.dart';

import 'design/app_tokens.dart';
import 'design/app_typography.dart';

/// Control heights used on web (h-12 buttons/inputs, h-14 option rows).
const controlHeight = 48.0;
const inputHeight = 56.0;

/// Material theme built from the design tokens (DESIGN.md): neutral palette,
/// pill buttons, 16px fields and 28px sheets.
ThemeData buildTripSenseTheme({Brightness brightness = Brightness.light}) {
  final c = brightness == Brightness.dark ? AppColors.dark : AppColors.light;
  final textTheme = buildAppTextTheme(c.foreground);

  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.primary,
    onPrimary: c.primaryForeground,
    secondary: c.secondary,
    onSecondary: c.primary,
    secondaryContainer: c.accent,
    onSecondaryContainer: c.foreground,
    tertiary: c.brand,
    onTertiary: Colors.white,
    error: c.destructive,
    onError: Colors.white,
    surface: c.background,
    onSurface: c.foreground,
    onSurfaceVariant: c.mutedForeground,
    outline: c.ring,
    outlineVariant: c.border,
    surfaceContainerLowest: c.background,
    surfaceContainerLow: c.card,
    surfaceContainer: c.muted,
    surfaceContainerHigh: c.muted,
    surfaceContainerHighest: c.accent,
  );

  const pill = StadiumBorder();
  final control = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(AppRadius.control),
  );
  final hairline = BorderSide(color: c.border);
  final buttonText = textTheme.labelLarge?.copyWith(fontSize: 15);

  OutlineInputBorder inputBorder(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.control),
        borderSide: BorderSide(color: color, width: width),
      );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: c.background,
    textTheme: textTheme,
    extensions: [c],
    splashFactory: InkRipple.splashFactory,
    appBarTheme: AppBarTheme(
      backgroundColor: c.background,
      foregroundColor: c.foreground,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: textTheme.titleLarge?.copyWith(fontSize: 18),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: c.primary,
      foregroundColor: c.primaryForeground,
      shape: pill,
      elevation: 2,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: c.primary),
    tabBarTheme: TabBarThemeData(
      labelColor: c.foreground,
      unselectedLabelColor: c.mutedForeground,
      indicatorColor: c.primary,
      dividerColor: c.border,
      labelStyle: textTheme.labelLarge,
      unselectedLabelStyle: textTheme.labelLarge,
    ),
    listTileTheme: ListTileThemeData(iconColor: c.foreground),
    dividerTheme: DividerThemeData(color: c.border, space: 1, thickness: 1),
    cardTheme: CardThemeData(
      color: c.card,
      elevation: 0,
      margin: EdgeInsets.zero,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: hairline,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.muted,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      border: inputBorder(Colors.transparent),
      enabledBorder: inputBorder(c.input),
      disabledBorder: inputBorder(Colors.transparent),
      focusedBorder: inputBorder(c.primary, 1.5),
      errorBorder: inputBorder(c.destructive),
      focusedErrorBorder: inputBorder(c.destructive, 1.5),
      labelStyle: textTheme.bodyMedium?.copyWith(color: c.mutedForeground),
      // Flutter draws a floating label at 75% of this size: 16 gives 12.
      floatingLabelStyle: textTheme.bodyLarge?.copyWith(
        color: c.mutedForeground,
      ),
      hintStyle: textTheme.bodyMedium?.copyWith(color: c.mutedForeground),
      prefixIconColor: c.primary,
      suffixStyle: textTheme.bodyMedium?.copyWith(
        color: c.mutedForeground,
        fontWeight: FontWeight.w600,
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: c.background,
        foregroundColor: c.foreground,
        selectedBackgroundColor: c.primary,
        selectedForegroundColor: c.primaryForeground,
        side: hairline,
        textStyle: textTheme.labelLarge,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: c.primary,
        foregroundColor: c.primaryForeground,
        disabledBackgroundColor: c.primary.withValues(alpha: 0.4),
        disabledForegroundColor: c.primaryForeground.withValues(alpha: 0.9),
        minimumSize: const Size.fromHeight(controlHeight),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        shape: pill,
        elevation: 0,
        textStyle: buttonText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: c.foreground,
        minimumSize: const Size.fromHeight(controlHeight),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        shape: pill,
        side: hairline,
        textStyle: buttonText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: c.foreground,
        shape: pill,
        textStyle: buttonText,
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: c.background,
      selectedColor: c.primary,
      labelStyle: textTheme.labelMedium,
      secondaryLabelStyle: textTheme.labelMedium?.copyWith(
        color: c.primaryForeground,
      ),
      checkmarkColor: c.primaryForeground,
      side: hairline,
      shape: pill,
      showCheckmark: false,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.background,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      height: 64,
      indicatorColor: Colors.transparent,
      overlayColor: WidgetStateProperty.all(Colors.transparent),
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 24,
          color: states.contains(WidgetState.selected)
              ? c.foreground
              : c.mutedForeground,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => textTheme.labelSmall?.copyWith(
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
          color: states.contains(WidgetState.selected)
              ? c.foreground
              : c.mutedForeground,
        ),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: c.primary,
      contentTextStyle: textTheme.bodyMedium?.copyWith(
        color: c.primaryForeground,
      ),
      shape: control,
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: c.background,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.xxl),
      ),
      headerBackgroundColor: c.background,
      headerForegroundColor: c.foreground,
      headerHeadlineStyle: textTheme.titleLarge,
      headerHelpStyle: textTheme.bodySmall?.copyWith(color: c.mutedForeground),
      dayStyle: textTheme.bodyMedium,
      weekdayStyle: textTheme.bodySmall?.copyWith(color: c.mutedForeground),
      yearStyle: textTheme.bodyMedium,
      dayForegroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? c.primaryForeground
            : c.foreground,
      ),
      dayBackgroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? c.primary : null,
      ),
      todayForegroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? c.primaryForeground
            : c.brandText,
      ),
      todayBorder: BorderSide(color: c.brandText),
      rangeSelectionBackgroundColor: c.brandSoft,
      confirmButtonStyle: TextButton.styleFrom(foregroundColor: c.foreground),
      cancelButtonStyle: TextButton.styleFrom(
        foregroundColor: c.mutedForeground,
      ),
    ),
    timePickerTheme: TimePickerThemeData(
      backgroundColor: c.background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.xxl),
      ),
      dialHandColor: c.primary,
      hourMinuteShape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.control),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.background,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.xxl),
      ),
    ),
    badgeTheme: BadgeThemeData(
      backgroundColor: c.brandText,
      textColor: Colors.white,
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(minimumSize: const Size(44, 44)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.background,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.xxl),
        ),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: c.card,
      surfaceTintColor: Colors.transparent,
      elevation: 6,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        side: BorderSide(color: c.border),
      ),
    ),
  );
}
