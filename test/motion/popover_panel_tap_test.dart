import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

Future<void> _frames(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  testWidgets('a tap on an open goo popover panel keeps it open', (
    tester,
  ) async {
    final changes = <bool>[];
    await tester.pumpWidget(
      beuiTestApp(
        BeuiPopover(
          onOpenChange: changes.add,
          content: const SizedBox(
            width: 120,
            height: 40,
            child: Text('Inside'),
          ),
          child: const SizedBox(
            key: ValueKey('trigger'),
            width: 80,
            height: 40,
            child: DecoratedBox(
              decoration: BoxDecoration(color: Color(0x00000000)),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('trigger')));
    await _frames(tester, 600);
    expect(changes, [true]);

    // The panel hangs below the trigger, outside the trigger's own box.
    await tester.tap(find.text('Inside'));
    await _frames(tester, 300);
    expect(changes, [true], reason: 'a tap inside the panel is not outside');

    await tester.tapAt(const Offset(5, 590));
    await _frames(tester, 300);
    expect(changes, [true, false]);
  });
}
