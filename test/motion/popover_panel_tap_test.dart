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

  for (final morph in [false, true]) {
    testWidgets(
      'a ${morph ? 'morph' : 'goo'} panel takes taps, over the page',
      (tester) async {
        var hits = 0;
        var below = 0;
        final content = SizedBox(
          width: 160,
          height: 120,
          child: TextButton(onPressed: () => hits++, child: const Text('Item')),
        );
        const trigger = SizedBox(width: 80, height: 32, child: Text('Open'));
        await tester.pumpWidget(
          beuiTestApp(
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (morph)
                  BeuiMorphPopover(content: content, child: trigger)
                else
                  BeuiPopover(content: content, child: trigger),
                // Later on the page, so it used to paint over the panel.
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => below++,
                  child: const SizedBox(width: 300, height: 200),
                ),
              ],
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await _frames(tester, 800);
        await tester.tap(find.text('Item'));
        await _frames(tester, 100);
        expect(hits, 1);
        expect(below, 0);
      },
    );
  }
}
