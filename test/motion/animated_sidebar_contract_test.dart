// Contract tests for BeuiAnimatedSidebar after the sync with source beUI
// 2a02046db: the messages map and `labels`, the rounded shapes, the 11px group
// label, the labelled scrim of the mobile sheet, and Escape to close.
import 'package:beui/beui.dart';
import 'package:beui/src/motion/animated_sidebar.dart';
import 'package:beui/src/motion/shared_layout_bg.dart' show beuiSharedPillKey;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

final _groups = [
  BeuiAnimatedSidebarGroup(
    items: const [
      BeuiAnimatedSidebarItem(
        id: 'search',
        label: 'Search',
        icon: Icons.search,
      ),
    ],
  ),
  BeuiAnimatedSidebarGroup(
    label: 'Workspaces',
    items: const [
      BeuiAnimatedSidebarItem(
        id: 'people',
        label: 'People',
        icon: Icons.people,
        children: [
          BeuiAnimatedSidebarItem(id: 'all-people', label: 'All people'),
          BeuiAnimatedSidebarItem(id: 'segments', label: 'Segments'),
        ],
      ),
      BeuiAnimatedSidebarItem(
        id: 'tasks',
        label: 'Tasks',
        icon: Icons.checklist,
      ),
      BeuiAnimatedSidebarItem(id: 'notes', label: 'Notes', icon: Icons.notes),
    ],
  ),
];

Widget _wrap(
  Widget child, {
  Size size = const Size(1024, 800),
  double textScale = 1,
  TextDirection direction = TextDirection.ltr,
}) {
  return MaterialApp(
    theme: BeuiTextTheme.trackingNormal(
      ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
    ),
    home: Scaffold(
      body: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
        ),
        child: Directionality(textDirection: direction, child: child),
      ),
    ),
  );
}

/// The app: a trigger and a sidebar, under a provider with [labels].
Widget _app({
  Map<String, String>? labels,
  String? sidebarLabel,
  Map<String, String>? sidebarLabels,
  String defaultSelectedId = 'tasks',
}) {
  return BeuiAnimatedSidebarProvider(
    labels: labels,
    child: Column(
      children: [
        const BeuiAnimatedSidebarTrigger(),
        Expanded(
          child: BeuiAnimatedSidebar(
            groups: _groups,
            defaultSelectedId: defaultSelectedId,
            semanticLabel: sidebarLabel,
            labels: sidebarLabels,
            child: const Text('Main'),
          ),
        ),
      ],
    ),
  );
}

IconButton _trigger(WidgetTester tester) =>
    tester.widget<IconButton>(find.byType(IconButton).first);

void main() {
  group('BeuiAnimatedSidebar messages', () {
    testWidgets('provider labels name the trigger, the sheet and its close', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _wrap(
          _app(
            labels: const {
              'toggle': 'Show menu',
              'close': 'Dismiss menu',
              'label': 'App menu',
            },
          ),
          size: const Size(400, 800),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Show menu'), findsWidgets);

      await tester.tap(find.byTooltip('Show menu').first);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Dismiss menu'), findsWidgets);
      handle.dispose();
    });

    testWidgets('the English defaults are used with no labels', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_wrap(_app()));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Toggle sidebar'), findsWidgets);
      expect(find.semantics.byLabel('Sidebar'), findsWidgets);
      handle.dispose();
    });

    testWidgets('a provider label names the desktop nav', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_wrap(_app(labels: const {'label': 'App menu'})));
      await tester.pumpAndSettle();
      expect(find.semantics.byLabel('App menu'), findsWidgets);
      handle.dispose();
    });

    testWidgets(
      'the sidebar labels win over the provider, semanticLabel over both',
      (tester) async {
        final handle = tester.ensureSemantics();
        await tester.pumpWidget(
          _wrap(
            _app(
              labels: const {'label': 'Provider nav'},
              sidebarLabels: const {'label': 'Local nav'},
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.semantics.byLabel('Local nav'), findsOneWidget);
        expect(find.semantics.byLabel('Provider nav'), findsNothing);

        await tester.pumpWidget(
          _wrap(
            _app(
              labels: const {'label': 'Provider nav'},
              sidebarLabels: const {'label': 'Local nav'},
              sidebarLabel: 'Pinned name',
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.semantics.byLabel('Pinned name'), findsOneWidget);
        handle.dispose();
      },
    );
  });

  group('BeuiAnimatedSidebar shapes and type', () {
    testWidgets(
      'the trigger is a 40 circle, as the source size-10 rounded-full',
      (tester) async {
        await tester.pumpWidget(_wrap(_app()));
        await tester.pumpAndSettle();
        final shape = _trigger(tester).style!.shape!.resolve(const {});
        expect(shape, isA<CircleBorder>());
      },
    );

    testWidgets('the active item sits on a fully round pill', (tester) async {
      await tester.pumpWidget(_wrap(_app(defaultSelectedId: 'tasks')));
      await tester.pumpAndSettle();
      final pill = tester.widget<DecoratedBox>(
        find.byKey(beuiAnimatedSidebarActiveKey),
      );
      expect(
        (pill.decoration as BoxDecoration).borderRadius,
        BorderRadius.circular(999),
      );
    });

    testWidgets('a group label is 11px, as the source text-[11px]', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap(_app()));
      await tester.pumpAndSettle();
      final style = tester.widget<Text>(find.text('WORKSPACES')).style!;
      expect(style.fontSize, 11);
    });
  });

  group('BeuiAnimatedSidebar active pill', () {
    testWidgets('follows its item when a submenu opens above it', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap(_app()));
      await tester.pumpAndSettle();
      double pillCentre() =>
          tester.getCenter(find.byKey(beuiAnimatedSidebarActiveKey)).dy;

      expect(pillCentre(), closeTo(tester.getCenter(find.text('Tasks')).dy, 2));

      // Opening People pushes Tasks down. The pill is not rebuilt by that, so
      // it must follow the size change on its own.
      await tester.tap(find.text('People'));
      await tester.pumpAndSettle();
      expect(pillCentre(), closeTo(tester.getCenter(find.text('Tasks')).dy, 2));
    });
  });

  group('BeuiAnimatedSidebar mobile sheet', () {
    testWidgets('the scrim is black at 40% once the sheet is open', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap(_app(), size: const Size(400, 800)));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(BeuiAnimatedSidebarTrigger));
      await tester.pumpAndSettle();

      final scrim = tester
          .widgetList<ColoredBox>(find.byType(ColoredBox))
          .where((box) => box.color.a > 0.2)
          .toList();
      expect(scrim, isNotEmpty);
      expect(scrim.first.color.a, closeTo(0.4, 0.01));
      expect(scrim.first.color.r, 0);
    });

    testWidgets('tapping the scrim closes the sheet', (tester) async {
      await tester.pumpWidget(_wrap(_app(), size: const Size(400, 800)));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(BeuiAnimatedSidebarTrigger));
      await tester.pumpAndSettle();
      expect(_trigger(tester).isSelected, isTrue);

      // Right of the 288 panel is the scrim.
      await tester.tapAt(const Offset(380, 400));
      await tester.pumpAndSettle();
      expect(_trigger(tester).isSelected, isFalse);
    });

    testWidgets('Escape closes the sheet and returns focus to the trigger', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap(_app(), size: const Size(400, 800)));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(BeuiAnimatedSidebarTrigger));
      await tester.pumpAndSettle();
      expect(_trigger(tester).isSelected, isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(_trigger(tester).isSelected, isFalse);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'beui_animated_sidebar_trigger',
      );
    });

    testWidgets('disposal mid-slide stops cleanly', (tester) async {
      await tester.pumpWidget(_wrap(_app(), size: const Size(400, 800)));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(BeuiAnimatedSidebarTrigger));
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
    });
  });

  group('BeuiAnimatedSidebar controlled state', () {
    testWidgets('a controlled expanded going back to null takes over again', (
      tester,
    ) async {
      final expanded = ValueNotifier<bool?>(true);
      addTearDown(expanded.dispose);
      await tester.pumpWidget(
        _wrap(
          ValueListenableBuilder<bool?>(
            valueListenable: expanded,
            builder: (context, value, _) => BeuiAnimatedSidebarProvider(
              expanded: value,
              onExpandedChange: (_) {},
              child: const Column(
                children: [
                  BeuiAnimatedSidebarTrigger(),
                  Expanded(
                    child: BeuiAnimatedSidebar(groups: [], child: Text('Main')),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(_trigger(tester).isSelected, isTrue);

      // Controlled: a tap asks, and the parent has not answered yet.
      await tester.tap(find.byType(BeuiAnimatedSidebarTrigger));
      await tester.pumpAndSettle();
      expect(_trigger(tester).isSelected, isTrue);

      // Back to uncontrolled: the tap now takes effect.
      expanded.value = null;
      await tester.pumpAndSettle();
      await tester.tap(find.byType(BeuiAnimatedSidebarTrigger));
      await tester.pumpAndSettle();
      expect(_trigger(tester).isSelected, isFalse);
    });
  });

  group('BeuiAnimatedSidebar at the edges of layout', () {
    testWidgets('text scale 2 at 360px lays out without an error', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(_app(), size: const Size(360, 800), textScale: 2),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Main'), findsOneWidget);
    });

    testWidgets('RTL lays out without an error', (tester) async {
      await tester.pumpWidget(_wrap(_app(), direction: TextDirection.rtl));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Main'), findsOneWidget);
    });
  });

  testWidgets('one pill glides to the row under the pointer', (tester) async {
    await tester.pumpWidget(_wrap(_app()));
    await tester.pumpAndSettle();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    expect(find.byKey(beuiSharedPillKey), findsNothing);
    await mouse.moveTo(tester.getCenter(find.text('People')));
    await tester.pumpAndSettle();
    final people = tester.getRect(find.byKey(beuiSharedPillKey));
    expect(people.height, 36);
    await mouse.moveTo(tester.getCenter(find.text('Notes')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 48));
    final mid = tester.getRect(find.byKey(beuiSharedPillKey)).top;
    await tester.pumpAndSettle();
    final notes = tester.getRect(find.byKey(beuiSharedPillKey)).top;
    expect(mid, inExclusiveRange(people.top, notes));
    await mouse.moveTo(const Offset(900, 700));
    await tester.pumpAndSettle();
    expect(find.byKey(beuiSharedPillKey), findsNothing);
  });

  for (final side in BeuiAnimatedSidebarSide.values) {
    testWidgets('off canvas, the ${side.name} panel slides at full width', (
      tester,
    ) async {
      Widget at(bool expanded) => _wrap(
        BeuiAnimatedSidebar(
          groups: _groups,
          expanded: expanded,
          onExpandedChange: (_) {},
          side: side,
          collapsible: BeuiAnimatedSidebarCollapsible.offcanvas,
          width: 256,
          // As wide as the sidebar allows: squeezing it would overflow.
          panelContent: const Row(children: [SizedBox(width: 240)]),
          child: const SizedBox.expand(),
        ),
      );
      final panel = find.byKey(beuiAnimatedSidebarChromeKey);
      await tester.pumpWidget(at(true));
      final open = tester.getRect(panel);
      for (final expanded in [false, true]) {
        await tester.pumpWidget(at(expanded));
        for (var i = 0; i < 60; i++) {
          await tester.pump(const Duration(milliseconds: 16));
          expect(tester.takeException(), isNull);
          expect(tester.getSize(panel).width, 256);
        }
      }
      expect(tester.getRect(panel), rectMoreOrLessEquals(open, epsilon: 0.01));
    });
  }
}
