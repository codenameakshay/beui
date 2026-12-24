// A phone is 360px wide. Every demo must lay out there without overflowing or
// asserting, inside the same scrolling page the gallery gives it.
import 'package:beui/beui.dart';
import 'package:beui_example/explorer/catalog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('no demo overflows a phone', (tester) async {
    tester.view.physicalSize = const Size(360, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final bad = <String>[];
    for (final entry in kAllEntries) {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            fontFamily: 'Geist',
            extensions: [
              BeuiColors.of(BeuiColorTheme.defaultMono, Brightness.light),
            ],
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Center(child: Builder(builder: entry.builder)),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 16));
      Object? error;
      while ((error = tester.takeException()) != null) {
        final text = '$error';
        if (text.contains('overflowed') ||
            text.contains('Multiple exceptions') ||
            text.contains('constraints')) {
          bad.add('${entry.slug}: ${text.split('\n').first}');
        }
      }
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
    while (tester.takeException() != null) {}
    expect(bad, isEmpty);
  });
}
