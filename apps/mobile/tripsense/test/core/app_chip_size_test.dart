import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip/app/app_theme.dart';
import 'package:trip/core/ui/app_chip.dart';

void main() {
  testWidgets('AppChip hit area is at least 44dp tall', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTripSenseTheme(),
        home: Scaffold(
          body: Center(
            child: AppChip(label: const Text('Ẩm thực'), onSelected: (_) {}),
          ),
        ),
      ),
    );
    expect(
      tester.getSize(find.byType(InkWell)).height,
      greaterThanOrEqualTo(44),
    );
  });
}
