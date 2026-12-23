import 'package:beui/beui.dart';
import 'package:beui/src/motion/expandable_tabs.dart'
    show beuiExpandableTabsMessages;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

BeuiExpandableTabsItem _tab(String id, IconData icon) {
  return BeuiExpandableTabsItem(
    id: id,
    label: id,
    icon: icon,
    content: Text('$id panel'),
  );
}

Widget _bar({BeuiMessages? labels}) {
  return beuiTestApp(
    BeuiExpandableTabs(
      items: [_tab('Home', Icons.home), _tab('Mail', Icons.mail)],
      defaultValue: 'Home',
      labels: labels,
    ),
  );
}

void main() {
  test('messages map carries the source key in English', () {
    expect(beuiExpandableTabsMessages, {'label': 'Navigation tabs'});
  });

  testWidgets('the bar is named Navigation tabs by default', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_bar());
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Navigation tabs'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('labels map renames the bar for screen readers', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_bar(labels: {'label': 'Hauptnavigation'}));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Hauptnavigation'), findsOneWidget);
    expect(find.bySemanticsLabel('Navigation tabs'), findsNothing);
    handle.dispose();
  });

  testWidgets('a tap outside the bar closes the open panel', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        Stack(
          children: [
            const Positioned(
              left: 0,
              top: 0,
              child: SizedBox(width: 40, height: 40, child: Text('outside')),
            ),
            Positioned(
              left: 0,
              bottom: 0,
              child: BeuiExpandableTabs(
                items: [_tab('Home', Icons.home), _tab('Mail', Icons.mail)],
                defaultValue: 'Home',
              ),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Home panel'), findsOneWidget);

    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    expect(find.text('Home panel'), findsNothing);
  });
}
