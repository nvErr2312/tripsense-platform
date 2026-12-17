import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/ui/keyboard.dart';
import '../features/notifications/presentation/notification_host.dart';
import '../features/settings/presentation/locale_controller.dart';
import '../features/settings/presentation/theme_controller.dart';
import '../l10n/gen/app_localizations.dart';
import 'app_router.dart';
import 'app_theme.dart';

class TripSenseApp extends ConsumerWidget {
  const TripSenseApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      scrollBehavior: dismissKeyboardOnDrag,
      builder: (_, child) =>
          DismissKeyboard(child: NotificationHost(child: child!)),
      onGenerateTitle: (context) => AppLocalizations.of(context).appName,
      theme: buildTripSenseTheme(),
      darkTheme: buildTripSenseTheme(brightness: Brightness.dark),
      themeMode: ref.watch(themeModeProvider),
      routerConfig: ref.watch(appRouterProvider),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: supportedAppLocales,
      locale: ref.watch(localeProvider),
      // Vietnamese is the default when the device language is unsupported.
      localeResolutionCallback: (locale, supported) => supported.firstWhere(
        (candidate) => candidate.languageCode == locale?.languageCode,
        orElse: () => supported.first,
      ),
    );
  }
}
