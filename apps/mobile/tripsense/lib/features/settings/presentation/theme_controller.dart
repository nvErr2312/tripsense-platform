import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _prefKey = 'app_theme_mode';

/// User-chosen appearance; follows the system until the user picks one.
final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(
  ThemeModeController.new,
);

class ThemeModeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    unawaited(_restore());
    return ThemeMode.system;
  }

  Future<void> _restore() async {
    try {
      final name = (await SharedPreferences.getInstance()).getString(_prefKey);
      final match = ThemeMode.values.where((m) => m.name == name).firstOrNull;
      if (match != null && ref.mounted) state = match;
    } on Object {
      // Storage unavailable: keep following the system.
    }
  }

  Future<void> select(ThemeMode mode) async {
    state = mode;
    try {
      await (await SharedPreferences.getInstance()).setString(
        _prefKey,
        mode.name,
      );
    } on Object {
      // The choice still applies for this session.
    }
  }
}
