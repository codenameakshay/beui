import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../support.dart';

Future<void> _open(WidgetTester tester, {String label = 'Create'}) async {
  await tester.tap(find.text(label).first);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 16));
  await tester.pump(const Duration(milliseconds: 800));
}

/// Cells draw their hairlines on a Container with the cell padding (12 by 24);
/// the header has its own bottom rule, so match on the padding too.
bool _isCell(Widget w) =>
    w is Container &&
    w.padding == const EdgeInsets.symmetric(horizontal: 12, vertical: 24);

int _bottomBorders(WidgetTester tester) => tester
    .widgetList<Container>(
      find.byWidgetPredicate((w) {
        if (!_isCell(w)) return false;
        final d = (w as Container).decoration;
        return d is BoxDecoration &&
            d.border is Border &&
            (d.border! as Border).bottom.width == 1;
      }),
    )
    .length;

int _rightBorders(WidgetTester tester) => tester
    .widgetList<Container>(
      find.byWidgetPredicate((w) {
        if (!_isCell(w)) return false;
        final d = (w as Container).decoration;
        return d is BoxDecoration &&
            d.border is Border &&
            (d.border! as Border).right.width == 1;
      }),
    )
    .length;

bool _hasRadius(WidgetTester tester, double radius) =>
    tester.widgetList<Container>(find.byType(Container)).any((c) {
      final d = c.decoration;
      return d is BoxDecoration &&
          d.borderRadius == BorderRadius.circular(radius);
    });

void main() {
  group('BeuiBloomMenu contract', () {
    testWidgets('labels translate the default items and the trigger, and '
        'onSelect still receives the English value', (tester) async {
      final semantics = tester.ensureSemantics();
      String? picked;
      await tester.pumpWidget(
        beuiTestApp(
          BeuiBloomMenu(
            onSelect: (v) => picked = v,
            labels: const {
              'create': 'Nuevo',
              'doc': 'Documento',
              'close': 'Cerrar',
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Nuevo'), findsOneWidget);
      expect(find.text('Create'), findsNothing);

      await _open(tester, label: 'Nuevo');
      expect(find.text('Documento'), findsOneWidget);
      expect(find.text('Doc'), findsNothing);
      expect(find.semantics.byLabel('Cerrar'), findsOneWidget);

      await tester.tap(find.text('Documento'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));
      expect(picked, 'Doc');
      semantics.dispose();
    });

    testWidgets('custom items keep their own labels even with a labels map', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(
          const BeuiBloomMenu(
            items: [
              BeuiBloomMenuItem(label: 'Doc', icon: LucideIcons.file_text),
              BeuiBloomMenuItem(label: 'Alpha', icon: LucideIcons.star),
            ],
            labels: {'doc': 'Documento'},
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _open(tester);
      expect(find.text('Doc'), findsOneWidget);
      expect(find.text('Documento'), findsNothing);
      expect(find.text('Alpha'), findsOneWidget);
    });

    testWidgets('the borders follow the real grid: a 7-item menu has 3 rows', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(
          BeuiBloomMenu(
            items: [
              for (final l in ['A', 'B', 'C', 'D', 'E', 'F', 'G'])
                BeuiBloomMenuItem(label: l, icon: LucideIcons.star),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _open(tester);
      // 7 cells in a 3-column grid: rows of 3, 3 and 1. Rows 0 and 1 have a
      // bottom edge (6 cells); the last row does not. Right edges sit on
      // columns 0 and 1 of every row that has them (2 + 2 + 1 = 5).
      expect(_bottomBorders(tester), 6);
      expect(_rightBorders(tester), 5);
    });

    testWidgets('the closed pill is 22 and the open panel 24 corners', (
      tester,
    ) async {
      await tester.pumpWidget(beuiTestApp(const BeuiBloomMenu()));
      await tester.pumpAndSettle();
      expect(_hasRadius(tester, 22), isTrue);
      await _open(tester);
      expect(_hasRadius(tester, 24), isTrue);
    });

    testWidgets('a pointer press on an item chooses it and closes the menu', (
      tester,
    ) async {
      String? picked;
      await tester.pumpWidget(
        beuiTestApp(BeuiBloomMenu(onSelect: (v) => picked = v)),
      );
      await tester.pumpAndSettle();
      await _open(tester);
      await tester.tap(find.text('Link'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));
      expect(picked, 'Link');
      expect(find.text('Link'), findsNothing);
    });

    testWidgets('disposing mid animation does not throw', (tester) async {
      await tester.pumpWidget(beuiTestApp(const BeuiBloomMenu()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create').first);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 800));
      expect(tester.takeException(), isNull);
    });
  });
}
