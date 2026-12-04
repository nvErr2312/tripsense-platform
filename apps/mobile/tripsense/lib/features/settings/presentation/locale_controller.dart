import 'dart:async';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const supportedAppLocales = [Locale('vi'), Locale('en')];
const _prefKey = 'app_locale';

/// User-chosen language; null follows the device (Vietnamese fallback).
final localeProvider = NotifierProvider<LocaleController, Locale?>(
  LocaleController.new,
);

class LocaleController extends Notifier<Locale?> {
  @override
  Locale? build() {
    unawaited(_restore());
    return null;
  }

  Future<void> _restore() async {
    try {
      final code = (await SharedPreferences.getInstance()).getString(_prefKey);
      final match = supportedAppLocales
          .where((l) => l.languageCode == code)
          .firstOrNull;
      if (match != null) state = match;
    } on Object {
      // Storage unavailable: keep following the device language.
    }
  }

  Future<void> select(Locale locale) async {
    state = locale;
    try {
      await (await SharedPreferences.getInstance()).setString(
        _prefKey,
        locale.languageCode,
      );
    } on Object {
      // The choice still applies for this session.
    }
  }
}
