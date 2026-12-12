import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip/core/ui/keyboard.dart';

void main() {
  Future<FocusNode> pump(WidgetTester tester) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(
      MaterialApp(
        scrollBehavior: dismissKeyboardOnDrag,
        builder: (_, child) => DismissKeyboard(child: child!),
        home: Scaffold(
          body: Column(
            children: [
              TextField(focusNode: focus),
              const SizedBox(height: 120, child: Text('blank')),
              Expanded(
                child: ListView(
                  children: [
                    for (var i = 0; i < 40; i++)
                      SizedBox(height: 48, key: Key('$i')),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(focus.hasFocus, isTrue);
    return focus;
  }

  testWidgets('tapping outside the field closes the keyboard', (tester) async {
    final focus = await pump(tester);

    await tester.tap(find.text('blank'));
    await tester.pump();

    expect(focus.hasFocus, isFalse);
  });

  testWidgets('dragging a list closes the keyboard', (tester) async {
    final focus = await pump(tester);

    await tester.drag(find.byType(ListView), const Offset(0, -200));
    await tester.pump();

    expect(focus.hasFocus, isFalse);
  });
}
