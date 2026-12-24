// ignore_for_file: implementation_imports

import 'package:beui/src/motion/_engine.dart';
import 'package:beui/src/motion/feedback/_feedback_button.dart';
import 'package:beui/src/motion/feedback/mute_toggle.dart';
import 'package:beui/src/tokens/motion.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support.dart';

Finder _label(String text) =>
    find.bySemanticsLabel(RegExp('^${RegExp.escape(text)}\$'));

void main() {
  testWidgets('tap reports the new muted state', (tester) async {
    final changes = <bool>[];
    await tester.pumpWidget(
      beuiTestApp(BeuiMuteToggle(onMutedChange: changes.add)),
    );
    await tester.tap(find.byType(BeuiMuteToggle));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byType(BeuiMuteToggle));
    await tester.pump(const Duration(milliseconds: 500));
    expect(changes, [true, false]);
  });

  testWidgets('a controlled toggle follows its parent, not the tap', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(BeuiMuteToggle(muted: true, onMutedChange: (_) {})),
    );
    await tester.tap(find.byType(BeuiMuteToggle));
    await tester.pump(const Duration(milliseconds: 500));
    expect(_label('Mute'), findsOneWidget);
    expect(
      tester.getSemantics(_label('Mute')),
      isSemantics(hasToggledState: true, isToggled: true),
    );
    handle.dispose();
  });

  testWidgets('disabled ignores taps', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      beuiTestApp(
        BeuiMuteToggle(enabled: false, onMutedChange: (_) => calls++),
      ),
    );
    await tester.tap(find.byType(BeuiMuteToggle), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 500));
    expect(calls, 0);
  });

  testWidgets('Space toggles from the keyboard', (tester) async {
    final changes = <bool>[];
    await tester.pumpWidget(
      beuiTestApp(BeuiMuteToggle(onMutedChange: changes.add)),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump(const Duration(milliseconds: 500));
    expect(changes, [true]);
  });

  testWidgets('reduced motion moves nothing and ends at rest', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(BeuiMuteToggle(onMutedChange: (_) {}), reduce: true),
    );
    await tester.tap(find.byType(BeuiMuteToggle));
    // Step real frames so every finished tween has released its ticker.
    await pumpFrames(tester, 30);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('muting folds the waves on an ease-in tween', (tester) async {
    await tester.pumpWidget(beuiTestApp(BeuiMuteToggle(onMutedChange: (_) {})));
    await tester.tap(find.byType(BeuiMuteToggle));
    await tester.pump();
    // One fade per wave, both on the source's FOLD ease.
    expect(
      find.byWidgetPredicate(
        (w) => w is FeedbackAnimatedValue && w.curve == beuiEaseIn,
      ),
      findsNWidgets(2),
    );
  });

  testWidgets('unmuting springs the waves out', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(BeuiMuteToggle(defaultMuted: true, onMutedChange: (_) {})),
    );
    await tester.tap(find.byType(BeuiMuteToggle));
    await tester.pump();
    // The press squish is one spring; each wave is another.
    expect(
      find.byWidgetPredicate(
        (w) => w is SingleMotionBuilder && identical(w.motion, beuiSpringPress),
      ),
      findsNWidgets(3),
    );
  });

  testWidgets('disposing mid animation is safe', (tester) async {
    await tester.pumpWidget(beuiTestApp(const BeuiMuteToggle()));
    await tester.tap(find.byType(BeuiMuteToggle));
    await tester.pump(const Duration(milliseconds: 120));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  });
}
