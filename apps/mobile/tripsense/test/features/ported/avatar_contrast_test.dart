import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip/app/app_theme.dart';
import 'package:trip/features/community/domain/community.dart';
import 'package:trip/features/community/presentation/widgets/post_card.dart';

void main() {
  testWidgets('avatar initial is readable on its light background', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTripSenseTheme(),
        home: const Material(
          child: UserAvatar(
            author: PostAuthor(id: 'u', name: 'Traveller'),
          ),
        ),
      ),
    );

    final text = tester.widget<RichText>(
      find.descendant(
        of: find.byType(UserAvatar),
        matching: find.byType(RichText),
      ),
    );
    final color = text.text.style!.color!;
    expect(color.computeLuminance(), lessThan(0.3));
  });
}
