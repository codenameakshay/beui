// ignore_for_file: implementation_imports

import 'package:beui/src/motion/feedback/lock_toggle.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support.dart';

Finder _label(String text) =>
    find.bySemanticsLabel(RegExp('^${RegExp.escape(text)}\$'));

void main() {
  testWidgets('tap reports the next locked state, kept on the Lock name', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final changes = <bool>[];
    await tester.pumpWidget(
      beuiTestApp(BeuiLockToggle(onLockedChange: changes.add)),
    );
    expect(
      tester.getSemantics(_label('Lock')),
      isSemantics(hasToggledState: true, isToggled: true),
    );
    await tester.tap(find.byType(BeuiLockToggle));
    await tester.pump(const Duration(seconds: 1));
    expect(changes, [false]);
    // The word beside the padlock is visual only; the state is aria-pressed.
    expect(
      tester.getSemantics(_label('Lock')),
      isSemantics(hasToggledState: true, isToggled: false),
    );
    handle.dispose();
  });

  testWidgets('without a label it still reports its state', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(
        BeuiLockToggle(
          defaultLocked: false,
          showLabel: false,
          onLockedChange: (_) {},
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(
      tester.getSemantics(_label('Lock')),
      isSemantics(hasToggledState: true, isToggled: false),
    );
    handle.dispose();
  });

  testWidgets('disabled ignores taps', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      beuiTestApp(
        BeuiLockToggle(enabled: false, onLockedChange: (_) => calls++),
      ),
    );
    await tester.tap(find.byType(BeuiLockToggle), warnIfMissed: false);
    await tester.pump(const Duration(seconds: 1));
    expect(calls, 0);
  });

  testWidgets('Enter toggles from the keyboard', (tester) async {
    final changes = <bool>[];
    await tester.pumpWidget(
      beuiTestApp(BeuiLockToggle(onLockedChange: changes.add)),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(const Duration(seconds: 1));
    expect(changes, [false]);
  });

  testWidgets('reduced motion moves nothing and ends at rest', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(BeuiLockToggle(onLockedChange: (_) {}), reduce: true),
    );
    await tester.tap(find.byType(BeuiLockToggle));
    // Step through real frames so every finished animation has released its
    // ticker; a single long pump would leave its last callback queued.
    await pumpFrames(tester, 60);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('sizes to its label inside a loose parent, not the full width', (
    tester,
  ) async {
    await tester.pumpWidget(beuiTestApp(const BeuiLockToggle()));
    expect(tester.getSize(find.byType(BeuiLockToggle)).width, lessThan(200));
  });

  testWidgets('disposing mid animation is safe', (tester) async {
    await tester.pumpWidget(beuiTestApp(const BeuiLockToggle()));
    await tester.tap(find.byType(BeuiLockToggle));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  });
}
