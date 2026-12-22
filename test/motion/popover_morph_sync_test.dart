import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

Future<void> _frames(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  testWidgets(
    'Escape inside a modal closes the morph popover and leaves the modal open',
    (tester) async {
      var modalDismissals = 0;
      await tester.pumpWidget(
        beuiTestApp(
          BeuiOverlay(
            open: true,
            barrier: false,
            onDismiss: () => modalDismissals++,
            overlayBuilder: (context, animation, link) => Center(
              child: BeuiMorphPopover(
                defaultOpen: true,
                content: const SizedBox(
                  width: 120,
                  height: 40,
                  child: Text('Morph panel'),
                ),
                child: const SizedBox(width: 80, height: 40),
              ),
            ),
            child: const SizedBox.shrink(),
          ),
        ),
      );
      await _frames(tester, 600);
      expect(find.text('Morph panel'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _frames(tester, 400);
      expect(find.text('Morph panel'), findsNothing);
      expect(modalDismissals, 0, reason: 'only the popover is innermost');

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(modalDismissals, 1);
    },
  );

  testWidgets(
    'a tap outside closes the morph popover, and a tap inside keeps it open',
    (tester) async {
      final changes = <bool>[];
      await tester.pumpWidget(
        beuiTestApp(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              BeuiMorphPopover(
                onOpenChange: changes.add,
                content: const SizedBox(
                  width: 120,
                  height: 40,
                  child: Text('Inside'),
                ),
                child: const SizedBox(
                  key: ValueKey('morph-trigger'),
                  width: 80,
                  height: 40,
                ),
              ),
              const SizedBox(width: 10, height: 10),
            ],
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('morph-trigger')));
      await _frames(tester, 600);
      expect(changes, [true]);
      expect(find.text('Inside'), findsOneWidget);

      // A tap on the panel itself is not an outside tap.
      await tester.tap(find.text('Inside'));
      await _frames(tester, 300);
      expect(changes, [true]);

      await tester.tapAt(const Offset(5, 590));
      await _frames(tester, 400);
      expect(changes, [true, false]);
    },
  );
}
