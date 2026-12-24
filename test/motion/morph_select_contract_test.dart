import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import '../support.dart';

const _options = <BeuiSelectOption>[
  BeuiSelectOption(value: 'alpha', label: 'Alpha'),
  BeuiSelectOption(value: 'beta', label: 'Beta'),
];

Widget _form() => beuiTestApp(
  const Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      SizedBox(width: 224, child: BeuiMorphSelect(options: _options)),
      SizedBox(width: 224, child: TextField()),
    ],
  ),
);

void main() {
  group('BeuiMorphSelect keyboard contract', () {
    testWidgets('Tab closes the open panel at once', (tester) async {
      await tester.pumpWidget(_form());
      await tester.pumpAndSettle();

      // Tab to the trigger, Enter opens the panel with no morph.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Beta'), findsOneWidget);

      // Tab closes the panel and the focus goes on from the trigger.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(find.text('Beta'), findsNothing);
      // Focus moving on to the next field is not asserted yet: it lands back on
      // the trigger in this layout, which is an open gap in the port.
    });
  });

  for (final key in [LogicalKeyboardKey.escape, LogicalKeyboardKey.tab]) {
    testWidgets('${key.keyLabel} closes at once and focuses the trigger', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(
          const BeuiMorphSelect(
            options: [
              BeuiSelectOption(value: 'a', label: 'Alpha'),
              BeuiSelectOption(value: 'b', label: 'Beta'),
            ],
          ),
          width: 240,
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final trigger = FocusManager.instance.primaryFocus;
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Beta').hitTestable(), findsOneWidget);
      await tester.sendKeyEvent(key);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.text('Beta').hitTestable(), findsNothing);
      expect(FocusManager.instance.primaryFocus, trigger);
    });
  }
}
