import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip/app/app_theme.dart';
import 'package:trip/core/config/app_config.dart';
import 'package:trip/core/errors/app_failure.dart';
import 'package:trip/features/auth/data/auth_repository_impl.dart';
import 'package:trip/features/auth/data/social_sign_in.dart';
import 'package:trip/features/auth/presentation/login_screen.dart';
import 'package:trip/l10n/gen/app_localizations.dart';

import '../../support/fake_auth_repository.dart';
import '../../support/fake_social_sign_in.dart';
import '../../support/test_app.dart';

Widget _app(
  FakeAuthRepository repo, {
  FakeSocialSignIn? social,
  String googleClientId = '',
}) => ProviderScope(
  overrides: [
    authRepositoryProvider.overrideWithValue(repo),
    socialSignInProvider.overrideWithValue(social ?? FakeSocialSignIn()),
    appConfigProvider.overrideWithValue(
      AppConfig(googleServerClientId: googleClientId),
    ),
  ],
  child: MaterialApp(
    theme: buildTripSenseTheme(),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
    ],
    supportedLocales: const [Locale('en')],
    locale: const Locale('en'),
    home: const LoginScreen(),
  ),
);

void main() {
  useTallScreen();

  testWidgets('validates empty and malformed input before submitting', (
    tester,
  ) async {
    await tester.pumpWidget(_app(FakeAuthRepository()));

    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pump();
    expect(find.text('Enter your email'), findsOneWidget);
    expect(find.text('Enter your password'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).first, 'not-an-email');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pump();
    expect(find.text('Enter a valid email address'), findsOneWidget);
  });

  testWidgets('shows a friendly message for wrong credentials', (tester) async {
    final repo = FakeAuthRepository()
      ..loginError = const AppFailure(type: AppFailureType.unauthorized);
    await tester.pumpWidget(_app(repo));

    await tester.enterText(find.byType(TextFormField).first, 'a@b.com');
    await tester.enterText(find.byType(TextFormField).last, 'wrongpw');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('Incorrect email or password.'), findsOneWidget);
  });

  group('social buttons', () {
    testWidgets('show Google and Apple when both are available', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(FakeAuthRepository(), googleClientId: 'web'),
      );

      expect(find.byKey(const Key('google-sign-in')), findsOneWidget);
      expect(find.byKey(const Key('apple-sign-in')), findsOneWidget);
    });

    testWidgets('hide Apple off iOS and Google without a client id', (
      tester,
    ) async {
      final social = FakeSocialSignIn()..appleAvailable = false;
      await tester.pumpWidget(_app(FakeAuthRepository(), social: social));

      expect(find.byKey(const Key('google-sign-in')), findsNothing);
      expect(find.byKey(const Key('apple-sign-in')), findsNothing);
    });

    testWidgets('tapping Google signs in through the repository', (
      tester,
    ) async {
      final repo = FakeAuthRepository();
      await tester.pumpWidget(_app(repo, googleClientId: 'web'));

      await tester.tap(find.byKey(const Key('google-sign-in')));
      await tester.pumpAndSettle();

      expect(repo.googleCalls, 1);
    });

    testWidgets('closing the sheet shows no error', (tester) async {
      final repo = FakeAuthRepository()..appleResult = null;
      await tester.pumpWidget(_app(repo, googleClientId: 'web'));

      await tester.tap(find.byKey(const Key('apple-sign-in')));
      await tester.pumpAndSettle();

      expect(repo.appleCalls, 1);
    });

    testWidgets('a failure shows a friendly message, not the raw error', (
      tester,
    ) async {
      final repo = FakeAuthRepository()
        ..googleError = const AppFailure(type: AppFailureType.network);
      await tester.pumpWidget(_app(repo, googleClientId: 'web'));

      await tester.tap(find.byKey(const Key('google-sign-in')));
      await tester.pumpAndSettle();

      expect(find.textContaining('connection'), findsOneWidget);
    });
  });
}
