import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

Widget _ticket({
  Map<String, String>? labels,
  BeuiPredictionMarketOrder? value,
  bool authenticated = true,
  String? orderTypeLabel,
  bool reduce = false,
}) => beuiTestApp(
  BeuiPredictionMarket(
    labels: labels,
    value: value,
    authenticated: authenticated,
    orderTypeLabel: orderTypeLabel,
    onValueChange: (_) {},
  ),
  reduce: reduce,
  width: 400,
);

/// A decorated box with exactly this corner radius.
Finder _radius(double radius) => find.byWidgetPredicate(
  (w) =>
      w is Container &&
      w.decoration is BoxDecoration &&
      (w.decoration! as BoxDecoration).borderRadius ==
          BorderRadius.circular(radius),
);

void main() {
  testWidgets(
    'each string takes labels first, then the provider, then English',
    (tester) async {
      await tester.pumpWidget(
        BeuiLocaleProvider(
          messages: const {
            'predictionMarket': {'connect': 'Verbinden', 'max': 'Maximal'},
          },
          child: _ticket(
            labels: const {'max': 'Alles', 'sell': 'Verkaufen'},
            authenticated: false,
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Verbinden'), findsOneWidget); // provider
      expect(find.text('Alles'), findsOneWidget); // labels beat the provider
      expect(find.text('Verkaufen'), findsOneWidget);
      expect(find.text('Buy'), findsOneWidget); // English fallback
      expect(find.text('Market'), findsOneWidget);
    },
  );

  testWidgets('the order-type label defaults to Market and can be overridden', (
    tester,
  ) async {
    await tester.pumpWidget(_ticket(orderTypeLabel: 'Limit'));
    await tester.pump();
    expect(find.text('Limit'), findsOneWidget);
    expect(find.text('Market'), findsNothing);
  });

  testWidgets('the amount card is 16px and the chips are full pills', (
    tester,
  ) async {
    await tester.pumpWidget(_ticket());
    await tester.pump();
    expect(
      find.ancestor(of: find.text('Max'), matching: _radius(16)),
      findsOneWidget,
    );
    expect(
      find.ancestor(of: find.text('Max'), matching: _radius(999)),
      findsOneWidget,
    );
  });

  testWidgets('the tab indicator is drawn in the primary colour', (
    tester,
  ) async {
    await tester.pumpWidget(_ticket());
    await tester.pump();
    expect(
      find.byWidgetPredicate(
        (w) => w is ColoredBox && w.color == BeuiColors.light().primary,
      ),
      findsOneWidget,
    );
  });

  testWidgets('a pointer press on Sell switches the ticket to shares', (
    tester,
  ) async {
    await tester.pumpWidget(_ticket());
    await tester.pump();
    expect(find.text('Amount'), findsOneWidget);
    await tester.tap(find.text('Sell'));
    await tester.pump();
    expect(find.text('Shares'), findsOneWidget);
    expect(find.text('To receive'), findsOneWidget);
  });

  testWidgets('an empty trade shows the translated error on the button', (
    tester,
  ) async {
    await tester.pumpWidget(
      _ticket(labels: const {'enterAmount': 'Betrag eingeben'}),
    );
    await tester.pump();
    await tester.tap(find.byType(BeuiStatefulButton));
    await tester.pumpAndSettle();
    expect(find.text('Betrag eingeben'), findsOneWidget);
  });

  testWidgets('a buy below the minimum shows the translated minimum', (
    tester,
  ) async {
    await tester.pumpWidget(
      _ticket(labels: const {'minimum': 'Mindestens {amount}'}),
    );
    await tester.pump();
    await tester.enterText(find.byType(EditableText).first, '0.5');
    await tester.pump();
    await tester.tap(find.byType(BeuiStatefulButton));
    await tester.pumpAndSettle();
    expect(find.text(r'Mindestens $1'), findsOneWidget);
  });

  testWidgets(
    'a parent that goes from controlled to null keeps the order on screen',
    (tester) async {
      await tester.pumpWidget(
        _ticket(
          value: const BeuiPredictionMarketOrder(
            mode: BeuiPredictionMarketMode.buy,
            outcomeId: 'up',
            amount: '50',
          ),
        ),
      );
      await tester.pump();
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).controller.text,
        '50',
      );
      await tester.pumpWidget(_ticket());
      await tester.pump();
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).controller.text,
        '50',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('disposing while a trade is placing does not throw', (
    tester,
  ) async {
    await tester.pumpWidget(_ticket());
    await tester.pump();
    await tester.enterText(find.byType(EditableText).first, '10');
    await tester.pump();
    await tester.tap(find.byType(BeuiStatefulButton));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'reduced motion and text scale 2 at 360px lay out without error',
    (tester) async {
      // A ticket grows with its text and does not scroll: give the test window
      // room for the taller 2x layout.
      tester.view.physicalSize = const Size(360, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 640),
            textScaler: TextScaler.linear(2),
          ),
          child: _ticket(reduce: true),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a trade can be placed with the keyboard alone', (tester) async {
    BeuiPredictionMarketOrder? order;
    var trades = 0;
    await tester.pumpWidget(
      beuiTestApp(
        BeuiPredictionMarket(
          onValueChange: (value) => order = value,
          onTrade: (_, _) => trades++,
        ),
        width: 400,
      ),
    );
    await tester.pumpAndSettle();
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    await press(LogicalKeyboardKey.tab); // Buy
    await press(LogicalKeyboardKey.arrowRight);
    expect(order!.mode, BeuiPredictionMarketMode.sell);
    await press(LogicalKeyboardKey.arrowLeft);
    expect(order!.mode, BeuiPredictionMarketMode.buy);
    await press(LogicalKeyboardKey.tab); // the first outcome
    final first = order!.outcomeId;
    await press(LogicalKeyboardKey.arrowRight);
    expect(order!.outcomeId, isNot(first));
    await press(LogicalKeyboardKey.tab); // the amount
    expect(tester.testTextInput.hasAnyClients, isTrue);
    await press(LogicalKeyboardKey.tab); // the first quick amount
    await press(LogicalKeyboardKey.enter);
    expect(double.parse(order!.amount), greaterThan(0));
    for (var i = 0; i < 8 && trades == 0; i++) {
      await press(LogicalKeyboardKey.tab);
      if (FocusManager.instance.primaryFocus?.context
              ?.findAncestorWidgetOfExactType<BeuiStatefulButton>() !=
          null) {
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump(const Duration(milliseconds: 700));
        await tester.pumpAndSettle();
      }
    }
    expect(trades, 1);
  });

  testWidgets('the amount is one named field with a caret after its digits', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(const BeuiPredictionMarket(defaultAmount: '25'), width: 400),
    );
    await tester.pumpAndSettle();
    final field = find.semantics.byLabel('Amount');
    expect(field, findsOne);
    expect(field.evaluate().single.flagsCollection.isTextField, isTrue);
    await tester.enterText(find.byType(EditableText), '250');
    await tester.pumpAndSettle();
    final editable = tester.state<EditableTextState>(find.byType(EditableText));
    final box = editable.renderEditable;
    final caret = box.localToGlobal(
      box.getLocalRectForCaret(const TextPosition(offset: 3)).topLeft,
    );
    expect(caret.dx, closeTo(tester.getTopRight(find.text('0').first).dx, 3));
    // The dollar sign keeps the font of the app.
    final style = tester
        .widget<AnimatedDefaultTextStyle>(
          find
              .ancestor(
                of: find.text(r'$'),
                matching: find.byType(AnimatedDefaultTextStyle),
              )
              .first,
        )
        .style;
    expect(
      style.fontFamily,
      DefaultTextStyle.of(
        tester.element(find.byType(BeuiPredictionMarket)),
      ).style.fontFamily,
    );
    handle.dispose();
  });

  testWidgets('the order type sits at the right edge, tabs at full size', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(const BeuiPredictionMarket(), width: 360),
    );
    await tester.pumpAndSettle();
    final card = tester.getRect(find.byType(BeuiPredictionMarket));
    final arrow = tester.getRect(find.byIcon(LucideIcons.chevron_down));
    expect(card.right - arrow.right, closeTo(17, 0.5));
    final buy = tester.renderObject<RenderBox>(find.text('Buy'));
    expect(tester.getRect(find.text('Buy')).width, closeTo(buy.size.width, 1));
  });
}
