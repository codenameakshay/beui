import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

// The same frame the swap's own tests use: a 420px card in a scrolling page.
Widget _wrap(Widget child) => MaterialApp(
  theme: BeuiTextTheme.trackingNormal(
    ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
  ),
  home: Scaffold(
    body: SingleChildScrollView(
      child: Center(child: SizedBox(width: 420, child: child)),
    ),
  ),
);

void main() {
  group('BeuiMultiChainSwap contract', () {
    testWidgets('labels translate the header, the flip button and settings', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _wrap(
          const BeuiMultiChainSwap(
            labels: {
              'title': 'Intercambio',
              'reverse': 'Invertir',
              'settings': 'Ajustes',
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Intercambio'), findsOneWidget);
      expect(find.semantics.byLabel('Invertir'), findsOneWidget);
      expect(find.semantics.byLabel('Ajustes'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('the English defaults stand when no labels are given', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(_wrap(const BeuiMultiChainSwap()));
      await tester.pumpAndSettle();
      expect(find.text('Swap'), findsOneWidget);
      expect(find.semantics.byLabel('Reverse direction'), findsOneWidget);
      semantics.dispose();
    });
  });

  testWidgets('a token is chosen with the keyboard, and focus comes back', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        const SingleChildScrollView(child: BeuiMultiChainSwap()),
        width: 420,
      ),
    );
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    String? focused() {
      String? label;
      FocusManager.instance.primaryFocus?.context?.visitChildElements((e) {
        void walk(Element e) {
          final w = e.widget;
          if (label == null && w is Semantics) label = w.properties.label;
          if (label == null) e.visitChildren(walk);
        }

        walk(e);
      });
      return label;
    }

    Future<void> tabTo(String label) async {
      for (var i = 0; i < 12 && focused() != label; i++) {
        await press(LogicalKeyboardKey.tab);
      }
      expect(focused(), label);
    }

    await tabTo('ETH');
    await press(LogicalKeyboardKey.enter);
    expect(find.byType(EditableText).hitTestable(), findsOneWidget);
    // Escape closes the sheet and gives focus back.
    await press(LogicalKeyboardKey.escape);
    expect(find.text('No tokens found'), findsNothing);
    expect(focused(), 'ETH');
    await press(LogicalKeyboardKey.enter);
    // Tab never leaves the sheet for the card behind it.
    for (var i = 0; i < 30; i++) {
      await press(LogicalKeyboardKey.tab);
      expect(focused(), isNot(anyOf('Settings', 'Reverse direction')));
    }
    await tester.enterText(find.byType(EditableText).last, 'aztec');
    await tester.pumpAndSettle();
    await tester.tap(find.text('AZTEC'));
    await tester.pumpAndSettle();
    // It has no balance in the default tokens.
    expect(find.text('Insufficient AZTEC'), findsOneWidget);
    expect(find.text('0.00 · Ethereum'), findsOneWidget);
    expect(focused(), 'AZTEC');
  });

  testWidgets('quote values end at the right edge, at any text size', (
    tester,
  ) async {
    for (final scale in [1.0, 2.0]) {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        beuiTestApp(
          Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: const SingleChildScrollView(child: BeuiMultiChainSwap()),
            ),
          ),
          width: 420,
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
      expect(
        tester.getRect(find.text(r'$0.42')).right,
        closeTo(tester.getRect(find.text('0.50%')).right, 0.5),
      );
    }
  });
}
