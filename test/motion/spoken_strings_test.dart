// Strings the source reads out that no widget here used to say.
import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

void main() {
  testWidgets('a cooling resend button says when it is back', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(BeuiResendButton(onResend: () async {})),
    );
    final node = tester.getSemantics(
      find.bySemanticsLabel(beuiResendButtonMessages['resend']!),
    );
    expect(node.hint, startsWith('Available in '));
    await tester.pumpWidget(const SizedBox());
    handle.dispose();
  });

  testWidgets('the order book names its sides, price and columns', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(
        width: 420,
        const BeuiOrderBook(
          lastPrice: 100,
          bids: [BeuiOrderBookLevel(price: 99, size: 2)],
          asks: [BeuiOrderBookLevel(price: 101, size: 1)],
          labels: {
            'bidsTable': 'Compras',
            'cumulativeTotal': 'Acumulado',
            'referencePrice': 'Precio:',
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Compras'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^Precio:')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Acumulado')), findsNWidgets(2));
    handle.dispose();
  });

  testWidgets('a hover popover adds no Tab stop to a button', (tester) async {
    final button = FocusNode();
    addTearDown(button.dispose);
    await tester.pumpWidget(
      beuiTestApp(
        BeuiPopover(
          trigger: BeuiPopoverTrigger.hover,
          content: const Text('Panel'),
          child: TextButton(
            focusNode: button,
            onPressed: () {},
            child: const Text('Trigger'),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(button.hasPrimaryFocus, isTrue);
    await tester.pumpWidget(const SizedBox());
  });
}
