// Strings the source reads out that no widget here used to say.
import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

void main() {
  testWidgets('a cooling resend button says when it is back', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(BeuiResendButton(onResend: () async {})),
    );
    final node = tester.getSemantics(
      find.bySemanticsLabel(beuiResendButtonMessages['resend']!),
    );
    expect(node.hint, startsWith('Available in '));
    await tester.pumpWidget(const SizedBox());
    handle.dispose();
  });

  testWidgets('the order book names its sides, price and columns', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(
        width: 420,
        const BeuiOrderBook(
          lastPrice: 100,
          bids: [BeuiOrderBookLevel(price: 99, size: 2)],
          asks: [BeuiOrderBookLevel(price: 101, size: 1)],
          labels: {
            'bidsTable': 'Compras',
            'cumulativeTotal': 'Acumulado',
            'referencePrice': 'Precio:',
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Compras'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^Precio:')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Acumulado')), findsNWidgets(2));
    handle.dispose();
  });

  testWidgets('a hover popover adds no Tab stop to a button', (tester) async {
    final button = FocusNode();
    addTearDown(button.dispose);
    await tester.pumpWidget(
      beuiTestApp(
        BeuiPopover(
          trigger: BeuiPopoverTrigger.hover,
          content: const Text('Panel'),
          child: TextButton(
            focusNode: button,
            onPressed: () {},
            child: const Text('Trigger'),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(button.hasPrimaryFocus, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a screen reader can hold the hold button', (tester) async {
    final handle = tester.ensureSemantics();
    var done = 0;
    await tester.pumpWidget(
      beuiTestApp(
        BeuiHoldActionButton(
          holdDuration: const Duration(milliseconds: 400),
          onHoldComplete: () => done++,
          child: const Text('Hold to delete'),
        ),
      ),
    );
    tester.semantics.longPress(find.semantics.byLabel('Hold to delete'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(done, 0);
    await tester.pump(const Duration(milliseconds: 300));
    expect(done, 1);
    // It lets go by itself, ready for another.
    await tester.pump(const Duration(seconds: 1));
    tester.semantics.longPress(find.semantics.byLabel('Hold to delete'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(done, 2);
    await tester.pumpWidget(const SizedBox());
    handle.dispose();
  });

  testWidgets('a dialog adds no nameless stop, and its barrier has a name', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(
        BeuiOverlay(
          open: true,
          onDismiss: () {},
          overlayBuilder: (context, animation, link) => Center(
            child: TextButton(onPressed: () {}, child: const Text('OK')),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final silent = find.semantics.byPredicate((node) {
      final data = node.getSemanticsData();
      final stop =
          data.hasAction(SemanticsAction.tap) ||
          data.hasAction(SemanticsAction.focus);
      return stop && !node.isMergedIntoParent && data.label.isEmpty;
    });
    expect(silent, findsNothing);
    handle.dispose();
  });

  testWidgets('the multi-select field shares the line with its chips', (
    tester,
  ) async {
    Widget app(double width) => beuiTestApp(
      width: width,
      const BeuiMultiSelect(
        defaultValue: ['design', 'eng'],
        items: [
          BeuiMultiSelectOption(value: 'design', label: 'Design'),
          BeuiMultiSelectOption(value: 'eng', label: 'Engineering'),
        ],
      ),
    );
    await tester.pumpWidget(app(560));
    await tester.pumpAndSettle();
    final chip = tester.getRect(find.text('Engineering'));
    var field = tester.getRect(find.byType(TextField));
    expect((field.center.dy - chip.center.dy).abs(), lessThan(3));
    expect(field.width, greaterThanOrEqualTo(80));
    expect(field.left, greaterThan(chip.right));

    // Without 80px beside the chips it takes a line of its own.
    await tester.pumpWidget(app(250));
    await tester.pumpAndSettle();
    field = tester.getRect(find.byType(TextField));
    expect(
      field.top,
      greaterThan(tester.getRect(find.text('Engineering')).bottom),
    );
  });

  testWidgets('a scroll-to trigger works from the keyboard and has a name', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      beuiTestApp(
        reduce: true,
        width: 300,
        SizedBox(
          height: 300,
          child: BeuiSmoothScroll(
            child: ListView(
              controller: controller,
              children: [
                const BeuiScrollTo(
                  to: 400,
                  semanticLabel: 'Further down',
                  child: SizedBox.square(dimension: 36),
                ),
                for (var i = 0; i < 20; i++) const SizedBox(height: 100),
              ],
            ),
          ),
        ),
      ),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Further down')),
      isSemantics(isButton: true, isFocusable: true, hasTapAction: true),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(controller.offset, 400);
    handle.dispose();
  });

  testWidgets('dock items and overflow actions work from the keyboard', (
    tester,
  ) async {
    final pressed = <String>[];
    await tester.pumpWidget(
      beuiTestApp(
        width: 600,
        Column(
          children: [
            BeuiDock(
              items: [
                BeuiDockItem(
                  icon: LucideIcons.house,
                  tooltip: 'Home',
                  onTap: () => pressed.add('home'),
                ),
                BeuiDockItem(
                  icon: LucideIcons.mail,
                  tooltip: 'Mail',
                  onTap: () => pressed.add('mail'),
                ),
              ],
            ),
            BeuiOverflowActions(
              primaryActions: [
                for (final name in ['Reply'])
                  BeuiOverflowActionItem(
                    id: name,
                    label: name,
                    onPressed: () => pressed.add(name),
                  ),
              ],
              overflowActions: [
                for (final name in ['Forward', 'Archive'])
                  BeuiOverflowActionItem(
                    id: name,
                    label: name,
                    onPressed: () => pressed.add(name),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
    Future<void> press(int tabs) async {
      for (var i = 0; i < tabs; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
    }

    await press(1);
    await press(1);
    await press(1);
    expect(pressed, ['home', 'mail', 'Reply']);
    // The next stop is the toggle, not an action that is still folded away.
    await press(1);
    expect(find.text('Archive'), findsOneWidget);
    expect(pressed, hasLength(3));
  });

  testWidgets('the multi-select line can be measured before it is laid out', (
    tester,
  ) async {
    const select = BeuiMultiSelect(
      defaultValue: ['design', 'eng'],
      items: [
        BeuiMultiSelectOption(value: 'design', label: 'Design'),
        BeuiMultiSelectOption(value: 'eng', label: 'Engineering'),
      ],
    );
    double middle(Finder of) => tester.getRect(of).center.dy;

    // Its own width has room for the 80px field beside the chips.
    await tester.pumpWidget(
      beuiTestApp(const Center(child: IntrinsicWidth(child: select))),
    );
    await tester.pumpAndSettle();
    expect(
      middle(find.byType(TextField)),
      closeTo(middle(find.text('Engineering')), 3),
    );

    // A dialog asks for the baseline without a layout.
    await tester.pumpWidget(
      beuiTestApp(
        width: 700,
        const IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text('Teams'),
              Expanded(child: select),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('tabs keep focus and pill as their width limit comes and goes', (
    tester,
  ) async {
    Widget app({required bool bounded}) {
      const tabs = BeuiTabs<String>(
        key: ValueKey('tabs'),
        defaultValue: 'b',
        tabs: [
          BeuiTab(value: 'a', label: Text('One')),
          BeuiTab(value: 'b', label: Text('Two')),
        ],
      );
      return beuiTestApp(
        width: 400,
        UnconstrainedBox(
          constrainedAxis: bounded ? Axis.horizontal : Axis.vertical,
          child: tabs,
        ),
      );
    }

    await tester.pumpWidget(app(bounded: true));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    final focused = FocusManager.instance.primaryFocus;
    for (final bounded in [false, true, false]) {
      await tester.pumpWidget(app(bounded: bounded));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(FocusManager.instance.primaryFocus, focused);
      final pill = tester.getRect(
        find.byKey(const ValueKey('beui_tabs_indicator')),
      );
      expect(pill.contains(tester.getCenter(find.text('Two').first)), isTrue);
    }
  });

  testWidgets('an overlay needs no Localizations to have a barrier', (
    tester,
  ) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(size: Size(800, 600)),
          child: Overlay(
            initialEntries: [
              OverlayEntry(
                builder: (_) => BeuiOverlay(
                  open: true,
                  overlayBuilder: (context, animation, link) =>
                      const Center(child: Text('Hi')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Hi'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
