import 'package:beui/beui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  group('BeuiPagination strings', () {
    testWidgets('labels override the navigation, page and gap names', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(
          BeuiPagination(
            totalPages: 30,
            defaultPage: 10,
            labels: const {
              'label': 'Paginación',
              'previous': 'Anterior',
              'next': 'Siguiente',
              'back': 'Atrás {count} páginas',
              'forward': 'Adelante {count} páginas',
              'page': 'Página {page}',
            },
          ),
        ),
      );
      await _settle(tester);

      expect(find.bySemanticsLabel('Paginación'), findsOneWidget);
      expect(find.bySemanticsLabel('Anterior'), findsOneWidget);
      expect(find.bySemanticsLabel('Siguiente'), findsOneWidget);
      expect(find.bySemanticsLabel('Atrás 5 páginas'), findsOneWidget);
      expect(find.bySemanticsLabel('Adelante 5 páginas'), findsOneWidget);
      expect(find.bySemanticsLabel('Página 9'), findsOneWidget);
    });

    testWidgets('an unset label keeps the English default', (tester) async {
      await tester.pumpWidget(
        beuiTestApp(const BeuiPagination(totalPages: 5, defaultPage: 2)),
      );
      await _settle(tester);

      expect(find.bySemanticsLabel('Pagination'), findsOneWidget);
      expect(find.bySemanticsLabel('Previous page'), findsOneWidget);
      expect(find.bySemanticsLabel('Page 3'), findsOneWidget);
    });

    testWidgets('semanticLabel prop still wins over the labels map', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(
          const BeuiPagination(
            totalPages: 5,
            semanticLabel: 'Results',
            labels: {'label': 'Paginación'},
          ),
        ),
      );
      await _settle(tester);

      expect(find.bySemanticsLabel('Results'), findsOneWidget);
      expect(find.bySemanticsLabel('Paginación'), findsNothing);
    });
  });

  group('BeuiPagination input', () {
    testWidgets('Tab to Previous and Enter picks page 1', (tester) async {
      int? picked;
      await tester.pumpWidget(
        beuiTestApp(
          BeuiPagination(
            totalPages: 5,
            defaultPage: 2,
            onPageChange: (p) => picked = p,
          ),
        ),
      );
      await _settle(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await _settle(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _settle(tester);

      expect(picked, 1);
    });

    testWidgets('a pointer press on a page reports that page', (tester) async {
      int? picked;
      await tester.pumpWidget(
        beuiTestApp(
          BeuiPagination(
            totalPages: 5,
            defaultPage: 1,
            onPageChange: (p) => picked = p,
          ),
        ),
      );
      await _settle(tester);

      await tester.tap(find.bySemanticsLabel('Page 4'));
      await _settle(tester);
      expect(picked, 4);
    });
  });
}
