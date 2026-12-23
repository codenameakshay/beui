import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

const _items = [
  BeuiMorphingSearchItem(id: 'docs', title: 'Documentation'),
  BeuiMorphingSearchItem(id: 'pricing', title: 'Pricing'),
];

Widget _search({Map<String, String>? labels, String? placeholder}) {
  return beuiTestApp(
    BeuiMorphingSearch(items: _items, labels: labels, placeholder: placeholder),
    width: 320,
  );
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 60; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  group('BeuiMorphingSearch strings', () {
    testWidgets('labels override the trigger, dialog and results names', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _search(
          labels: const {
            'placeholder': 'Buscar',
            'dialog': 'Búsqueda',
            'results': 'Resultados',
          },
        ),
      );
      await _settle(tester);
      expect(find.bySemanticsLabel('Buscar'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Buscar'));
      await _settle(tester);
      expect(find.bySemanticsLabel('Búsqueda'), findsOneWidget);
      expect(find.bySemanticsLabel('Resultados'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('the empty message comes from labels when no item matches', (
      tester,
    ) async {
      await tester.pumpWidget(
        _search(labels: const {'empty': 'Sin resultados.'}),
      );
      await _settle(tester);
      await tester.tap(find.byType(OutlinedButton));
      await _settle(tester);

      await tester.enterText(find.byType(TextField), 'zzz');
      await _settle(tester);
      expect(find.text('Sin resultados.'), findsOneWidget);
      expect(find.text('No results found.'), findsNothing);
    });

    testWidgets('placeholder prop still wins over the labels map', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _search(placeholder: 'Find', labels: const {'placeholder': 'Buscar'}),
      );
      await _settle(tester);
      expect(find.bySemanticsLabel('Find'), findsOneWidget);
      expect(find.bySemanticsLabel('Buscar'), findsNothing);
      handle.dispose();
    });
  });
}
