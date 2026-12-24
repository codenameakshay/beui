import 'dart:io';

import 'package:beui/beui.dart';
import 'package:beui/src/motion/tabs.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

/// Records the sounds beUI asks to play, instead of playing them.
class _FakeOutput extends BeuiSoundOutput {
  final List<String> plays = [];

  @override
  void play(BeuiSound sound, {required double volume, required double pitch}) =>
      plays.add(sound.name);
}

const _tabs = [
  BeuiTab(value: 'all', label: Text('All')),
  BeuiTab(value: 'open', label: Text('Open')),
  BeuiTab(value: 'closed', label: Text('Closed')),
];

const _names = [
  'Overview',
  'Activity',
  'Analytics',
  'Members',
  'Billing',
  'Settings',
];

final _overflowing = [
  for (final name in _names) BeuiTab(value: name, label: Text(name)),
];

TextStyle _style(WidgetTester tester, String text) =>
    DefaultTextStyle.of(tester.element(find.text(text))).style;

void main() {
  final colors = BeuiColors.light();

  test('the key set is the source tabsMessages', () {
    expect(beuiTabsMessages.keys.toList(), ['scrollLeft', 'scrollRight']);
  });

  test('every key is read by the component source', () {
    final source = File('lib/src/motion/tabs.dart').readAsStringSync();
    final unused = [
      for (final key in beuiTabsMessages.keys)
        if (!source.contains("t('$key')")) key,
    ];
    expect(unused, isEmpty);
  });

  group('labels', () {
    testWidgets('scroll buttons speak the English defaults', (tester) async {
      await tester.pumpWidget(
        beuiTestApp(BeuiTabs<String>(tabs: _overflowing), width: 220),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Scroll tabs left'), findsOneWidget);
      expect(find.byTooltip('Scroll tabs right'), findsOneWidget);
    });

    testWidgets('a per-instance label wins over the app provider', (
      tester,
    ) async {
      await tester.pumpWidget(
        BeuiLocaleProvider(
          messages: const {
            'tabs': {'scrollLeft': 'Links', 'scrollRight': 'Rechts'},
          },
          child: beuiTestApp(
            BeuiTabs<String>(
              tabs: _overflowing,
              labels: const {'scrollLeft': 'Zurück'},
            ),
            width: 220,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Zurück'), findsOneWidget);
      expect(find.byTooltip('Rechts'), findsOneWidget);
      expect(find.byTooltip('Links'), findsNothing);
    });
  });

  group('sound', () {
    testWidgets('plays once per real change and stays silent on a repeat', (
      tester,
    ) async {
      final fake = _FakeOutput();
      final previous = BeuiSoundOutput.instance;
      BeuiSoundOutput.instance = fake;
      addTearDown(() => BeuiSoundOutput.instance = previous);
      String? picked;
      await tester.pumpWidget(
        beuiTestApp(
          BeuiTabs<String>(
            sound: true,
            defaultValue: 'all',
            onChanged: (value) => picked = value,
            tabs: _tabs,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open'));
      await tester.pump();
      expect(fake.plays, [BeuiSounds.select.name]);

      // Picking the tab that is already selected is not a change.
      await tester.tap(find.text('Open'));
      await tester.pump();
      expect(fake.plays, hasLength(1));

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(fake.plays, hasLength(2));
      expect(picked, 'closed');
    });

    testWidgets('is off by default', (tester) async {
      final fake = _FakeOutput();
      final previous = BeuiSoundOutput.instance;
      BeuiSoundOutput.instance = fake;
      addTearDown(() => BeuiSoundOutput.instance = previous);
      await tester.pumpWidget(
        beuiTestApp(BeuiTabs<String>(defaultValue: 'all', tabs: _tabs)),
      );
      await tester.tap(find.text('Closed'));
      await tester.pump();
      expect(fake.plays, isEmpty);
    });
  });

  testWidgets('selectedLabelStyle recolours only the selected label', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        BeuiTabs<String>(
          variant: BeuiTabsVariant.underline,
          defaultValue: 'all',
          tabs: const [
            BeuiTab(
              value: 'all',
              label: Text('All'),
              selectedLabelStyle: TextStyle(color: Color(0xFFFF0000)),
            ),
            BeuiTab(
              value: 'open',
              label: Text('Open'),
              selectedLabelStyle: TextStyle(color: Color(0xFF00FF00)),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(_style(tester, 'All').color, const Color(0xFFFF0000));
    expect(_style(tester, 'Open').color, colors.mutedForeground);

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(_style(tester, 'Open').color, const Color(0xFF00FF00));
    expect(_style(tester, 'All').color, colors.mutedForeground);
  });

  testWidgets('segment list and its indicator are fully round', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        BeuiTabs<String>(
          variant: BeuiTabsVariant.segment,
          defaultValue: 'all',
          tabs: _tabs,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final list = tester.widget<DecoratedBox>(
      find.byWidgetPredicate(
        (w) =>
            w is DecoratedBox &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).color == colors.card,
      ),
    );
    final listRadius =
        (list.decoration as BoxDecoration).borderRadius! as BorderRadius;
    expect(listRadius.topLeft.x, 9999);

    final indicator = tester.widget<Container>(
      find.byKey(beuiTabsIndicatorKey),
    );
    final height = tester.getSize(find.byKey(beuiTabsIndicatorKey)).height;
    final indicatorRadius =
        (indicator.decoration! as BoxDecoration).borderRadius! as BorderRadius;
    expect(indicatorRadius.topLeft.x, height / 2);
  });

  testWidgets('hover still lights a tab after a touch', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        BeuiTabs<String>(defaultValue: 'all', tabs: _tabs),
        alignment: Alignment.topLeft,
      ),
    );
    await tester.pumpAndSettle();

    final touch = await tester.createGesture(kind: PointerDeviceKind.touch);
    await touch.addPointer(location: Offset.zero);
    await touch.down(tester.getCenter(find.text('Open')));
    await touch.up();
    await tester.pumpAndSettle();

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.text('Closed')));
    await tester.pumpAndSettle();
    expect(_style(tester, 'Closed').color, colors.foreground);

    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(_style(tester, 'Closed').color, colors.mutedForeground);
  });

  testWidgets(
    'a clipped tab is scrolled into view by its button and by focus',
    (tester) async {
      await tester.pumpWidget(
        beuiTestApp(BeuiTabs<String>(tabs: _overflowing), width: 220),
      );
      await tester.pumpAndSettle();
      ScrollPosition position() =>
          Scrollable.of(tester.element(find.text('Overview'))).position;
      expect(position().pixels, 0);

      await tester.tap(find.byTooltip('Scroll tabs right'));
      await tester.pumpAndSettle();
      expect(position().pixels, greaterThan(0));

      await tester.tap(find.byTooltip('Scroll tabs left'));
      await tester.pumpAndSettle();
      expect(position().pixels, 0);

      // Focus the first tab, then jump to the last: the list must follow focus.
      await tester.tap(find.text('Overview'));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await tester.pumpAndSettle();
      expect(position().pixels, greaterThan(0));
      expect(
        Focus.of(tester.element(find.text('Settings'))).hasPrimaryFocus,
        isTrue,
      );
    },
  );

  testWidgets(
    'a controlled value going back to null resets to the default tab',
    (tester) async {
      late StateSetter rebuild;
      String? value = 'closed';
      await tester.pumpWidget(
        beuiTestApp(
          StatefulBuilder(
            builder: (context, setState) {
              rebuild = setState;
              return BeuiTabs<String>(
                defaultValue: 'all',
                value: value,
                tabs: _tabs,
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(_style(tester, 'Closed').color, colors.primaryForeground);

      rebuild(() => value = null);
      await tester.pumpAndSettle();
      expect(_style(tester, 'All').color, colors.primaryForeground);
      expect(_style(tester, 'Closed').color, colors.mutedForeground);
    },
  );

  testWidgets('tabs hug their labels and show from the first frame', (
    tester,
  ) async {
    for (final variant in BeuiTabsVariant.values) {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        beuiTestApp(
          SizedBox(
            height: 400,
            child: Align(
              alignment: Alignment.topLeft,
              child: BeuiTabs(variant: variant, tabs: _tabs),
            ),
          ),
          width: 400,
        ),
      );
      final first = tester
          .getSize(find.byWidgetPredicate((w) => w is BeuiTabs))
          .height;
      expect(first, lessThan(60));
      for (final fade in tester.widgetList<Opacity>(
        find.ancestor(
          of: find.byWidget(_tabs.first.label),
          matching: find.byType(Opacity),
        ),
      )) {
        expect(fade.opacity, 1);
      }
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byWidgetPredicate((w) => w is BeuiTabs)).height,
        first,
      );
    }
  });
}
