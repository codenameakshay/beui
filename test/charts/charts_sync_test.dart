import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart' as support;

Widget _app(Widget child, {double? width}) =>
    support.beuiTestApp(child, width: width);

void main() {
  testWidgets('status bar translates built-in statuses and honors labels', (
    tester,
  ) async {
    const data = [
      BeuiStatusBarDatum(id: 'a', label: 'Mon', status: 'operational'),
    ];
    await tester.pumpWidget(_app(const BeuiStatusBar(data: data)));
    expect(find.text('Operational'), findsWidgets);

    await tester.pumpWidget(
      _app(
        const BeuiStatusBar(
          data: data,
          labels: {'operational': 'Bien', 'legend': 'Leyenda'},
        ),
      ),
    );
    expect(find.text('Bien'), findsWidgets);
    expect(find.text('Operational'), findsNothing);
  });

  testWidgets('heat calendar legend strings come from labels', (tester) async {
    await tester.pumpWidget(
      _app(const BeuiHeatCalendar(labels: {'less': 'menos', 'more': 'más'})),
    );
    await tester.pumpAndSettle();
    expect(find.text('menos'), findsOneWidget);
    expect(find.text('más'), findsOneWidget);
    expect(find.text('less'), findsNothing);
  });

  testWidgets('sparkline range summary uses the messages override', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      _app(
        const BeuiSparkline(
          data: [1, 2, 3],
          label: 'Revenue',
          messages: {'range': 'desde {first} hasta {last}'},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('desde 1 hasta 3')), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('returns calendar prints monthly numbers only on wide grids', (
    tester,
  ) async {
    const calendar = BeuiReturnsCalendar(
      years: [2024],
      returns: [
        [1, 2, 4, 8, -2, 0, 0, 0, 0, 0, 0, 0],
      ],
    );
    // Upstream returns-calendar/grid.tsx: the number shows from a 26.5rem
    // (424px) grid; below it only the tint carries the value.
    await tester.pumpWidget(_app(calendar, width: 320));
    await tester.pumpAndSettle();
    expect(find.text('8'), findsNothing);

    await tester.pumpWidget(_app(calendar, width: 600));
    await tester.pumpAndSettle();
    expect(find.text('8'), findsOneWidget);
  });
}
