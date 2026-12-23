import 'package:beui/beui.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

const _fruit = ['Apple', 'Banana', 'Cherry', 'Date'];

Widget _picker({
  String? defaultValue,
  ValueChanged<String>? onChanged,
  bool reduce = false,
}) {
  return beuiTestApp(
    BeuiWheelPicker(
      options: [
        for (final f in _fruit) BeuiWheelPickerOption(value: f, label: f),
      ],
      defaultValue: defaultValue,
      onChanged: onChanged,
      semanticLabel: 'Fruit',
    ),
    reduce: reduce,
  );
}

void main() {
  group('BeuiWheelPicker spin semantics', () {
    testWidgets('the value names the chosen row and the neighbours', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_picker(defaultValue: 'Banana'));
      await tester.pumpAndSettle();

      expect(
        tester.getSemantics(find.byType(BeuiWheelPicker)),
        isSemantics(
          label: 'Fruit',
          value: 'Banana',
          increasedValue: 'Cherry',
          decreasedValue: 'Apple',
          isEnabled: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('an assistive increase steps to the next row', (tester) async {
      final handle = tester.ensureSemantics();
      String? picked;
      await tester.pumpWidget(
        _picker(defaultValue: 'Banana', onChanged: (v) => picked = v),
      );
      await tester.pumpAndSettle();

      tester.semantics.performAction(
        find.semantics.byLabel('Fruit'),
        SemanticsAction.increase,
      );
      await tester.pumpAndSettle();
      expect(picked, 'Cherry');
      handle.dispose();
    });

    testWidgets(
      'reduced motion: each option is a button, the chosen one pressed',
      (tester) async {
        final handle = tester.ensureSemantics();
        await tester.pumpWidget(_picker(defaultValue: 'Cherry', reduce: true));
        await tester.pumpAndSettle();

        expect(
          tester.getSemantics(find.bySemanticsLabel('Cherry')),
          isSemantics(label: 'Cherry', isToggled: true),
        );
        expect(
          tester.getSemantics(find.bySemanticsLabel('Apple')),
          isSemantics(label: 'Apple', isToggled: false),
        );
        handle.dispose();
      },
    );
  });
}
