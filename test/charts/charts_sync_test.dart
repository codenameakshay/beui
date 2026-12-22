import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart' as support;

Widget _app(Widget child, {double? width}) =>
    support.beuiTestApp(child, width: width);

/// The family a text renders with: its own style, else the inherited default.
String? _effectiveFamily(WidgetTester tester, Finder text) {
  final own = tester.widget<Text>(text).style?.fontFamily;
  if (own != null) return own;
  return DefaultTextStyle.of(tester.element(text)).style.fontFamily;
}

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

  testWidgets('chart labels keep the brand sans family under a text override', (
    tester,
  ) async {
    // Legend items and the donut digits set their own TextStyle; without an
    // explicit family they fell back to the platform font instead of Geist.
    await tester.pumpWidget(
      _app(
        const BeuiBarChart(
          // The legend renders only with more than one series.
          series: [
            BeuiBarChartSeries(
              id: 'x',
              name: 'Subscriptions',
              color: '#2563eb',
              values: [40, 60],
            ),
            BeuiBarChartSeries(
              id: 'y',
              name: 'Services',
              color: '#0d9488',
              values: [20, 30],
            ),
          ],
          categories: ['A', 'B'],
        ),
      ),
    );
    await tester.pumpAndSettle();
    // The legend and the sr-only data table both show the series name. The
    // effective family is the text's own, or the DefaultTextStyle it inherits.
    final legend = find.descendant(
      of: find.byType(BeuiBarChartLegend),
      matching: find.text('Subscriptions'),
    );
    expect(_effectiveFamily(tester, legend), const BeuiTextTheme().sansFamily);

    await tester.pumpWidget(
      _app(
        const BeuiDonutChart(
          segments: [
            BeuiDonutSegment(id: 'a', name: 'A', color: '#2563eb', value: 60),
            BeuiDonutSegment(id: 'b', name: 'B', color: '#0d9488', value: 40),
          ],
          child: BeuiDonutCenter(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // The center readout is built from per-digit text, so check the first one.
    expect(
      _effectiveFamily(
        tester,
        find
            .descendant(
              of: find.byType(BeuiDonutCenter),
              matching: find.byType(Text),
            )
            .first,
      ),
      const BeuiTextTheme().sansFamily,
    );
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
