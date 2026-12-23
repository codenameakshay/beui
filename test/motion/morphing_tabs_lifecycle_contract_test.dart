import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

BeuiMorphingTabsItem _item(String id) => BeuiMorphingTabsItem(
  id: id,
  label: 'Item ${id.toUpperCase()}',
  content: Text('Panel ${id.toUpperCase()}'),
);

void main() {
  testWidgets('disposing while the glide is still moving throws nothing', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        BeuiMorphingTabs(items: [_item('a'), _item('b'), _item('c')]),
        width: 600,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Item B'));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pumpWidget(const SizedBox());
    for (var t = 0; t < 400; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('right to left, a tap selects the tab it lands on', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        Directionality(
          textDirection: TextDirection.rtl,
          child: BeuiMorphingTabs(items: [_item('a'), _item('b')]),
        ),
        width: 600,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Item B'));
    await tester.pumpAndSettle();
    expect(find.text('Panel B'), findsOneWidget);
    expect(find.text('Panel A'), findsNothing);
  });

  testWidgets('at text scale 2 in a 360px column nothing overflows', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: BeuiMorphingTabs(
              items: [_item('a'), _item('b'), _item('c')],
            ),
          ),
        ),
        width: 360,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
