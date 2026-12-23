import 'package:beui/beui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

const _four = [
  BeuiPredictionMarketCardOutcome(id: 'a', label: 'A', probability: .5),
  BeuiPredictionMarketCardOutcome(id: 'b', label: 'B', probability: .5),
  BeuiPredictionMarketCardOutcome(id: 'c', label: 'C', probability: .5),
  BeuiPredictionMarketCardOutcome(id: 'd', label: 'D', probability: .5),
];

Widget _card({
  List<BeuiPredictionMarketCardOutcome> outcomes = _four,
  Map<String, String>? labels,
  ValueChanged<BeuiPredictionMarketCardSelection>? onOutcomeClick,
  ValueChanged<bool>? onBookmarkChange,
  double width = 420,
}) => beuiTestApp(
  BeuiPredictionMarketCard(
    title: 'Market',
    volume: r'$1M',
    outcomes: outcomes,
    labels: labels,
    onOutcomeClick: onOutcomeClick,
    onBookmarkChange: onBookmarkChange,
  ),
  width: width,
);

Future<void> _tabs(WidgetTester tester, int count) async {
  for (var i = 0; i < count; i++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
  }
}

void main() {
  testWidgets('the side alternates yes, no, yes, no across the first four', (
    tester,
  ) async {
    final selections = <BeuiPredictionMarketCardSelection>[];
    await tester.pumpWidget(_card(onOutcomeClick: selections.add));
    await tester.pump();
    for (final label in ['A', 'B', 'C', 'D']) {
      await tester.tap(find.bySemanticsLabel('Trade $label at 50%'));
    }
    expect(selections.map((s) => s.side), [
      BeuiPredictionMarketCardSide.yes,
      BeuiPredictionMarketCardSide.no,
      BeuiPredictionMarketCardSide.yes,
      BeuiPredictionMarketCardSide.no,
    ]);
  });

  testWidgets(
    'keyboard only: Tab to the second outcome and press Enter for No',
    (tester) async {
      final selections = <BeuiPredictionMarketCardSelection>[];
      await tester.pumpWidget(_card(onOutcomeClick: selections.add));
      await tester.pump();
      // payout A, Trade A, payout B, Trade B
      await _tabs(tester, 4);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(selections.map((s) => (s.outcomeId, s.side)), [
        ('b', BeuiPredictionMarketCardSide.no),
      ]);
    },
  );

  testWidgets('keyboard only: Tab to the bookmark and press Enter to save', (
    tester,
  ) async {
    final changes = <bool>[];
    await tester.pumpWidget(_card(onBookmarkChange: changes.add));
    await tester.pump();
    // four payouts and CTAs, then the bookmark
    await _tabs(tester, 9);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(changes, [true]);
  });

  testWidgets('a payout with no probability shows an en dash', (tester) async {
    await tester.pumpWidget(
      _card(
        outcomes: const [
          BeuiPredictionMarketCardOutcome(id: 'x', label: 'X', probability: 0),
        ],
      ),
    );
    await tester.pump();
    expect(find.text('\u2013'), findsOneWidget);
    expect(find.bySemanticsLabel('Potential payout for X'), findsOneWidget);
  });

  testWidgets('labels take the built-in strings for the names and hover text', (
    tester,
  ) async {
    await tester.pumpWidget(
      _card(
        labels: const {
          'bookmark': 'Merken {title}',
          'trade': 'Kaufen {outcome} bei {percent}%',
          'yes': 'Ja',
          'volume': '{volume} Umsatz',
        },
      ),
    );
    await tester.pump();
    expect(find.bySemanticsLabel('Merken Market'), findsOneWidget);
    expect(find.bySemanticsLabel('Kaufen A bei 50%'), findsOneWidget);
    expect(find.text(r'$1M Umsatz'), findsOneWidget);

    final yes = find.bySemanticsLabel('Kaufen A bei 50%');
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(yes));
    await mouse.moveTo(tester.getCenter(yes));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Ja'), findsOneWidget);
    await mouse.removePointer();
  });

  testWidgets('disposing during a press does not throw', (tester) async {
    await tester.pumpWidget(_card());
    await tester.pump();
    final gesture = await tester.startGesture(
      tester.getCenter(find.bySemanticsLabel('Trade A at 50%')),
    );
    await tester.pump(const Duration(milliseconds: 40));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 400));
    await gesture.up();
    expect(tester.takeException(), isNull);
  });

  testWidgets('text scale 2 at 360px and RTL lay out without error', (
    tester,
  ) async {
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(360, 640),
          textScaler: TextScaler.linear(2),
        ),
        child: _card(width: 360),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(
      beuiTestApp(
        Directionality(
          textDirection: TextDirection.rtl,
          child: const BeuiPredictionMarketCard(
            title: 'Market',
            volume: r'$1M',
            outcomes: _four,
          ),
        ),
        width: 360,
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
