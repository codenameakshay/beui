import 'package:beui/beui.dart';
import 'package:beui/src/motion/_focus_ring.dart';
import 'package:beui/src/motion/breadcrumb.dart' show beuiBreadcrumbMessages;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

Widget _crumbs({
  BeuiMessages? labels,
  String? label,
  String? overflowLabel,
  VoidCallback? onHome,
}) {
  return beuiTestApp(
    SizedBox(
      width: 360,
      child: BeuiBreadcrumb(
        label: label,
        labels: labels,
        child: BeuiBreadcrumbList(
          maxItems: 3,
          overflowLabel: overflowLabel,
          children: [
            BeuiBreadcrumbItem(
              key: const ValueKey('home'),
              child: BeuiBreadcrumbLink(
                onPressed: onHome ?? () {},
                child: const Text('Home'),
              ),
            ),
            BeuiBreadcrumbItem(
              key: const ValueKey('a'),
              child: BeuiBreadcrumbLink(
                onPressed: () {},
                child: const Text('Alpha'),
              ),
            ),
            BeuiBreadcrumbItem(
              key: const ValueKey('b'),
              child: BeuiBreadcrumbLink(
                onPressed: () {},
                child: const Text('Beta'),
              ),
            ),
            BeuiBreadcrumbItem(
              key: const ValueKey('c'),
              child: BeuiBreadcrumbPage(child: const Text('Gamma')),
            ),
          ],
        ),
      ),
    ),
  );
}

void main() {
  test('messages map carries every source key in English', () {
    expect(beuiBreadcrumbMessages, {
      'label': 'Breadcrumb',
      'showHidden': 'Show hidden paths',
    });
  });

  testWidgets('labels map names the landmark', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_crumbs(labels: {'label': 'Brotkrümel'}));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Brotkrümel'), findsOneWidget);
    expect(find.bySemanticsLabel('Breadcrumb'), findsNothing);
    handle.dispose();
  });

  testWidgets('a direct label wins over the labels map', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _crumbs(label: 'Direkt', labels: {'label': 'Karte'}),
    );
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Direkt'), findsOneWidget);
    expect(find.bySemanticsLabel('Karte'), findsNothing);
    handle.dispose();
  });

  testWidgets('the overflow button takes its name from the breadcrumb labels', (
    tester,
  ) async {
    await tester.pumpWidget(
      _crumbs(labels: {'showHidden': 'Verborgene Pfade'}),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('Verborgene Pfade'), findsOneWidget);
    expect(find.byTooltip('Show hidden paths'), findsNothing);
  });

  testWidgets('a direct overflowLabel wins over the breadcrumb labels', (
    tester,
  ) async {
    await tester.pumpWidget(
      _crumbs(overflowLabel: 'Direkt', labels: {'showHidden': 'Map'}),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('Direkt'), findsOneWidget);
    expect(find.byTooltip('Map'), findsNothing);
  });

  testWidgets('keyboard focus shows the ring; a pointer press does not', (
    tester,
  ) async {
    var pressed = 0;
    await tester.pumpWidget(_crumbs(onHome: () => pressed++));
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(
      find.byWidgetPredicate((w) => w is BeuiFocusRing && w.focused),
      findsOneWidget,
    );

    await tester.tap(find.text('Home'));
    await tester.pump();
    expect(pressed, 1);
    expect(
      find.byWidgetPredicate((w) => w is BeuiFocusRing && w.focused),
      findsNothing,
    );
  });

  testWidgets('the separator flips in right-to-left text', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        Directionality(
          textDirection: TextDirection.rtl,
          child: const BeuiBreadcrumbSeparator(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final turns = tester.widget<RotatedBox>(
      find.descendant(
        of: find.byType(BeuiBreadcrumbSeparator),
        matching: find.byType(RotatedBox),
      ),
    );
    expect(turns.quarterTurns, 2);
  });

  testWidgets('the overflow panel shows no dividers', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        BeuiBreadcrumb(
          child: BeuiBreadcrumbList(
            maxItems: 3,
            children: [
              for (final name in ['A', 'B', 'C', 'D', 'E'])
                BeuiBreadcrumbItem(
                  key: ValueKey(name),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const BeuiBreadcrumbSeparator(),
                      BeuiBreadcrumbLink(onPressed: () {}, child: Text(name)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final before = find.byIcon(LucideIcons.chevron_right).evaluate().length;
    // Between A and the button, the button and E, plus A's own.
    expect(before, 3);
    await tester.tap(find.byIcon(LucideIcons.ellipsis));
    await tester.pumpAndSettle();
    expect(find.text('C'), findsOneWidget);
    expect(find.byIcon(LucideIcons.chevron_right).evaluate().length, before);
  });
}
