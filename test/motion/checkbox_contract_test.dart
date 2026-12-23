import 'package:beui/beui.dart';
import 'package:beui/src/motion/_input_modality.dart';
import 'package:flutter/gestures.dart';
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

/// The box's border colour, read from its animated container.
Color _borderColor(WidgetTester tester) {
  final box = tester.widget<AnimatedContainer>(
    find.byType(AnimatedContainer).first,
  );
  final decoration = box.decoration! as BoxDecoration;
  return (decoration.border! as Border).top.color;
}

Future<void> _pump(
  WidgetTester tester, {
  bool value = false,
  bool indeterminate = false,
  bool enabled = true,
  bool reduce = false,
  Map<String, String>? labels,
  ValueChanged<bool>? onChanged,
  String label = 'Accept terms',
}) async {
  await tester.pumpWidget(
    beuiTestApp(
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          BeuiCheckbox(
            value: value,
            indeterminate: indeterminate,
            enabled: enabled,
            label: label,
            labels: labels,
            onChanged: onChanged ?? (_) {},
          ),
          const SizedBox(height: 40),
          const Text('Elsewhere'),
        ],
      ),
      reduce: reduce,
    ),
  );
  await tester.pump();
}

void main() {
  setUp(() {
    // Start every test from a known input mode.
    BeuiInputModality.keyboard.value = true;
  });

  testWidgets('the mark names its state from the messages, and labels win', (
    tester,
  ) async {
    await _pump(tester, value: true);
    expect(find.byTooltip('Selected'), findsOneWidget);

    await _pump(tester, indeterminate: true);
    await _run(tester, 400);
    expect(find.byTooltip('Partially selected'), findsOneWidget);

    await _pump(
      tester,
      value: true,
      labels: {'checked': 'Chosen', 'indeterminate': 'Some'},
    );
    await _run(tester, 400);
    expect(find.byTooltip('Chosen'), findsOneWidget);
    expect(find.byTooltip('Selected'), findsNothing);
  });

  testWidgets('a pointer tap toggles and reports the new state', (
    tester,
  ) async {
    final changes = <bool>[];
    await _pump(tester, onChanged: changes.add);
    await tester.tap(find.text('Accept terms'));
    await tester.pump();
    expect(changes, [true]);
  });

  testWidgets('keyboard only: tab to it and press Space to choose it', (
    tester,
  ) async {
    final changes = <bool>[];
    await _pump(tester, onChanged: changes.add);
    for (var i = 0; i < 10; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      if (_ring().evaluate().isNotEmpty) break;
    }
    expect(_ring(), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(changes, [true]);
  });

  testWidgets('the focus ring drops away after a pointer press', (
    tester,
  ) async {
    await _pump(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(_ring(), findsOneWidget);

    // Touching elsewhere is a pointer press, so keyboard focus is no longer
    // the input in use.
    await tester.tap(find.text('Elsewhere'));
    await tester.pump();
    expect(_ring(), findsNothing);
  });

  testWidgets('hovering the box marks its border as hovered', (tester) async {
    await _pump(tester);
    final resting = _borderColor(tester);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.byType(AnimatedContainer).first));
    await _run(tester, 300);
    final hovered = _borderColor(tester);
    expect(hovered, isNot(resting));

    await mouse.moveTo(Offset.zero);
    await _run(tester, 300);
    expect(_borderColor(tester), resting);
  });

  testWidgets('a disabled checkbox ignores taps', (tester) async {
    final changes = <bool>[];
    await _pump(tester, enabled: false, onChanged: changes.add);
    await tester.tap(find.text('Accept terms'));
    await tester.pump();
    expect(changes, isEmpty);
  });

  testWidgets('controlled: the box follows the value the parent sends', (
    tester,
  ) async {
    await _pump(tester, value: false, onChanged: (_) {});
    expect(find.byTooltip('Selected'), findsNothing);
    await _pump(tester, value: true, onChanged: (_) {});
    await tester.pump();
    expect(find.byTooltip('Selected'), findsOneWidget);
  });

  testWidgets('reduced motion draws the mark whole and still builds', (
    tester,
  ) async {
    await _pump(tester, value: true, reduce: true);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('disposing right after a tap does not throw', (tester) async {
    await _pump(tester, onChanged: (_) {});
    await tester.tap(find.text('Accept terms'));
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
            child: BeuiCheckbox(
              value: true,
              label: 'I agree to the Terms and Privacy Policy',
              onChanged: (_) {},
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
          child: BeuiCheckbox(
            value: false,
            label: 'Accept terms',
            onChanged: (_) {},
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('the state hint waits for a resting pointer, never a touch', (
    tester,
  ) async {
    var value = true;
    await tester.pumpWidget(
      beuiTestApp(BeuiCheckbox(value: value, onChanged: (v) => value = v)),
    );
    await tester.pumpAndSettle();
    final box = tester.getCenter(find.byType(BeuiCheckbox));
    final finger = await tester.startGesture(box);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Selected'), findsNothing);
    await finger.up();
    await tester.pumpAndSettle();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(box);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Selected'), findsNothing);
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Selected'), findsOneWidget);
  });
}
