import 'package:beui/beui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support.dart';

Widget _menu({
  List<BeuiContextMenuItem>? items,
  Alignment alignment = Alignment.center,
  bool rtl = false,
}) {
  final menu = BeuiContextMenu(
    items:
        items ??
        [
          BeuiContextMenuItem(label: 'Open', onSelect: () {}),
          const BeuiContextMenuItem.separator(),
          BeuiContextMenuItem.checkbox(
            label: 'Keep offline',
            checked: true,
            onCheckedChange: (_) {},
          ),
        ],
    child: const SizedBox(
      width: 160,
      height: 80,
      child: Center(child: Text('Trigger')),
    ),
  );
  return beuiTestApp(
    rtl ? Directionality(textDirection: TextDirection.rtl, child: menu) : menu,
    alignment: alignment,
  );
}

Future<void> _open(WidgetTester tester, {String text = 'Trigger'}) async {
  await tester.tap(find.text(text), buttons: kSecondaryButton);
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// The rounded panel box: the one with the menu's 16px radius.
Rect _panelRect(WidgetTester tester) {
  return tester.getRect(
    find.byWidgetPredicate(
      (w) =>
          w is Container &&
          w.decoration is BoxDecoration &&
          (w.decoration! as BoxDecoration).borderRadius ==
              BorderRadius.circular(16),
    ),
  );
}

void main() {
  testWidgets('separators run edge to edge inside the panel', (tester) async {
    await tester.pumpWidget(_menu());
    await _open(tester);
    final divider = tester.getRect(find.byType(Divider));
    final panel = _panelRect(tester);
    // The panel's 1px border is the only gap on either side.
    expect(divider.left - panel.left, lessThan(2));
    expect(panel.right - divider.right, lessThan(2));
  });

  testWidgets('in right-to-left text the check still sits at the row end', (
    tester,
  ) async {
    await tester.pumpWidget(_menu(rtl: true));
    await _open(tester);
    final label = tester.getRect(find.text('Keep offline'));
    final check = tester.getRect(
      find
          .byWidgetPredicate((w) => w is Icon && w.icon == LucideIcons.check)
          .first,
    );
    expect(check.center.dx, lessThan(label.center.dx));
  });

  testWidgets(
    'on a 360px screen the menu opened at the right edge stays on screen',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_menu(alignment: Alignment.centerRight));
      await _open(tester);
      final panel = _panelRect(tester);
      expect(panel.left, greaterThanOrEqualTo(0));
      expect(panel.right, lessThanOrEqualTo(360));
    },
  );
}
