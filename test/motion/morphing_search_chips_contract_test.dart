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
      expect(find.semantics.byLabel(RegExp('^Buscador')), findsOneWidget);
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

  testWidgets('the panel is as wide as the bar, and recents can be removed', (
    tester,
  ) async {
    var recents = <String>[];
    await tester.pumpWidget(
      beuiTestApp(
        BeuiMorphingSearchChips(
          defaultRecents: const ['one', 'two'],
          onRecentsChange: (value) => recents = value,
          side: BeuiMorphingSearchChipsSide.bottom,
        ),
        width: 380,
      ),
    );
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    final row = tester.getRect(
      find.byKey(const ValueKey('beui-search-row-one')),
    );
    expect(row.width, 380 - 2 - 16);
    final cross = find.descendant(
      of: find.byKey(const ValueKey('beui-search-row-one')),
      matching: find.byIcon(LucideIcons.x),
    );
    await tester.tap(cross);
    await tester.pumpAndSettle();
    expect(recents, ['two']);
  });
}
