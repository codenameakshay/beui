import 'package:beui/beui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

const _indicator = ValueKey<String>('beui_tabs_indicator');

Widget _app({
  String? value,
  String? defaultValue,
  ValueChanged<String>? onChanged,
  BeuiTabsVariant variant = BeuiTabsVariant.pill,
  bool reduce = false,
  bool withContent = false,
}) {
  final tabs = BeuiTabs<String>(
    key: const ValueKey('tabs'),
    value: value,
    defaultValue: defaultValue,
    onChanged: onChanged,
    variant: variant,
    tabs: [
      BeuiTab(
        value: 'one',
        label: const Text('One'),
        content: withContent ? const Text('content One') : null,
      ),
      BeuiTab(
        value: 'two',
        label: const Text('Two'),
        content: withContent ? const Text('content Two') : null,
      ),
      BeuiTab(
        value: 'three',
        label: const Text('Three'),
        content: withContent ? const Text('content Three') : null,
      ),
    ],
  );
  return beuiTestApp(tabs, alignment: Alignment.topLeft, reduce: reduce);
}

double _indicatorX(WidgetTester tester) =>
    tester.getTopLeft(find.byKey(_indicator)).dx;

void main() {
  testWidgets('tabs in a Row are as wide as their labels', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        width: 500,
        const Row(
          children: [
            Expanded(child: Text('Title')),
            BeuiTabs<String>(
              defaultValue: 'a',
              tabs: [
                BeuiTab(value: 'a', label: SizedBox(width: 20, height: 20)),
                BeuiTab(value: 'b', label: SizedBox(width: 20, height: 20)),
              ],
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.byType(BeuiTabs<String>)).width,
      inInclusiveRange(60, 150),
    );
  });

  testWidgets('the scroll arrows work under reduced motion', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        reduce: true,
        width: 220,
        BeuiTabs<int>(
          defaultValue: 0,
          tabs: [
            for (var i = 0; i < 8; i++)
              BeuiTab(value: i, label: Text('Section $i')),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final before = tester.getTopLeft(find.text('Section 0').first).dx;
    await tester.tap(find.byIcon(LucideIcons.chevron_right));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      tester.getTopLeft(find.text('Section 0').first).dx,
      lessThan(before),
    );
  });

  group('BeuiTabs interaction', () {
    testWidgets('tap selects via onChanged (controlled)', (tester) async {
      String? changed;
      await tester.pumpWidget(
        _app(value: 'one', onChanged: (v) => changed = v),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Two'));
      await tester.pump();
      expect(changed, 'two');
    });

    testWidgets('Enter activates the focused tab', (tester) async {
      String? changed;
      await tester.pumpWidget(
        _app(value: 'one', onChanged: (v) => changed = v),
      );
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(changed, isNotNull);
    });

    testWidgets('arrow key moves selection to the next tab', (tester) async {
      String? changed;
      await tester.pumpWidget(
        _app(value: 'one', onChanged: (v) => changed = v),
      );
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(changed, 'two');
    });

    testWidgets('arrow-left from the first tab wraps to the last', (
      tester,
    ) async {
      String? changed;
      await tester.pumpWidget(
        _app(value: 'one', onChanged: (v) => changed = v),
      );
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(changed, 'three');
    });

    testWidgets('Home jumps to the first tab and End to the last', (
      tester,
    ) async {
      String? changed;
      await tester.pumpWidget(
        _app(value: 'two', onChanged: (v) => changed = v),
      );
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.home);
      await tester.pump();
      expect(changed, 'one');
      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await tester.pump();
      expect(changed, 'three');
    });
  });

  group('BeuiTabs icons', () {
    testWidgets('selected mode shows the icon only on the active tab', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(
          BeuiTabs<String>(
            value: 'home',
            icons: BeuiTabsIcons.selected,
            tabs: const [
              BeuiTab(
                value: 'home',
                icon: Icon(LucideIcons.house),
                label: Text('Home'),
              ),
              BeuiTab(
                value: 'stats',
                icon: Icon(LucideIcons.chart_column),
                label: Text('Stats'),
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(LucideIcons.house), findsOneWidget);
      final homeWidth = tester
          .getSize(
            find.ancestor(
              of: find.text('Home'),
              matching: find.byType(FocusableActionDetector),
            ),
          )
          .width;
      final statsWidth = tester
          .getSize(
            find.ancestor(
              of: find.text('Stats'),
              matching: find.byType(FocusableActionDetector),
            ),
          )
          .width;
      expect(homeWidth, greaterThan(statsWidth));
    });
  });

  group('BeuiTabs overflow', () {
    testWidgets('clips overflow and reveals later tabs with the chevron', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(
          BeuiTabs<String>(
            value: 'Overview',
            tabs: const [
              BeuiTab(value: 'Overview', label: Text('Account Overview')),
              BeuiTab(value: 'Activity', label: Text('Recent Activity')),
              BeuiTab(value: 'Analytics', label: Text('Usage Analytics')),
              BeuiTab(value: 'Members', label: Text('Team Members')),
              BeuiTab(value: 'Billing', label: Text('Billing')),
              BeuiTab(value: 'Settings', label: Text('Settings')),
            ],
          ),
          width: 320,
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final viewport = tester.getRect(find.byType(SingleChildScrollView));
      expect(
        tester.getCenter(find.text('Settings')).dx,
        greaterThan(viewport.right),
      );

      for (var i = 0; i < 10; i++) {
        if (tester.getCenter(find.text('Settings')).dx < viewport.right) break;
        await tester.tap(find.byTooltip('Scroll tabs right'));
        await tester.pumpAndSettle();
      }

      expect(tester.takeException(), isNull);
      expect(
        tester.getCenter(find.text('Settings')).dx,
        lessThan(viewport.right),
      );
    });

    testWidgets('unselected tab text uses foreground while hovered', (
      tester,
    ) async {
      await tester.pumpWidget(_app(value: 'one'));
      await tester.pumpAndSettle();

      Color textColor() => tester
          .widget<AnimatedDefaultTextStyle>(
            find
                .ancestor(
                  of: find.text('Two'),
                  matching: find.byType(AnimatedDefaultTextStyle),
                )
                .first,
          )
          .style
          .color!;

      final colors = BeuiColors.light();
      expect(textColor(), colors.mutedForeground);

      final previousStrategy = FocusManager.instance.highlightStrategy;
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      addTearDown(() {
        FocusManager.instance.highlightStrategy = previousStrategy;
      });
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(find.text('Two')));
      await tester.pumpAndSettle();

      expect(textColor(), colors.foreground);
    });
  });

  group('BeuiTabs content', () {
    testWidgets('shows the active panel and swaps on selection', (
      tester,
    ) async {
      await tester.pumpWidget(_app(defaultValue: 'one', withContent: true));
      await tester.pumpAndSettle();
      expect(find.text('content One'), findsOneWidget);
      expect(find.text('content Two'), findsNothing);

      await tester.tap(find.text('Two'));
      await tester.pumpAndSettle();
      expect(find.text('content Two'), findsOneWidget);
      expect(find.text('content One'), findsNothing);
    });

    testWidgets('panel stays left-aligned mid-transition', (tester) async {
      Widget build(String value) => beuiTestApp(
        BeuiTabs<String>(
          key: const ValueKey('t'),
          value: value,
          tabs: const [
            BeuiTab(
              value: 'a',
              label: Text('A'),
              content: Text('a very long panel body for tab a'),
            ),
            BeuiTab(value: 'b', label: Text('B'), content: Text('short b')),
          ],
        ),
        alignment: Alignment.topLeft,
      );
      await tester.pumpWidget(build('a'));
      await tester.pumpAndSettle();
      final leftA = tester
          .getTopLeft(find.text('a very long panel body for tab a'))
          .dx;

      await tester.pumpWidget(build('b'));
      await tester.pump(); // begin transition (both panels stacked)
      await tester.pump(const Duration(milliseconds: 60));
      final leftB = tester.getTopLeft(find.text('short b')).dx;

      // The narrow incoming panel must stay at the left, not center within the
      // wider outgoing panel's footprint.
      expect(leftB, closeTo(leftA, 0.5));
      await tester.pumpAndSettle();
    });
  });

  group('BeuiTabs semantics', () {
    testWidgets('active tab is selected, others are not', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_app(value: 'two'));
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(find.text('Two')),
        isSemantics(isSelected: true, isButton: true),
      );
      expect(
        tester.getSemantics(find.text('One')),
        isSemantics(isSelected: false),
      );
      handle.dispose();
    });
  });

  group('BeuiTabs variants', () {
    for (final variant in BeuiTabsVariant.values) {
      testWidgets('renders an indicator for $variant', (tester) async {
        await tester.pumpWidget(_app(value: 'one', variant: variant));
        await tester.pumpAndSettle();
        expect(find.byKey(_indicator), findsOneWidget);
      });
    }
  });

  group('BeuiTabs motion fidelity', () {
    testWidgets('indicator glides between tabs under normal motion', (
      tester,
    ) async {
      await tester.pumpWidget(_app(value: 'one'));
      await tester.pumpAndSettle();
      final x1 = _indicatorX(tester);

      await tester.pumpWidget(_app(value: 'three'));
      await tester.pump(); // post-frame measure retargets
      await tester.pump(const Duration(milliseconds: 40));
      final xMid = _indicatorX(tester);
      await tester.pumpAndSettle();
      final x3 = _indicatorX(tester);

      expect(xMid, greaterThan(x1));
      expect(xMid, lessThan(x3));
      expect(x3, greaterThan(x1));
    });

    testWidgets('indicator snaps under reduced motion', (tester) async {
      await tester.pumpWidget(_app(value: 'one', reduce: true));
      await tester.pumpAndSettle();
      final x1 = _indicatorX(tester);

      await tester.pumpWidget(_app(value: 'three', reduce: true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1));
      final xImmediate = _indicatorX(tester);
      await tester.pumpAndSettle();
      final x3 = _indicatorX(tester);

      expect(x3, greaterThan(x1));
      expect(xImmediate, closeTo(x3, 0.5));
    });
  });

  testWidgets('rest-state golden (all three variants)', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: BeuiTextTheme.trackingNormal(
          ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
        ),
        home: const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _VariantRow(BeuiTabsVariant.pill),
                SizedBox(height: 20),
                _VariantRow(BeuiTabsVariant.segment),
                SizedBox(height: 20),
                _VariantRow(BeuiTabsVariant.underline),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(Column).first,
      matchesGoldenFile('goldens/beui_tabs.png'),
    );
  });

  // The per-instance overrides exist so a host can match the source's own
  // `TabsList` classes (flex-wrap justify-center, gap-*, rounded-*, trigger
  // px-*/py-*) without hardcoding the variant defaults.
  group('BeuiTabs list overrides', () {
    Widget host({
      bool wrap = false,
      double? gap,
      BorderRadiusGeometry? listBorderRadius,
      EdgeInsetsGeometry? triggerPadding,
      double width = 600,
    }) => beuiTestApp(
      BeuiTabs<String>(
        defaultValue: 'one',
        wrap: wrap,
        gap: gap,
        listBorderRadius: listBorderRadius,
        triggerPadding: triggerPadding,
        tabs: const [
          BeuiTab(value: 'one', label: Text('One')),
          BeuiTab(value: 'two', label: Text('Two')),
          BeuiTab(value: 'three', label: Text('Three')),
        ],
      ),
      alignment: Alignment.topLeft,
      width: width,
    );

    testWidgets('defaults are unchanged: single row, no Wrap, 4px gap', (
      tester,
    ) async {
      await tester.pumpWidget(host());
      await tester.pumpAndSettle();

      expect(find.byType(Wrap), findsNothing);
      final one = tester.getTopLeft(find.text('One'));
      expect(tester.getTopLeft(find.text('Two')).dy, one.dy);
      expect(tester.getTopLeft(find.text('Three')).dy, one.dy);
    });

    testWidgets('gap overrides the variant default spacing', (tester) async {
      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      final tightGap =
          tester.getTopLeft(find.text('Two')).dx -
          tester.getTopRight(find.text('One')).dx;

      await tester.pumpWidget(host(gap: 24));
      await tester.pumpAndSettle();
      final wideGap =
          tester.getTopLeft(find.text('Two')).dx -
          tester.getTopRight(find.text('One')).dx;

      expect(wideGap - tightGap, moreOrLessEquals(20, epsilon: 0.5));
    });

    testWidgets('wrap keeps triggers on one run when they fit', (tester) async {
      // The real defect this guards: a trigger that fills its bounded width
      // puts every label on its own run, which is what the shader-background
      // preset list rendered. Sharing a run is the assertion that matters —
      // merely landing on different rows proves nothing.
      await tester.pumpWidget(host(wrap: true, width: 600));
      await tester.pumpAndSettle();

      expect(find.byType(Wrap), findsOneWidget);
      final y = tester.getTopLeft(find.text('One')).dy;
      expect(tester.getTopLeft(find.text('Two')).dy, y);
      expect(tester.getTopLeft(find.text('Three')).dy, y);
      // ...and each trigger is sized to its label, not to the bounded width.
      expect(
        tester
            .getSize(
              find
                  .ancestor(
                    of: find.text('One'),
                    matching: find.byType(Padding),
                  )
                  .first,
            )
            .width,
        lessThan(200),
      );
    });

    testWidgets('wrap centres its runs in a stretched list', (tester) async {
      // A wrapped list shrink-wraps to its widest run; the Stack used to pin
      // that to the left, shifting every run off-centre in a stretched list.
      await tester.pumpWidget(
        MaterialApp(
          theme: BeuiTextTheme.trackingNormal(
            ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
          ),
          home: Scaffold(
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                BeuiTabs<String>(
                  defaultValue: 'one',
                  wrap: true,
                  tabs: const [
                    BeuiTab(value: 'one', label: Text('One')),
                    BeuiTab(value: 'two', label: Text('Two')),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final list = tester.getRect(find.byType(BeuiTabs<String>));
      final runLeft = tester.getRect(find.text('One')).left;
      final runRight = tester.getRect(find.text('Two')).right;
      expect(
        (runLeft + runRight) / 2,
        moreOrLessEquals(list.center.dx, epsilon: 2),
      );
    });

    testWidgets('wrap flows onto a second run when too narrow', (tester) async {
      await tester.pumpWidget(host(wrap: true, width: 130));
      await tester.pumpAndSettle();

      expect(
        tester.getTopLeft(find.text('Three')).dy,
        greaterThan(tester.getTopLeft(find.text('One')).dy),
      );
    });

    testWidgets('triggerPadding widens the trigger box', (tester) async {
      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      final narrow = tester.getSize(
        find
            .ancestor(of: find.text('One'), matching: find.byType(Padding))
            .first,
      );

      await tester.pumpWidget(
        host(triggerPadding: const EdgeInsets.symmetric(horizontal: 40)),
      );
      await tester.pumpAndSettle();
      final wide = tester.getSize(
        find
            .ancestor(of: find.text('One'), matching: find.byType(Padding))
            .first,
      );

      expect(wide.width, greaterThan(narrow.width));
    });

    testWidgets('listBorderRadius overrides the pill default', (tester) async {
      await tester.pumpWidget(host(listBorderRadius: BorderRadius.circular(4)));
      await tester.pumpAndSettle();

      final decorated = tester
          .widgetList<DecoratedBox>(find.byType(DecoratedBox))
          .map((d) => d.decoration)
          .whereType<BoxDecoration>()
          .where((d) => d.borderRadius == BorderRadius.circular(4));
      expect(decorated, isNotEmpty);
    });
  });
}

class _VariantRow extends StatelessWidget {
  const _VariantRow(this.variant);
  final BeuiTabsVariant variant;

  @override
  Widget build(BuildContext context) {
    return BeuiTabs<String>(
      defaultValue: 'two',
      variant: variant,
      tabs: const [
        BeuiTab(value: 'one', label: Text('Overview')),
        BeuiTab(value: 'two', label: Text('Activity')),
        BeuiTab(value: 'three', label: Text('Settings')),
      ],
    );
  }
}
