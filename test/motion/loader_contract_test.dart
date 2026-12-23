import 'package:beui/beui.dart';
import 'package:beui/src/motion/loader.dart' show beuiLoaderMessages;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

void main() {
  test('messages map carries every source key in English', () {
    expect(beuiLoaderMessages, {'label': 'Loading', 'scramble': 'LOADING'});
  });

  testWidgets('labels map names the loader for screen readers', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(const BeuiLoader(labels: {'label': 'Laden'})),
    );
    await tester.pump();

    expect(find.bySemanticsLabel('Laden'), findsOneWidget);
    expect(find.bySemanticsLabel('Loading'), findsNothing);
    handle.dispose();
  });

  testWidgets('a direct label wins over the labels map', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiLoader(label: 'Direkt', labels: {'label': 'Laden'}),
      ),
    );
    await tester.pump();

    expect(find.bySemanticsLabel('Direkt'), findsOneWidget);
    expect(find.bySemanticsLabel('Laden'), findsNothing);
    handle.dispose();
  });

  testWidgets('the locale provider translates the loader name', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiLocaleProvider(
          messages: {
            'loader': {'label': 'Chargement'},
          },
          child: BeuiLoader(),
        ),
      ),
    );
    await tester.pump();

    expect(find.bySemanticsLabel('Chargement'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('scramble settles on the translated word, reduced motion', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiLoader(
          variant: BeuiLoaderVariant.scramble,
          labels: {'scramble': 'LADEN'},
        ),
        reduce: true,
      ),
    );
    await tester.pump();

    expect(find.text('LADEN'), findsOneWidget);
    expect(find.text('LOADING'), findsNothing);
  });

  testWidgets('scramble cycles through the translated word while moving', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiLoader(
          variant: BeuiLoaderVariant.scramble,
          labels: {'scramble': 'LADEN'},
        ),
      ),
    );
    // Step frames, as the rules ask, across one full cycle. Each frame shows
    // scrambled glyphs until the reveal completes, so the translated word
    // appears at some point, and the frames are not all the same word.
    final frames = <String>{};
    for (var t = 0; t < 1600; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
      frames.addAll(
        tester
            .widgetList<Text>(find.byType(Text))
            .map((text) => text.data ?? '')
            .where((text) => text.length == 5),
      );
    }
    expect(frames, contains('LADEN'));
    expect(frames.length, greaterThan(1));
  });
}
