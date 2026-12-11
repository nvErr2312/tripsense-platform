import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:trip/app/routes.dart';
import 'package:trip/core/ui/safe_pop.dart';

Widget _app(String initial) {
  final router = GoRouter(
    initialLocation: initial,
    routes: [
      GoRoute(
        path: Routes.explore,
        builder: (_, _) => const Scaffold(body: Text('explore')),
      ),
      GoRoute(
        path: Routes.settings,
        builder: (context, _) => Scaffold(
          appBar: AppBar(leading: linkBack(context), title: const Text('s')),
        ),
      ),
    ],
  );
  return MaterialApp.router(routerConfig: router);
}

void main() {
  testWidgets('a screen opened from a link goes back to Explore', (
    tester,
  ) async {
    await tester.pumpWidget(_app(Routes.settings));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('link-back')));
    await tester.pumpAndSettle();
    expect(find.text('explore'), findsOneWidget);
  });

  testWidgets('a pushed screen keeps the normal back arrow', (tester) async {
    await tester.pumpWidget(_app(Routes.explore));
    await tester.pumpAndSettle();
    unawaited(
      GoRouter.of(tester.element(find.text('explore'))).push(Routes.settings),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('link-back')), findsNothing);
    expect(find.byType(BackButton), findsOneWidget);
  });
}
