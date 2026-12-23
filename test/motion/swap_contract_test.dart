import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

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
}
