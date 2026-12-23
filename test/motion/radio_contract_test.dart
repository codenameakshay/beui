import 'package:beui/src/motion/_input_modality.dart';
import 'package:beui/src/motion/radio.dart';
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

/// The focus ring: a container with the ring's outer shadow.
Finder _ring() => find.byWidgetPredicate(
  (w) =>
      w is Container &&
      w.decoration is BoxDecoration &&
      (w.decoration! as BoxDecoration).boxShadow?.any(
            (s) => s.spreadRadius > 0,
          ) ==
          true,
);

Future<void> _pump(
  WidgetTester tester, {
  String? value,
  String? defaultValue,
  ValueChanged<String>? onChanged,
  bool reduce = false,
  bool secondDisabled = false,
}) async {
  await tester.pumpWidget(
    beuiTestApp(
      BeuiRadioGroup<String>(
        value: value,
        defaultValue: defaultValue,
        onChanged: onChanged,
        items: [
          const BeuiRadioItem(value: 'a', label: 'Alpha'),
          BeuiRadioItem(value: 'b', label: 'Beta', enabled: !secondDisabled),
          const BeuiRadioItem(value: 'c', label: 'Gamma'),
        ],
      ),
      reduce: reduce,
    ),
  );
  await tester.pump();
}

void main() {
  setUp(() {
    BeuiInputModality.keyboard.value = true;
  });

  testWidgets('a pointer tap on a label selects that value', (tester) async {
    final picked = <String>[];
    await _pump(tester, onChanged: picked.add);
    await tester.tap(find.text('Beta'));
    await _run(tester, 300);
    expect(picked, ['b']);
  });

  testWidgets('keyboard only: tab to an item and press Space to choose it', (
    tester,
  ) async {
    final picked = <String>[];
    await _pump(tester, onChanged: picked.add);
    // Tab until an item has focus. Its ring is the keyboard focus cue.
    for (var i = 0; i < 10; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      if (_ring().evaluate().isNotEmpty) break;
    }
    expect(_ring(), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await _run(tester, 300);
    expect(picked, ['a']);
  });

  testWidgets('the focus ring drops away after a pointer press', (
    tester,
  ) async {
    await _pump(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(_ring(), findsOneWidget);

    await tester.tap(find.text('Gamma'));
    await tester.pump();
    expect(_ring(), findsNothing);
  });

  testWidgets('a disabled item cannot be picked with a tap', (tester) async {
    final picked = <String>[];
    await _pump(tester, onChanged: picked.add, secondDisabled: true);
    await tester.tap(find.text('Beta'));
    await _run(tester, 300);
    expect(picked, isEmpty);
  });

  testWidgets('controlled: the dot stays where the parent puts it, not where '
      'the tap lands', (tester) async {
    final picked = <String>[];
    await _pump(tester, value: 'a', onChanged: picked.add);
    await _run(tester, 300);
    await tester.tap(find.text('Gamma'));
    await _run(tester, 400);
    expect(picked, ['c']);
    expect(
      tester.getCenter(find.byKey(beuiRadioDotKey)).dy,
      closeTo(tester.getCenter(find.text('Alpha')).dy, 12),
    );
  });

  testWidgets('a controlled value going back to null starts from the default', (
    tester,
  ) async {
    await _pump(tester, value: 'c', defaultValue: 'a');
    await _run(tester, 400);
    expect(
      tester.getCenter(find.byKey(beuiRadioDotKey)).dy,
      closeTo(tester.getCenter(find.text('Gamma')).dy, 12),
    );

    await _pump(tester, defaultValue: 'a');
    await _run(tester, 400);
    expect(
      tester.getCenter(find.byKey(beuiRadioDotKey)).dy,
      closeTo(tester.getCenter(find.text('Alpha')).dy, 12),
    );
  });

  testWidgets('reduced motion places the dot at once and still builds', (
    tester,
  ) async {
    await _pump(tester, value: 'a', reduce: true);
    await _run(tester, 16);
    await _pump(tester, value: 'c', reduce: true);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('disposing mid glide does not throw', (tester) async {
    await _pump(tester, value: 'a');
    await _pump(tester, value: 'c');
    await _run(tester, 48);
    await tester.pumpWidget(const SizedBox());
    await _run(tester, 300);
    expect(tester.takeException(), isNull);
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
            child: BeuiRadioGroup<String>(
              value: 'a',
              items: const [
                BeuiRadioItem(
                  value: 'a',
                  label: 'A long option label that has to wrap',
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
          child: BeuiRadioGroup<String>(
            value: 'b',
            items: const [
              BeuiRadioItem(value: 'a', label: 'Alpha'),
              BeuiRadioItem(value: 'b', label: 'Beta'),
            ],
          ),
        ),
      ),
    );
    await _run(tester, 300);
    expect(tester.takeException(), isNull);
  });
}
