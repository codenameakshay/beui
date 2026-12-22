import 'dart:async';
import 'package:beui/src/motion/micro/confetti.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support.dart';

void main() {
  testWidgets('a burst completes once the last piece has fallen', (
    tester,
  ) async {
    late BuildContext inside;
    await tester.pumpWidget(
      beuiTestApp(
        BeuiConfetti(
          seed: 7,
          child: Builder(
            builder: (context) {
              inside = context;
              return const Text('page');
            },
          ),
        ),
      ),
    );
    var done = false;
    BeuiConfetti.burst(inside).then((_) => done = true);
    await tester.pump(const Duration(milliseconds: 100));
    expect(done, isFalse);
    // The ticker stops once nothing is in the air, so the tree settles.
    await tester.pumpAndSettle();
    expect(done, isTrue);
  });

  testWidgets('reduced motion draws nothing and completes at once', (
    tester,
  ) async {
    late BuildContext inside;
    await tester.pumpWidget(
      beuiTestApp(
        reduce: true,
        BeuiConfetti(
          seed: 7,
          child: Builder(
            builder: (context) {
              inside = context;
              return const Text('page');
            },
          ),
        ),
      ),
    );
    var done = false;
    BeuiConfetti.burst(inside).then((_) => done = true);
    await tester.pump();
    expect(done, isTrue);
    // No piece is ever drawn: the confetti painter never reaches the tree.
    expect(
      find.byWidgetPredicate(
        (w) => w is CustomPaint && '${w.painter}'.contains('_ConfettiPainter'),
      ),
      findsNothing,
    );
  });

  testWidgets('taps reach the content under a burst', (tester) async {
    var taps = 0;
    late BuildContext inside;
    await tester.pumpWidget(
      beuiTestApp(
        BeuiConfetti(
          seed: 7,
          child: Builder(
            builder: (context) {
              inside = context;
              // Opaque, so the leaf box itself takes the tap.
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => taps++,
                child: const SizedBox(width: 120, height: 60),
              );
            },
          ),
        ),
      ),
    );
    unawaited(BeuiConfetti.burst(inside));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byType(GestureDetector));
    expect(taps, 1);
    await tester.pumpAndSettle();
  });

  testWidgets('disposing mid burst does not throw', (tester) async {
    late BuildContext inside;
    await tester.pumpWidget(
      beuiTestApp(
        BeuiConfetti(
          seed: 7,
          child: Builder(
            builder: (context) {
              inside = context;
              return const Text('page');
            },
          ),
        ),
      ),
    );
    unawaited(BeuiConfetti.burst(inside));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });
}
