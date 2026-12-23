import 'package:beui/beui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

const _opts = [
  BeuiArcPickerOption(value: 'a', label: 'Alpha'),
  BeuiArcPickerOption(value: 'b', label: 'Beta'),
  BeuiArcPickerOption(value: 'c', label: 'Gamma'),
];

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 60; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  group('BeuiArcPicker strings', () {
    testWidgets('labels override the group name, the hint and the empty text', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        beuiTestApp(
          const BeuiArcPicker(
            options: [],
            labels: {'label': 'Elige', 'empty': 'Sin opciones'},
          ),
        ),
      );
      await _settle(tester);

      expect(find.bySemanticsLabel('Elige'), findsOneWidget);
      expect(find.text('Sin opciones'), findsOneWidget);
      expect(find.text('No options'), findsNothing);
      handle.dispose();
    });

    testWidgets('the vertical hint is read for a left or right arc', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        beuiTestApp(
          const BeuiArcPicker(
            options: _opts,
            side: BeuiArcPickerSide.right,
            labels: {'instructionsVertical': 'Arrastra en vertical.'},
          ),
        ),
      );
      await _settle(tester);

      expect(
        tester.getSemantics(find.bySemanticsLabel('Choose an option')),
        isSemantics(hint: 'Arrastra en vertical.'),
      );
      handle.dispose();
    });

    testWidgets('semanticLabel prop still wins over the labels map', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        beuiTestApp(
          const BeuiArcPicker(
            options: _opts,
            semanticLabel: 'Speed',
            labels: {'label': 'Elige'},
          ),
        ),
      );
      await _settle(tester);

      expect(find.bySemanticsLabel('Speed'), findsOneWidget);
      expect(find.bySemanticsLabel('Elige'), findsNothing);
      handle.dispose();
    });
  });

  group('BeuiArcPicker keyboard', () {
    testWidgets('Tab to the picker, then arrow down chooses the next option', (
      tester,
    ) async {
      String? chosen;
      await tester.pumpWidget(
        beuiTestApp(
          BeuiArcPicker(
            options: _opts,
            defaultValue: 'a',
            onChanged: (v) => chosen = v,
          ),
        ),
      );
      await _settle(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await _settle(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await _settle(tester);

      expect(chosen, 'b');
    });
  });
}
