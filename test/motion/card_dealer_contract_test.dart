// Contract for the source's card-dealer changes: translated table label with
// per-instance and app-wide overrides, and a focus ring shown only after
// keyboard input.
import 'package:beui/beui.dart';
import 'package:beui/src/motion/_focus_ring.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

class _Card implements BeuiCardDealerCard {
  const _Card(this.id, this.zone, this.label);

  @override
  final String id;
  @override
  final BeuiCardDealerZone zone;
  @override
  final String label;
}

const _hand = [
  _Card('ace', BeuiCardDealerZone.hand, 'Ace of spades'),
  _Card('two', BeuiCardDealerZone.hand, 'Two of hearts'),
];

Widget _table({
  String? semanticLabel,
  BeuiMessages? labels,
  ValueChanged<String>? onCardSelect,
}) => beuiTestApp(
  width: 600,
  BeuiCardDealer<_Card>(
    cards: _hand,
    renderFace: (card) => Text(card.id),
    onCardSelect: onCardSelect,
    semanticLabel: semanticLabel,
    labels: labels,
  ),
);

int _focusedRings(WidgetTester tester) => tester
    .widgetList<BeuiFocusRing>(find.byType(BeuiFocusRing))
    .where((ring) => ring.focused)
    .length;

void main() {
  test('English messages are the source strings', () {
    expect(beuiCardDealerMessages, {'label': 'Card table'});
  });

  testWidgets('the table is named by the translated label by default', (
    tester,
  ) async {
    await tester.pumpWidget(
      BeuiLocaleProvider(
        messages: const {
          'cardDealer': {'label': 'Mesa de cartas'},
        },
        child: _table(),
      ),
    );
    expect(find.bySemanticsLabel('Mesa de cartas'), findsOneWidget);
  });

  testWidgets('labels translate, and semanticLabel still wins', (tester) async {
    await tester.pumpWidget(_table(labels: const {'label': 'Mesa'}));
    expect(find.bySemanticsLabel('Mesa'), findsOneWidget);

    await tester.pumpWidget(
      _table(semanticLabel: 'Tabla', labels: const {'label': 'Mesa'}),
    );
    expect(find.bySemanticsLabel('Tabla'), findsOneWidget);
    expect(find.bySemanticsLabel('Mesa'), findsNothing);
  });

  testWidgets('a pointer press selects a card and shows no focus ring', (
    tester,
  ) async {
    String? chosen;
    await tester.pumpWidget(_table(onCardSelect: (id) => chosen = id));
    await tester.tap(find.bySemanticsLabel('Two of hearts'));
    await tester.pump();
    expect(chosen, 'two');
    expect(_focusedRings(tester), 0);
  });

  testWidgets('keyboard focus shows the ring and Enter chooses the card', (
    tester,
  ) async {
    String? chosen;
    await tester.pumpWidget(_table(onCardSelect: (id) => chosen = id));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(_focusedRings(tester), 1);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(chosen, 'ace');
  });

  testWidgets('a card played under the pointer is not lifted when redealt', (
    tester,
  ) async {
    Widget table(BeuiCardDealerZone zone) => beuiTestApp(
      width: 600,
      BeuiCardDealer<_Card>(
        cards: [
          // Alone in the hand, so no neighbour takes the hover over.
          const _Card('ace', BeuiCardDealerZone.deck, 'Ace of spades'),
          _Card('two', zone, 'Two of hearts'),
        ],
        renderFace: (card) => Text(card.id),
        onCardSelect: (_) {},
      ),
    );
    double top() =>
        tester.getTopLeft(find.byKey(const ValueKey('card-frame-two'))).dy;

    await tester.pumpWidget(table(BeuiCardDealerZone.hand));
    final resting = top();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(
      tester.getCenter(find.bySemanticsLabel('Two of hearts')),
    );
    await tester.pumpAndSettle();
    expect(top(), lessThan(resting - 10));

    await tester.pumpWidget(table(BeuiCardDealerZone.pile));
    await tester.pumpAndSettle();
    await mouse.moveTo(Offset.zero);
    await tester.pumpWidget(table(BeuiCardDealerZone.hand));
    await tester.pumpAndSettle();
    expect(top(), closeTo(resting, 0.5));
  });
}
