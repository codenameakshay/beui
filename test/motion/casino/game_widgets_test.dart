// The parts every casino card shares: the springs, the recent-rounds strip and
// the state label.
import 'package:beui/beui.dart';
import 'package:beui/src/motion/casino/_game_parts.dart';
import 'package:beui/src/motion/casino/_game_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'casino_test_support.dart';

Widget _strip(List<double> values, {bool jackpot = false}) => casinoTestHost(
  SizedBox(
    height: 32,
    child: Builder(
      builder: (context) => BeuiCasinoHistory(
        history: [
          for (final (i, v) in values.indexed)
            (id: values.length - i, value: v),
        ],
        reduce: MediaQuery.disableAnimationsOf(context),
        label: 'Recent rounds',
        emptyLabel: 'Nothing yet',
        colors: BeuiColors.resolve(context),
        brightness: Brightness.light,
        markJackpot: jackpot,
      ),
    ),
  ),
);

void main() {
  test("duration springs match motion's findSpring", () {
    // From motion-dom 12.43.0: { duration, bounce } → stiffness, damping.
    for (final (duration, bounce, stiffness, damping) in [
      (0.5, 0.22, 334.051, 28.512),
      (0.3, 0.0, 947.288, 61.556),
      (0.35, 0.3, 790.356, 39.359),
      (0.35, 0.2, 660.387, 41.117),
    ]) {
      final spring = beuiCasinoSpringFor(duration, bounce);
      expect(spring.stiffness, moreOrLessEquals(stiffness, epsilon: 0.01));
      expect(spring.damping, moreOrLessEquals(damping, epsilon: 0.01));
    }
  });

  testWidgets('a new round slides in and the older ones make room', (
    tester,
  ) async {
    await tester.pumpWidget(_strip([1.5]));
    await tester.pumpAndSettle();
    final rest = tester.getTopLeft(find.text('1.50×')).dx;

    await tester.pumpWidget(_strip([12, 1.5]));
    // The older pill starts from where it was, not from its new place.
    expect(
      tester.getTopLeft(find.text('1.50×')).dx,
      moreOrLessEquals(rest, epsilon: 1),
    );
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('12.00×')).dx,
      moreOrLessEquals(rest, epsilon: 0.1),
    );
    expect(tester.getTopLeft(find.text('1.50×')).dx, greaterThan(rest + 40));
  });

  testWidgets('the strip speaks its rounds and stops moving', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_strip([12, 1.5]));
    await tester.pumpAndSettle();
    final node = find.semantics.byLabel('Recent rounds').evaluate().single;
    expect(node.value, '12.00×, 1.50×');
    expect(tester.binding.hasScheduledFrame, isFalse);
    handle.dispose();
  });

  testWidgets('the state label is shown in capitals and spoken as written', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    Widget label(BeuiCasinoEyebrowState state) => casinoTestHost(
      Builder(
        builder: (context) => BeuiCasinoEyebrow(
          label: 'Won · beat 2×',
          state: state,
          reduce: false,
          colors: BeuiColors.resolve(context),
          brightness: Brightness.light,
        ),
      ),
    );
    await tester.pumpWidget(label(BeuiCasinoEyebrowState.live));
    await tester.pumpWidget(label(BeuiCasinoEyebrowState.won));
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();
    expect(find.text('WON · BEAT 2×'), findsOneWidget);
    expect(find.semantics.byLabel('Won · beat 2×'), findsOne);
    handle.dispose();
  });
}
