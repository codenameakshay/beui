import 'package:beui/src/motion/wave_reveal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

/// Whether a screen reader can reach [text]: a hidden screen is left out.
bool _spoken(WidgetTester tester, String text) =>
    find.semantics.byLabel(text).evaluate().isNotEmpty;

/// Pumps in 16ms steps, the way a real frame clock does.
Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Widget _wave({
  required bool revealed,
  BeuiWaveRevealType type = BeuiWaveRevealType.vertical,
  bool reduce = false,
  List<bool>? done,
  Duration duration = const Duration(milliseconds: 1600),
}) => beuiTestApp(
  reduce: reduce,
  width: 300,
  BeuiWaveReveal(
    type: type,
    revealed: revealed,
    duration: duration,
    onRevealComplete: done?.add,
    revealedContent: const Text('Second screen'),
    child: const Text('First screen'),
  ),
);

void main() {
  testWidgets('a wave carries the second screen in and reports it once', (
    tester,
  ) async {
    final done = <bool>[];
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_wave(revealed: false, done: done));
    await tester.pumpWidget(_wave(revealed: true, done: done));
    await _run(tester, 800);
    expect(done, isEmpty, reason: 'still travelling');
    await _run(tester, 2400);
    expect(done, [true]);
    expect(_spoken(tester, 'First screen'), isFalse);
    expect(_spoken(tester, 'Second screen'), isTrue);
    handle.dispose();
  });

  testWidgets('flipping back plays the wave toward the first screen', (
    tester,
  ) async {
    final done = <bool>[];
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_wave(revealed: false, done: done));
    await tester.pumpWidget(_wave(revealed: true, done: done));
    await _run(tester, 3000);
    await tester.pumpWidget(_wave(revealed: false, done: done));
    await _run(tester, 3000);
    expect(done, [true, false]);
    expect(_spoken(tester, 'First screen'), isTrue);
    expect(_spoken(tester, 'Second screen'), isFalse);
    handle.dispose();
  });

  for (final type in BeuiWaveRevealType.values) {
    testWidgets('every type settles: ${type.name}', (tester) async {
      final done = <bool>[];
      await tester.pumpWidget(_wave(revealed: false, type: type, done: done));
      await tester.pumpWidget(_wave(revealed: true, type: type, done: done));
      await _run(tester, 3000);
      expect(done, [true]);
    });
  }

  testWidgets('reduced motion crossfades in about 200ms', (tester) async {
    final done = <bool>[];
    await tester.pumpWidget(_wave(revealed: false, reduce: true, done: done));
    await tester.pumpWidget(_wave(revealed: true, reduce: true, done: done));
    await _run(tester, 100);
    expect(done, isEmpty);
    await _run(tester, 200);
    expect(done, [true]);
  });

  testWidgets('the first screen is out of the semantics while the wave runs', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_wave(revealed: false));
    await tester.pumpWidget(_wave(revealed: true));
    await _run(tester, 300);
    expect(find.semantics.byLabel('First screen'), findsNothing);
    handle.dispose();
  });

  testWidgets('disposing mid wave is clean', (tester) async {
    await tester.pumpWidget(_wave(revealed: false));
    await tester.pumpWidget(_wave(revealed: true));
    await _run(tester, 500);
    await tester.pumpWidget(const SizedBox());
    await _run(tester, 400);
    expect(tester.takeException(), isNull);
  });

  testWidgets('changing every prop mid wave is safe', (tester) async {
    await tester.pumpWidget(_wave(revealed: false));
    await tester.pumpWidget(_wave(revealed: true));
    await _run(tester, 400);
    await tester.pumpWidget(
      _wave(
        revealed: false,
        type: BeuiWaveRevealType.horizontal,
        duration: const Duration(milliseconds: 900),
      ),
    );
    await _run(tester, 400);
    await tester.pumpWidget(_wave(revealed: true, reduce: true));
    await _run(tester, 600);
    expect(tester.takeException(), isNull);
  });

  testWidgets('both screens fill the card, during the wave and after it', (
    tester,
  ) async {
    Widget card(bool revealed) => beuiTestApp(
      SizedBox(
        width: 300,
        child: BeuiWaveReveal(
          revealed: revealed,
          revealedContent: const SizedBox(key: ValueKey('b'), height: 40),
          child: const SizedBox(key: ValueKey('a'), height: 80),
        ),
      ),
    );
    await tester.pumpWidget(card(false));
    final rest = tester.getSize(find.byType(BeuiWaveReveal));
    expect(rest, const Size(300, 80));
    await tester.pumpWidget(card(true));
    for (final ms in [300, 900, 2600]) {
      await _run(tester, ms);
      expect(tester.getSize(find.byKey(const ValueKey('b'))).width, 300);
      expect(tester.getSize(find.byType(BeuiWaveReveal)), rest);
    }
  });

  testWidgets('focus goes along, and Tab never lands on the hidden screen', (
    tester,
  ) async {
    final first = FocusNode();
    final second = FocusNode();
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    Widget card(bool revealed) => beuiTestApp(
      BeuiWaveReveal(
        revealed: revealed,
        revealedContent: TextButton(
          focusNode: second,
          onPressed: () {},
          child: const Text('Done'),
        ),
        child: TextButton(
          focusNode: first,
          onPressed: () {},
          child: const Text('Send'),
        ),
      ),
    );
    await tester.pumpWidget(card(false));
    first.requestFocus();
    await tester.pump();
    await tester.pumpWidget(card(true));
    await tester.pump();
    await tester.pump();
    expect(second.hasFocus, isTrue);
    await _run(tester, 3200);
    for (var i = 0; i < 3; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(first.hasFocus, isFalse);
    }
  });

  testWidgets('the wave stops its ticker, with the shaders loaded', (
    tester,
  ) async {
    await tester.pumpWidget(_wave(revealed: false));
    // Loading an asset needs real time.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );
    await tester.pumpWidget(_wave(revealed: true));
    await _run(tester, 3600);
    expect(tester.takeException(), isNull);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
