import 'package:beui/beui.dart';
import 'package:beui/src/motion/cylinder_carousel.dart'
    show beuiCylinderCarouselMessages;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

Widget _carousel({BeuiMessages? labels}) {
  return beuiTestApp(
    SizedBox(
      width: 480,
      child: BeuiCylinderCarousel(
        labels: labels,
        children: [
          for (var i = 0; i < 5; i++)
            ColoredBox(color: Colors.indigo, child: Text('ball $i')),
        ],
      ),
    ),
  );
}

void main() {
  test('messages map carries the source key in English', () {
    expect(beuiCylinderCarouselMessages, {'roleDescription': 'carousel'});
  });

  testWidgets('the carousel is announced with its role word', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_carousel());
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('carousel'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('labels map translates the role word', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _carousel(labels: {'roleDescription': 'Karussell'}),
    );
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Karussell'), findsOneWidget);
    expect(find.bySemanticsLabel('carousel'), findsNothing);
    handle.dispose();
  });

  testWidgets('disposing while a roll is gliding leaves no pending work', (
    tester,
  ) async {
    await tester.pumpWidget(_carousel());
    await tester.pumpAndSettle();

    // Arrow keys roll the wall; start a glide, then remove the carousel
    // mid-motion.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    for (var t = 0; t < 120; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pumpWidget(beuiTestApp(const SizedBox()));
    await tester.pump(const Duration(seconds: 1));

    expect(tester.takeException(), isNull);
  });

  testWidgets('slides keep their own names inside the region', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_carousel());
    await tester.pumpAndSettle();
    expect(find.semantics.byLabel('carousel'), findsOne);
    expect(find.semantics.byLabel('ball 0'), findsOne);
    handle.dispose();
  });
}
