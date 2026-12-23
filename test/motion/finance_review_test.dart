// Regressions found in the review of the swap, wallet and prediction widgets.
import 'package:beui/beui.dart';
import 'package:beui/src/motion/micro/_micro_button.dart';
import 'package:beui/src/motion/casino/slide_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  group('swap', () {
    Widget swap({required double usd, double balance = 1}) => beuiTestApp(
      SingleChildScrollView(
        child: BeuiMultiChainSwap(
          chains: const [BeuiChain(id: 'c', name: 'Chain', symbol: 'C')],
          tokens: [
            BeuiToken(
              id: 'eth-eth',
              symbol: 'ETH',
              name: 'Ether',
              chainId: 'c',
              balance: balance,
              usd: usd,
            ),
            const BeuiToken(
              id: 'sol-sol',
              symbol: 'USDC',
              name: 'Dollar',
              chainId: 'c',
              usd: 1,
            ),
          ],
        ),
      ),
      width: 420,
    );

    testWidgets('a received amount over a thousand keeps its dollar value', (
      tester,
    ) async {
      await tester.pumpWidget(swap(usd: 3120));
      expect(find.text('3,120'), findsOneWidget);
      // What you pay and what you get are worth the same.
      expect(find.text(r'≈ $3,120'), findsNWidgets(2));
    });

    testWidgets('Max fills in a tiny balance as it is', (tester) async {
      await tester.pumpWidget(swap(usd: 1, balance: 1e-7));
      await tester.tap(find.text('MAX'));
      await _run(tester, 600);
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        '0.0000001',
      );
    });
  });

  group('wallet card', () {
    Widget card(double balance, {double? change, bool unread = false}) =>
        beuiTestApp(
          BeuiWalletCard(
            accounts: const [
              BeuiWalletAccount(id: 'a', name: 'Main', address: '0x1'),
            ],
            balance: balance,
            defaultChange: change,
            hasNotifications: unread,
          ),
        );

    testWidgets('cents that round up carry into the dollars', (tester) async {
      await tester.pumpWidget(card(9.999, change: 1.996));
      expect(find.bySemanticsLabel(r'$10.00'), findsOneWidget);
      expect(find.text(r'+$2.00'), findsOneWidget);
    });

    testWidgets('a balance below zero says so', (tester) async {
      await tester.pumpWidget(card(-12.5));
      expect(find.bySemanticsLabel(r'$-12.50'), findsOneWidget);
    });

    testWidgets('the unread dot pulses from when it appears until it goes', (
      tester,
    ) async {
      await tester.pumpWidget(card(1));
      await _run(tester, 1200);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pumpWidget(card(1, unread: true));
      await _run(tester, 100);
      expect(tester.binding.hasScheduledFrame, isTrue);
      await tester.pumpWidget(card(1));
      await _run(tester, 100);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  });

  testWidgets('a trade reports the order its quote was made for', (
    tester,
  ) async {
    final trades = <(String, double)>[];
    Widget market(String amount) => beuiTestApp(
      SingleChildScrollView(
        child: BeuiPredictionMarket(
          value: BeuiPredictionMarketOrder(
            mode: BeuiPredictionMarketMode.buy,
            outcomeId: 'up',
            amount: amount,
          ),
          onTrade: (order, quote) => trades.add((order.amount, quote.amount)),
        ),
      ),
      width: 400,
    );
    await tester.pumpWidget(market('10'));
    await tester.tap(find.text('Trade'));
    await _run(tester, 100);
    // The owner moves on while the trade fills.
    await tester.pumpWidget(market('400'));
    await _run(tester, 900);
    expect(trades, [('10', 10.0)]);
  });

  testWidgets('a saved market shows a filled bookmark', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiPredictionMarketCard(
          title: 'Rain tomorrow?',
          volume: r'$2M',
          outcomes: [],
        ),
        width: 360,
      ),
    );
    MicroGlyph glyph() => tester.widget<MicroGlyph>(find.byType(MicroGlyph));
    expect(glyph().fillColor, isNull);
    await tester.tap(find.byType(MicroGlyph));
    await _run(tester, 400);
    expect(glyph().fillColor, isNotNull);
  });

  testWidgets('seat A is on the left in right-to-left too', (tester) async {
    tester.view.physicalSize = const Size(1000, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      beuiTestApp(
        const Directionality(
          textDirection: TextDirection.rtl,
          child: BeuiFlightSeatMap(
            layout: BeuiSeatMapLayout(
              columns: ['A', '', 'B', 'C'],
              sections: [BeuiSeatSection(from: 1, to: 3)],
            ),
            passengers: [BeuiSeatPassenger(id: 'p', name: 'Maya Chen')],
          ),
        ),
      ),
    );
    await _run(tester, 1500);
    expect(
      tester.getCenter(find.text('A').first).dx,
      lessThan(tester.getCenter(find.text('C').first).dx),
    );
  });

  test('a bet is read the way parseFloat reads it', () {
    expect(beuiSlideParseBet('1e3'), 1000);
    expect(beuiSlideParseBet('1.e3'), 1000);
    expect(beuiSlideParseBet('2.'), 2);
    expect(beuiSlideParseBet('1.5x'), 1.5);
    expect(beuiSlideParseBet('-4'), 0);
  });
}
