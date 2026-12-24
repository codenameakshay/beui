// A shadow paints under the whole box. On a box without a colour of its own it
// is a solid block, not a ring.
import 'package:beui/beui.dart';
import 'package:beui/src/motion/_focus_ring.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

bool _shadowOnNothing(Widget widget) {
  final decoration = switch (widget) {
    DecoratedBox(:final decoration) => decoration,
    _ => null,
  };
  return decoration is BoxDecoration &&
      (decoration.color?.a ?? 0) == 0 &&
      decoration.gradient == null &&
      (decoration.boxShadow ?? const []).any((s) => s.blurRadius == 0);
}

void main() {
  Future<void> focus(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(beuiTestApp(width: 600, child));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(find.byWidgetPredicate(_shadowOnNothing), findsNothing);
  }

  testWidgets('arc picker rings the chosen option only', (tester) async {
    await focus(
      tester,
      const BeuiArcPicker(
        defaultValue: 'b',
        options: [
          BeuiArcPickerOption(value: 'a', label: 'Dawn'),
          BeuiArcPickerOption(value: 'b', label: 'Noon'),
          BeuiArcPickerOption(value: 'c', label: 'Dusk'),
        ],
      ),
    );
    final ringed = find.byWidgetPredicate(
      (widget) => widget is BeuiFocusRing && widget.focused,
    );
    expect(ringed, findsOneWidget);
    expect(
      find.descendant(of: ringed, matching: find.text('Noon')),
      findsOneWidget,
    );
  });

  testWidgets('a donut legend row is outlined and does not move', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        width: 600,
        const BeuiDonutChart(
          selectedId: 'b',
          segments: [
            BeuiDonutSegment(id: 'a', label: 'One', value: 3),
            BeuiDonutSegment(id: 'b', label: 'Two', value: 5),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byWidgetPredicate(_shadowOnNothing), findsNothing);
    final row = find.byKey(const ValueKey('donut-legend-a'));
    final before = tester.getRect(row);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.getRect(row), before);
    }
    expect(find.byWidgetPredicate(_shadowOnNothing), findsNothing);
    final outlined = tester.widget<AnimatedContainer>(
      find.descendant(of: row, matching: find.byType(AnimatedContainer)).first,
    );
    expect((outlined.decoration! as BoxDecoration).border!.top.width, 2);
  });

  testWidgets('see-through controls stay see-through with focus', (
    tester,
  ) async {
    for (final control in <Widget>[
      BeuiButton(
        variant: BeuiButtonVariant.ghost,
        onPressed: () {},
        child: const Text('Ghost'),
      ),
      BeuiCheckbox(value: false, label: 'Box', onChanged: (_) {}),
      const BeuiRadioGroup<String>(
        defaultValue: 'x',
        items: [BeuiRadioItem(value: 'x', label: 'X')],
      ),
      const BeuiCollapsible(child: BeuiCollapsibleTrigger(child: Text('More'))),
    ]) {
      await focus(tester, control);
      await tester.pumpWidget(const SizedBox());
    }
  });
}
