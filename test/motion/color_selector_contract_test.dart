import 'package:beui/beui.dart';
import 'package:beui/src/motion/_input_modality.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

/// Steps 16ms frames, as the rules ask: one long pump would skip the motion.
Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// The 50px keyboard focus ring drawn around a choice.
Finder _focusRing() => find.byWidgetPredicate(
  (w) => w is Container && w.constraints?.minWidth == 50,
);

Future<void> _pump(
  WidgetTester tester, {
  String? value,
  String? defaultValue,
  ValueChanged<String>? onChanged,
  bool disabled = false,
}) async {
  await tester.pumpWidget(
    beuiTestApp(
      BeuiColorSelector(
        value: value,
        defaultValue: defaultValue,
        onChanged: onChanged,
        disabled: disabled,
        name: 'accent',
        children: const [
          BeuiColorSelectorLabel(child: Text('Accent')),
          BeuiColorSelectorList(
            children: [
              BeuiColorSelectorItem(
                value: 'blue',
                color: Color(0xff3478f6),
                label: 'Blue',
              ),
              BeuiColorSelectorItem(
                value: 'cyan',
                color: Color(0xff3fb1d8),
                label: 'Cyan',
              ),
              BeuiColorSelectorItem(
                value: 'pink',
                color: Color(0xffe66aa4),
                label: 'Pink',
              ),
            ],
          ),
        ],
      ),
    ),
  );
  await tester.pump();
}

void main() {
  setUp(() {
    BeuiInputModality.keyboard.value = true;
  });

  testWidgets('a pointer tap picks the colour', (tester) async {
    final picked = <String>[];
    await _pump(tester, onChanged: picked.add);
    await tester.tap(find.byType(BeuiColorSelectorItem).at(1));
    await _run(tester, 300);
    expect(picked, ['cyan']);
  });

  testWidgets('keyboard only: arrow keys move the choice and focus with it', (
    tester,
  ) async {
    final picked = <String>[];
    await _pump(tester, value: 'blue', onChanged: picked.add);
    // Tab lands on the selected colour.
    for (var i = 0; i < 10; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      if (_focusRing().evaluate().isNotEmpty) break;
    }
    expect(_focusRing(), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await _run(tester, 100);
    expect(picked, ['cyan']);
    expect(_focusRing(), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _run(tester, 100);
    expect(picked.last, 'cyan');
  });

  testWidgets('the focus ring drops away after a pointer press', (
    tester,
  ) async {
    await _pump(tester, value: 'blue');
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(_focusRing(), findsOneWidget);

    await tester.tap(find.byType(BeuiColorSelectorItem).at(2));
    await tester.pump();
    expect(_focusRing(), findsNothing);
  });

  testWidgets('a disabled group ignores taps', (tester) async {
    final picked = <String>[];
    await _pump(tester, onChanged: picked.add, disabled: true);
    await tester.tap(find.byType(BeuiColorSelectorItem).at(0));
    await _run(tester, 300);
    expect(picked, isEmpty);
  });

  testWidgets('a controlled value going back to null starts from the default', (
    tester,
  ) async {
    await _pump(tester, value: 'pink', defaultValue: 'blue');
    await _run(tester, 400);
    expect(
      tester
          .getCenter(find.byKey(const ValueKey('beui_color_selector_ring')))
          .dy,
      closeTo(
        tester.getCenter(find.byType(BeuiColorSelectorItem).at(2)).dy,
        12,
      ),
    );

    await _pump(tester, defaultValue: 'blue');
    await _run(tester, 400);
    final ring = tester.getCenter(
      find.byKey(const ValueKey('beui_color_selector_ring')),
    );
    expect(
      ring.dy,
      closeTo(
        tester.getCenter(find.byType(BeuiColorSelectorItem).at(0)).dy,
        12,
      ),
    );
  });

  testWidgets('text scale 2 at 360px and RTL lay out without overflow', (
    tester,
  ) async {
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(360, 640),
          textScaler: TextScaler.linear(2),
        ),
        child: beuiTestApp(
          SizedBox(
            width: 360,
            child: BeuiColorSelector(
              value: 'blue',
              name: 'accent',
              children: const [
                BeuiColorSelectorList(
                  children: [
                    BeuiColorSelectorItem(
                      value: 'blue',
                      color: Color(0xff3478f6),
                      label: 'Blue',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      beuiTestApp(
        Directionality(
          textDirection: TextDirection.rtl,
          child: BeuiColorSelector(
            value: 'pink',
            name: 'accent',
            children: const [
              BeuiColorSelectorList(
                children: [
                  BeuiColorSelectorItem(
                    value: 'pink',
                    color: Color(0xffe66aa4),
                    label: 'Pink',
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    await _run(tester, 300);
    expect(tester.takeException(), isNull);
  });
}
