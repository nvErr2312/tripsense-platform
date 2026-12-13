import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip/app/app_theme.dart';
import 'package:trip/features/community/domain/community.dart';
import 'package:trip/features/community/presentation/widgets/post_card.dart';
import 'package:trip/l10n/gen/app_localizations.dart';

Widget _host(double textScale) => ProviderScope(
  child: MaterialApp(
    theme: buildTripSenseTheme(),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(textScale)),
      child: child!,
    ),
    home: Scaffold(
      body: SizedBox(
        width: 360,
        child: PostCard(
          post: SocialPost(
            id: 'p1',
            type: PostType.standard,
            author: const PostAuthor(
              id: 'u1',
              name: 'TripSense traveler 888D4FB1 with a very long display name',
            ),
            content: 'audit seeded post',
            createdAt: DateTime(2026, 12, 1),
          ),
          onChanged: (_) {},
        ),
      ),
    ),
  ),
);

void main() {
  for (final scale in [1.0, 1.3, 1.6]) {
    testWidgets('post header does not overflow at text scale $scale', (
      tester,
    ) async {
      await tester.pumpWidget(_host(scale));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('like and comment buttons are at least 44dp tall', (
    tester,
  ) async {
    await tester.pumpWidget(_host(1));
    await tester.pump();
    for (final key in ['like-p1', 'comment-p1']) {
      final size = tester.getSize(find.byKey(Key(key)));
      expect(size.height, greaterThanOrEqualTo(44), reason: key);
    }
  });
}
