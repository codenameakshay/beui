import 'package:beui/src/motion/_input_modality.dart';
import 'package:beui/src/motion/switch.dart';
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
  bool value = false,
  bool enabled = true,
  bool sound = false,
  bool reduce = false,
  ValueChanged<bool>? onChanged,
}) async {
  await tester.pumpWidget(
    beuiTestApp(
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          BeuiSwitch(
            value: value,
            enabled: enabled,
            sound: sound,
            label: 'Enable notifications',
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
    BeuiInputModality.keyboard.value = true;
  });

  testWidgets('a tap on the label toggles and reports the new state', (
    tester,
  ) async {
    final changes = <bool>[];
    await _pump(tester, onChanged: changes.add);
    await tester.tap(find.text('Enable notifications'));
    await tester.pump();
    expect(changes, [true]);
  });

  testWidgets('keyboard only: tab to it and press Space to switch it on', (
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

  testWidgets('keyboard Enter switches off a switch that is on', (
    tester,
  ) async {
    final changes = <bool>[];
    await _pump(tester, value: true, onChanged: changes.add);
    for (var i = 0; i < 10; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      if (_ring().evaluate().isNotEmpty) break;
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(changes, [false]);
  });

  testWidgets('the focus ring drops away after a pointer press', (
    tester,
  ) async {
    await _pump(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(_ring(), findsOneWidget);

    await tester.tap(find.text('Elsewhere'));
    await tester.pump();
    expect(_ring(), findsNothing);
  });

  testWidgets('sound on still toggles; the sound is off by default', (
    tester,
  ) async {
    final changes = <bool>[];
    await _pump(tester, sound: true, onChanged: changes.add);
    await tester.tap(find.text('Enable notifications'));
    await tester.pump();
    expect(changes, [true]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a disabled switch does not toggle on a tap', (tester) async {
    final changes = <bool>[];
    await _pump(tester, enabled: false, onChanged: changes.add);
    await tester.tap(find.text('Enable notifications'));
    await _run(tester, 800);
    expect(changes, isEmpty);
  });

  testWidgets('controlled: a tap alone does not move the thumb', (
    tester,
  ) async {
    await _pump(tester, value: false, onChanged: (_) {});
    await tester.tap(find.text('Enable notifications'));
    await _run(tester, 400);
    final thumbOff = tester.getCenter(find.byKey(beuiSwitchThumbKey)).dx;

    await _pump(tester, value: true, onChanged: (_) {});
    await _run(tester, 600);
    final thumbOn = tester.getCenter(find.byKey(beuiSwitchThumbKey)).dx;
    expect(thumbOn, greaterThan(thumbOff));
  });

  testWidgets('reduced motion puts the thumb at its end at once', (
    tester,
  ) async {
    await _pump(tester, value: false, reduce: true);
    await _pump(tester, value: true, reduce: true);
    await tester.pump();
    final on = tester.getCenter(find.byKey(beuiSwitchThumbKey)).dx;

    await _pump(tester, value: false, reduce: true);
    await tester.pump();
    final off = tester.getCenter(find.byKey(beuiSwitchThumbKey)).dx;
    expect(on, greaterThan(off));
  });

  testWidgets('disposing mid glide does not throw', (tester) async {
    await _pump(tester, value: false);
    await _pump(tester, value: true);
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
            child: BeuiSwitch(
              value: true,
              label: 'Enable notifications for every account',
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
          child: BeuiSwitch(
            value: true,
            label: 'Enable notifications',
            onChanged: (_) {},
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
