import 'package:beui/beui.dart';
import 'package:beui_example/demos/popover_demo.dart';
import 'package:beui_example/explorer/explorer_app.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the demo popover opens by keyboard and by pointer', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: beuiGalleryTheme(BeuiColorTheme.defaultMono, Brightness.light),
        home: const Scaffold(body: Builder(builder: popoverDemo)),
      ),
    );
    await tester.pumpAndSettle();
    bool open() =>
        tester.widget<BeuiPopover>(find.byType(BeuiPopover).first).open!;
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(open(), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(open(), isFalse);
    await tester.tap(find.text('Edit profile').first);
    await tester.pumpAndSettle();
    expect(open(), isTrue);
  });
}
