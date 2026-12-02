import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip/features/planner/presentation/planner_widgets.dart';

void main() {
  testWidgets('italic and bold markers are rendered, not shown', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Material(
          child: AssistantText('*Nhẹ nhàng "mood".*\n**Day 1**\n2 * 3 = 6'),
        ),
      ),
    );

    expect(find.textContaining('*Nhẹ', findRichText: true), findsNothing);
    expect(
      find.textContaining('Nhẹ nhàng', findRichText: true),
      findsOneWidget,
    );
    expect(find.textContaining('**', findRichText: true), findsNothing);
    expect(
      find.textContaining('2 * 3 = 6', findRichText: true),
      findsOneWidget,
    );
  });
}
