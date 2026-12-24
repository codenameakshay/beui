// The keyboard outlines what it focuses; the mouse does not. The gallery's
// demo_click_focus_test.dart covers the mouse for every widget.
import 'package:beui/beui.dart';
import 'package:beui/src/motion/_focus_ring.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

void main() {
  final charts = <String, Widget>{
    'treemap': const BeuiTreemap(
      data: [
        BeuiTreemapNode.leaf(id: 'a', label: 'A', value: 3),
        BeuiTreemapNode.leaf(id: 'b', label: 'B', value: 2),
      ],
      child: BeuiTreemapPlot(),
    ),
    'sankey': const BeuiSankeyChart(
      nodes: [
        BeuiSankeyNode(id: 'a', label: 'A'),
        BeuiSankeyNode(id: 'b', label: 'B'),
      ],
      links: [BeuiSankeyLink(source: 'a', target: 'b', value: 1)],
      child: BeuiSankeyChartPlot(),
    ),
  };
  for (final MapEntry(key: name, value: chart) in charts.entries) {
    testWidgets('$name: Tab shows one outline, a click hides it', (
      tester,
    ) async {
      await tester.pumpWidget(beuiTestApp(chart, width: 500));
      await tester.pumpAndSettle();
      final rings = find.byType(BeuiFocusRing);
      int lit() => tester
          .widgetList<BeuiFocusRing>(rings)
          .where((r) => r.focused)
          .length;
      expect(lit(), 0);
      for (var i = 0; i < 4 && lit() == 0; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
      }
      expect(lit(), 1);
      await tester.tapAt(
        tester.getCenter(rings.first),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(lit(), 0);
    });
  }
}
