// Strings the source reads out that no widget here used to say.
import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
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

  testWidgets('a screen reader can hold the hold button', (tester) async {
    final handle = tester.ensureSemantics();
    var done = 0;
    await tester.pumpWidget(
      beuiTestApp(
        BeuiHoldActionButton(
          holdDuration: const Duration(milliseconds: 400),
          onHoldComplete: () => done++,
          child: const Text('Hold to delete'),
        ),
      ),
    );
    tester.semantics.longPress(find.semantics.byLabel('Hold to delete'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(done, 0);
    await tester.pump(const Duration(milliseconds: 300));
    expect(done, 1);
    // It lets go by itself, ready for another.
    await tester.pump(const Duration(seconds: 1));
    tester.semantics.longPress(find.semantics.byLabel('Hold to delete'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(done, 2);
    await tester.pumpWidget(const SizedBox());
    handle.dispose();
  });

  testWidgets('a dialog adds no nameless stop, and its barrier has a name', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(
        BeuiOverlay(
          open: true,
          onDismiss: () {},
          overlayBuilder: (context, animation, link) => Center(
            child: TextButton(onPressed: () {}, child: const Text('OK')),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final silent = find.semantics.byPredicate((node) {
      final data = node.getSemanticsData();
      final stop =
          data.hasAction(SemanticsAction.tap) ||
          data.hasAction(SemanticsAction.focus);
      return stop && !node.isMergedIntoParent && data.label.isEmpty;
    });
    expect(silent, findsNothing);
    handle.dispose();
  });

  testWidgets('the multi-select field shares the line with its chips', (
    tester,
  ) async {
    Widget app(double width) => beuiTestApp(
      width: width,
      const BeuiMultiSelect(
        defaultValue: ['design', 'eng'],
        items: [
          BeuiMultiSelectOption(value: 'design', label: 'Design'),
          BeuiMultiSelectOption(value: 'eng', label: 'Engineering'),
        ],
      ),
    );
    await tester.pumpWidget(app(560));
    await tester.pumpAndSettle();
    final chip = tester.getRect(find.text('Engineering'));
    var field = tester.getRect(find.byType(TextField));
    expect((field.center.dy - chip.center.dy).abs(), lessThan(3));
    expect(field.width, greaterThanOrEqualTo(80));
    expect(field.left, greaterThan(chip.right));

    // Without 80px beside the chips it takes a line of its own.
    await tester.pumpWidget(app(250));
    await tester.pumpAndSettle();
    field = tester.getRect(find.byType(TextField));
    expect(
      field.top,
      greaterThan(tester.getRect(find.text('Engineering')).bottom),
    );
  });
}
