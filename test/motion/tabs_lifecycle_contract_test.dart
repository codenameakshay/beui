import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

const _tabs = [
  BeuiTab(value: 'all', label: Text('All')),
  BeuiTab(value: 'open', label: Text('Open')),
  BeuiTab(value: 'closed', label: Text('Closed')),
];

TextStyle _style(WidgetTester tester, String text) =>
    DefaultTextStyle.of(tester.element(find.text(text))).style;

void main() {
  final colors = BeuiColors.light();

  testWidgets('disposing while the indicator is still gliding throws nothing', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(BeuiTabs<String>(defaultValue: 'all', tabs: _tabs)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Closed'));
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
        const Directionality(
          textDirection: TextDirection.rtl,
          child: BeuiTabs<String>(defaultValue: 'all', tabs: _tabs),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(_style(tester, 'Open').color, colors.primaryForeground);
    expect(_style(tester, 'All').color, colors.mutedForeground);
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
            child: const BeuiTabs<String>(defaultValue: 'all', tabs: _tabs),
          ),
        ),
        width: 360,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Closed'), findsOneWidget);
  });
}
