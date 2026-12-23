import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import '../support.dart';

void main() {
  group('BeuiMorphingSearchChips contract', () {
    testWidgets('labels translate the placeholder and the field name', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        beuiTestApp(
          const BeuiMorphingSearchChips(
            labels: {'placeholder': 'Buscar', 'label': 'Buscador'},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Buscar'), findsOneWidget);
      expect(find.semantics.byLabel('Buscador'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('an added filter is announced to screen readers', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(beuiTestApp(const BeuiMorphingSearchChips()));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'invoices');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.semantics.byLabel('Added filter invoices'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a full chip list announces the limit and keeps the query', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        beuiTestApp(
          const BeuiMorphingSearchChips(defaultChips: ['a'], maxChips: 1),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'b');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.semantics.byLabel('Up to 1 filters'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'b',
      );
      semantics.dispose();
    });
  });
}
