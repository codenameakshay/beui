import 'package:beui/beui.dart';
import 'package:beui/src/motion/_focus_ring.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

BeuiNotificationStackItem _note(String id, {String? time}) =>
    BeuiNotificationStackItem(
      id: id,
      title: 'Note $id',
      description: 'Body $id',
      trailing: time == null ? null : Text(time),
    );

void main() {
  testWidgets('qr code: a press mid-run turns back from where it is', (
    tester,
  ) async {
    final settled = <bool>[];
    Widget code(bool shown) => beuiTestApp(
      BeuiQrCode(value: 'beui', shown: shown, onSettled: settled.add),
    );
    await tester.pumpWidget(code(false));
    await tester.pumpWidget(code(true));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pumpWidget(code(false));
    // 640ms in, the way back takes about 550ms.
    for (var i = 0; i < 22; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(settled, isEmpty);
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(settled, [false]);
  });

  testWidgets('qr code: shrinks whole in a narrow parent', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        const SizedBox(
          width: 200,
          child: BeuiQrCode(value: 'https://beui.dev', shown: true),
        ),
      ),
    );
    final canvas = find.descendant(
      of: find.byType(BeuiQrCode),
      matching: find.byType(CustomPaint),
    );
    expect(tester.getSize(canvas.first), const Size.square(296));
    expect(tester.getRect(canvas.first).width, moreOrLessEquals(200));
    expect(tester.getSize(find.byType(BeuiQrCode)), const Size.square(200));
  });

  testWidgets('preview rail: a touch outside puts the preview away', (
    tester,
  ) async {
    var below = 0;
    await tester.pumpWidget(
      beuiTestApp(
        SizedBox(
          width: 500,
          height: 300,
          child: Column(
            children: [
              const Expanded(
                child: BeuiPreviewRail(
                  items: [
                    BeuiPreviewRailItem(id: 'a', label: 'Alpha'),
                    BeuiPreviewRailItem(id: 'b', label: 'Beta'),
                  ],
                ),
              ),
              TextButton(onPressed: () => below++, child: const Text('Below')),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('tick-b')));
    await tester.pumpAndSettle();
    double opacity() => tester
        .widget<AnimatedOpacity>(
          find.ancestor(
            of: find.text('Beta'),
            matching: find.byType(AnimatedOpacity),
          ),
        )
        .opacity;
    expect(opacity(), 1);
    await tester.tap(find.text('Below'));
    await tester.pumpAndSettle();
    expect(opacity(), 0);
    expect(below, 1);
  });

  testWidgets('notification stack: new content never tears the deck down', (
    tester,
  ) async {
    var open = false;
    var ticks = 0;
    late StateSetter update;
    await tester.pumpWidget(
      beuiTestApp(
        StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return BeuiNotificationStack(
              expanded: open,
              items: [
                _note('a', time: '${ticks}m'),
                _note('b', time: '${ticks}m'),
              ],
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    update(() {
      open = true;
      ticks++;
    });
    await tester.pump();
    expect(find.byType(AnimatedPositioned), findsNWidgets(2));
    await tester.pump(const Duration(milliseconds: 80));
    double top() =>
        tester.getTopLeft(find.byKey(const ValueKey<String>('b'))).dy;
    final mid = top();
    await tester.pumpAndSettle();
    // It was still on its way: the fan-out played instead of jumping.
    expect(mid, isNot(moreOrLessEquals(top(), epsilon: 1)));
  });

  testWidgets('notification stack: emptied while focused, it comes back shut', (
    tester,
  ) async {
    Widget stack(List<BeuiNotificationStackItem> items) =>
        beuiTestApp(BeuiNotificationStack(items: items));
    await tester.pumpWidget(stack([_note('a'), _note('b')]));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(find.text('View all'), findsOneWidget);
    await tester.pumpWidget(stack(const []));
    await tester.pumpAndSettle();
    await tester.pumpWidget(stack([_note('c'), _note('d')]));
    await tester.pumpAndSettle();
    expect(find.text('Notifications'), findsOneWidget);
    // The pointer alone opens and closes it.
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.text('Notifications')));
    await tester.pumpAndSettle();
    expect(find.text('View all'), findsOneWidget);
    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(find.text('Notifications'), findsOneWidget);
  });

  group('expandable action bar', () {
    Widget bar(List<String> done, {double? width, bool? expanded}) =>
        beuiTestApp(
          width: width,
          BeuiExpandableActionBar(
            expanded: expanded,
            items: [
              for (final id in ['copy', 'share', 'archive', 'delete'])
                BeuiExpandableActionBarItem(
                  id: id,
                  label: 'Action $id',
                  icon: LucideIcons.star,
                  onPressed: () => done.add(id),
                ),
            ],
          ),
        );

    testWidgets('a tap elsewhere closes what a tap opened', (tester) async {
      final done = <String>[];
      await tester.pumpWidget(bar(done));
      final shut = tester.getSize(find.byType(BeuiExpandableActionBar)).width;
      await tester.tap(find.byIcon(LucideIcons.star).at(1));
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byType(BeuiExpandableActionBar)).width,
        greaterThan(shut + 60),
      );
      await tester.tapAt(const Offset(10, 10));
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byType(BeuiExpandableActionBar)).width,
        moreOrLessEquals(shut, epsilon: 2),
      );
      expect(done, isEmpty);
    });

    testWidgets('Tab reaches the actions and Enter runs one', (tester) async {
      final done = <String>[];
      await tester.pumpWidget(bar(done));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(find.text('Action copy'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(done, ['share']);
      await tester.pumpAndSettle();
    });

    testWidgets('labels that do not fit scroll inside the bar', (tester) async {
      await tester.pumpWidget(bar([], width: 240, expanded: true));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byType(BeuiExpandableActionBar)).width,
        lessThanOrEqualTo(240),
      );
    });
  });

  testWidgets('split flap: settles once, not again on a rebuild', (
    tester,
  ) async {
    var settled = 0;
    Widget board() => beuiTestApp(
      BeuiSplitFlap(
        value: 'AB',
        initialValue: 'CD',
        onSettled: () => settled++,
      ),
    );
    await tester.pumpWidget(board());
    await tester.pumpAndSettle();
    expect(settled, 1);
    await tester.pumpWidget(board());
    await tester.pumpAndSettle();
    expect(settled, 1);
  });

  group('numbers read left to right in a right-to-left app', () {
    Widget rtl(Widget child) => beuiTestApp(
      Directionality(textDirection: TextDirection.rtl, child: child),
    );

    testWidgets('digit swap', (tester) async {
      await tester.pumpWidget(rtl(const BeuiDigitSwap(value: '12')));
      await tester.pumpAndSettle();
      expect(
        tester.getCenter(find.text('1')).dx,
        lessThan(tester.getCenter(find.text('2')).dx),
      );
    });

    testWidgets('number ticker', (tester) async {
      await tester.pumpWidget(
        rtl(const BeuiNumberTicker(value: 1, prefix: r'$', suffix: '%')),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getCenter(find.text(r'$')).dx,
        lessThan(tester.getCenter(find.text('%')).dx),
      );
    });

    testWidgets('text morph keeps a Latin word in order', (tester) async {
      await tester.pumpWidget(rtl(const BeuiTextMorph('Go')));
      await tester.pumpAndSettle();
      expect(
        tester.getCenter(find.text('G')).dx,
        lessThan(tester.getCenter(find.text('o')).dx),
      );
    });
  });

  testWidgets('number ticker: a blurred roll starts from the last digit', (
    tester,
  ) async {
    Widget ticker(int value) =>
        beuiTestApp(BeuiNumberTicker(value: value, blur: true));
    await tester.pumpWidget(ticker(8));
    await tester.pumpAndSettle();
    double top() => tester.getCenter(find.text('8').last).dy;
    final rest = top();
    await tester.pumpWidget(ticker(9));
    await tester.pump(const Duration(milliseconds: 16));
    // One digit away at most. From 0 it would be eight.
    expect((top() - rest).abs(), lessThan(20));
    await tester.pumpAndSettle();
  });

  testWidgets('bookshelf: a held arrow keeps browsing the shelf', (
    tester,
  ) async {
    final opened = <String?>[];
    await tester.pumpWidget(
      beuiTestApp(
        BeuiBookshelf(
          defaultValue: '0',
          onValueChange: opened.add,
          books: [
            for (var i = 0; i < 5; i++)
              BeuiBookshelfBook(id: '$i', title: 'Book $i', color: Colors.red),
          ],
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(opened, ['1', '2', '3']);
  });

  testWidgets('swipeable list: a refused swipe goes back', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        width: 320,
        BeuiSwipeableList(
          value: null,
          onValueChange: (_) {},
          items: const [
            BeuiSwipeableListItem(
              id: 'a',
              title: 'Row',
              rightActions: [
                BeuiSwipeAction(
                  id: 'x',
                  label: 'Archive',
                  icon: LucideIcons.star,
                ),
                BeuiSwipeAction(
                  id: 'y',
                  label: 'Delete',
                  icon: LucideIcons.star,
                ),
              ],
            ),
          ],
        ),
      ),
    );
    final rest = tester.getTopLeft(find.text('Row'));
    await tester.drag(find.text('Row'), const Offset(-120, 0));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('Row')).dx,
      moreOrLessEquals(rest.dx, epsilon: 0.5),
    );
  });

  testWidgets('swipe deck: touching a card on its way back keeps it', (
    tester,
  ) async {
    final swipes = <String>[];
    await tester.pumpWidget(
      beuiTestApp(
        BeuiSwipeDeck<_Card>(
          items: const [_Card('a'), _Card('b')],
          defaultValue: const [
            BeuiSwipeDecision(id: 'a', direction: BeuiSwipeDirection.right),
          ],
          onSwipe: (item, _) => swipes.add(item.id),
          cardBuilder: (context, item) => Center(child: Text(item.label)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(LucideIcons.rotate_ccw));
    await tester.pump();
    await tester.pump();
    final home = tester.getCenter(find.byType(BeuiSwipeDeck<_Card>)).dx;
    var card = tester.getCenter(find.text('Card a'));
    while (card.dx - home > 190) {
      await tester.pump(const Duration(milliseconds: 8));
      card = tester.getCenter(find.text('Card a'));
    }
    expect(card.dx - home, greaterThan(115), reason: 'still far out');
    // Its near edge is back over the deck already.
    await tester.tapAt(Offset(home + 110, card.dy));
    await tester.pumpAndSettle();
    expect(swipes, isEmpty);
  });

  testWidgets('before and after: a new value outlives the hint', (
    tester,
  ) async {
    Widget slider(double value) => beuiTestApp(
      width: 300,
      BeuiBeforeAfterSlider(
        value: value,
        before: const ColoredBox(color: Colors.red),
        after: const ColoredBox(color: Colors.blue),
      ),
    );
    double handle() => tester
        .getCenter(
          find.descendant(
            of: find.byType(BeuiBeforeAfterSlider),
            matching: find.byType(ScaleTransition),
          ),
        )
        .dx;
    await tester.pumpWidget(slider(50));
    await tester.pump(const Duration(milliseconds: 16));
    final middle = handle();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpWidget(slider(80));
    for (var i = 0; i < 150; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(handle() - middle, moreOrLessEquals(90, epsilon: 1));
  });

  testWidgets('masonry: a feed that shrinks under the scroll loads safely', (
    tester,
  ) async {
    var count = 40;
    var loads = 0;
    late StateSetter update;
    await tester.pumpWidget(
      beuiTestApp(
        width: 300,
        SizedBox(
          height: 300,
          child: StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return BeuiInfiniteMasonry<int>(
                items: List.generate(count, (i) => i),
                getItemKey: (item, _) => item,
                estimateSize: (_, _) => 80,
                renderItem: (item, _) =>
                    SizedBox(height: 80, child: Text('$item')),
                hasMore: loads == 0,
                onLoadMore: () => setState(() => loads++),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    position.jumpTo(position.maxScrollExtent * 0.6);
    await tester.pumpAndSettle();
    expect(loads, 0);
    // Still coasting as the content under it goes: the scroll ends mid-layout.
    await tester.fling(
      find.byType(Scrollable).first,
      const Offset(0, -60),
      900,
    );
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
    update(() => count = 6);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(loads, 1);
  });

  testWidgets('expandable chip: the action is one named button', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    var acted = 0;
    await tester.pumpWidget(
      beuiTestApp(
        BeuiExpandableChip(
          label: const Text('Filters'),
          defaultExpanded: true,
          actionLabel: 'Clear filters',
          actionIcon: const Icon(LucideIcons.x),
          onAction: () => acted++,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final node = tester.getSemantics(find.bySemanticsLabel('Clear filters'));
    expect(node, isSemantics(isButton: true, hasTapAction: true));
    tester.semantics.tap(find.semantics.byLabel('Clear filters'));
    await tester.pumpAndSettle();
    expect(acted, 1);
    handle.dispose();
  });

  testWidgets('pull to refresh: letting go does not hide a running refresh', (
    tester,
  ) async {
    Widget page(bool refreshing) => beuiTestApp(
      SizedBox(
        width: 300,
        height: 400,
        child: BeuiPullToRefresh(
          refreshing: refreshing,
          onRefresh: () {},
          child: const SizedBox(height: 900, child: Text('Top')),
        ),
      ),
    );
    await tester.pumpWidget(page(false));
    final finger = await tester.startGesture(
      tester.getCenter(find.byType(BeuiPullToRefresh)),
    );
    await finger.moveBy(const Offset(0, 60));
    await tester.pump();
    await tester.pumpWidget(page(true));
    await tester.pump(const Duration(milliseconds: 100));
    await finger.up();
    await pumpFrames(tester, 60);
    expect(find.text('Refreshing'), findsOneWidget);
    await tester.pumpWidget(page(false));
    await tester.pumpAndSettle();
  });

  testWidgets('knockout wheel: a tap off the marks lets a pinned one go', (
    tester,
  ) async {
    BeuiMatch match(String id) => BeuiMatch(
      id: id,
      date: '',
      status: BeuiMatchStatus.finished,
      home: BeuiMatchSide(
        team: BeuiTeam(name: 'H$id', code: 'aa'),
        score: 1,
      ),
      away: BeuiMatchSide(
        team: BeuiTeam(name: 'A$id', code: 'bb'),
        score: 0,
      ),
      winner: BeuiMatchWinner.home,
    );
    await tester.pumpWidget(
      beuiTestApp(
        BeuiKnockoutWheel(
          rounds: [
            BeuiBracketRound(name: 'Semis', matches: [match('1'), match('2')]),
            BeuiBracketRound(name: 'Final', matches: [match('3')]),
          ],
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(find.bySemanticsLabel('A2')));
    await tester.pumpAndSettle();
    expect(find.text('A2'), findsOneWidget);
    final wheel = tester.getRect(find.byType(BeuiKnockoutWheel));
    await tester.tapAt(wheel.center + const Offset(60, 90));
    await tester.pumpAndSettle();
    expect(find.text('A2'), findsNothing);
  });

  testWidgets('dynamic island: a view keeps its state as it settles', (
    tester,
  ) async {
    _Counter.made = 0;
    Widget island(String? view) => beuiTestApp(
      BeuiDynamicIsland(
        view: view,
        compact: const Text('Idle'),
        views: const [BeuiDynamicIslandView(id: 'a', child: _Counter())],
      ),
    );
    await tester.pumpWidget(island(null));
    await tester.pumpWidget(island('a'));
    await tester.pumpAndSettle();
    expect(_Counter.made, 1);
    await tester.pumpWidget(island(null));
    await tester.pump(const Duration(milliseconds: 30));
    expect(_Counter.made, 1);
    await tester.pumpAndSettle();
  });

  testWidgets('dynamic island: fits content that grows by itself', (
    tester,
  ) async {
    final wide = ValueNotifier(false);
    addTearDown(wide.dispose);
    await tester.pumpWidget(
      beuiTestApp(
        BeuiDynamicIsland(
          view: 'a',
          views: [
            BeuiDynamicIslandView(
              id: 'a',
              child: ValueListenableBuilder(
                valueListenable: wide,
                builder: (_, grown, _) =>
                    SizedBox(width: grown ? 260 : 120, height: 40),
              ),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final before = tester.getSize(find.byType(BeuiDynamicIsland)).width;
    wide.value = true;
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byType(BeuiDynamicIsland)).width - before,
      moreOrLessEquals(140, epsilon: 1),
    );
  });

  for (final reduce in [false, true]) {
    testWidgets('carousel: an owner that echoes gets where it asked, '
        'reduced motion $reduce', (tester) async {
      var index = 0;
      late StateSetter update;
      await tester.pumpWidget(
        beuiTestApp(
          reduce: reduce,
          StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return BeuiCylinderCarousel(
                index: index,
                onIndexChange: (next) => setState(() => index = next),
                children: [
                  for (var i = 0; i < 9; i++) ColoredBox(color: Colors.red),
                ],
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      update(() => index = 3);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(index, 3);
    });
  }

  group('marquee', () {
    Widget marquee({
      TextDirection direction = TextDirection.ltr,
      Duration duration = const Duration(seconds: 10),
    }) => beuiTestApp(
      width: 300,
      Directionality(
        textDirection: direction,
        child: BeuiMarquee(
          duration: duration,
          fade: false,
          gap: 0,
          children: [
            for (final name in ['one', 'two'])
              SizedBox(width: 100, height: 20, child: Text(name)),
          ],
        ),
      ),
    );

    testWidgets('leaves no gap in a right-to-left app', (tester) async {
      await tester.pumpWidget(marquee(direction: TextDirection.rtl));
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));
      final frame = tester.getRect(find.byType(BeuiMarquee));
      final items = [
        for (final name in ['one', 'two'])
          for (final element in find.text(name).evaluate())
            tester.getRect(
              find.ancestor(
                of: find.byElementPredicate((e) => e == element),
                matching: find.byWidgetPredicate(
                  (w) => w is SizedBox && w.width == 100,
                ),
              ),
            ),
      ];
      for (var x = frame.left + 1; x < frame.right; x += 20) {
        expect(
          items.any((r) => r.left <= x && r.right >= x),
          isTrue,
          reason: 'nothing at $x',
        );
      }
    });

    testWidgets('reads each item once', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(marquee());
      await tester.pump();
      await tester.pump();
      expect(find.text('one').evaluate().length, greaterThan(1));
      expect(find.semantics.byLabel('one'), findsOne);
      handle.dispose();
    });

    testWidgets('a new duration takes hold at once', (tester) async {
      await tester.pumpWidget(marquee());
      await tester.pump();
      await tester.pump();
      await tester.pumpWidget(marquee(duration: const Duration(seconds: 1)));
      await tester.pump();
      double left() => tester.getTopLeft(find.text('one').first).dx;
      final start = left();
      await tester.pump(const Duration(milliseconds: 250));
      // 200px a second now, not 20.
      expect(start - left(), moreOrLessEquals(50, epsilon: 3));
    });
  });

  testWidgets('knockout bracket: a draw missing matches still lays out', (
    tester,
  ) async {
    BeuiMatch match(String id) => BeuiMatch(
      id: id,
      date: '',
      status: BeuiMatchStatus.upcoming,
      home: const BeuiMatchSide(),
      away: const BeuiMatchSide(),
    );
    await tester.pumpWidget(
      beuiTestApp(
        SingleChildScrollView(
          child: BeuiKnockoutBracket(
            rounds: [
              BeuiBracketRound(
                name: 'Round',
                matches: [match('1'), match('2'), match('3')],
              ),
              BeuiBracketRound(
                name: 'Round',
                matches: [match('4'), match('5')],
              ),
              const BeuiBracketRound(name: 'Final', matches: []),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('not found: a new code replaces the old one', (tester) async {
    Widget page(String code) => beuiTestApp(
      SingleChildScrollView(child: BeuiNotFoundGlitch(code: code)),
    );
    await tester.pumpWidget(page('404'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(page('500'));
    await tester.pumpAndSettle();
    expect(find.text('404'), findsNothing);
    expect(find.text('500'), findsWidgets);
  });

  testWidgets('not found: the stacked card holds text at twice the size', (
    tester,
  ) async {
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(800, 600),
          textScaler: TextScaler.linear(2),
        ),
        child: beuiTestApp(
          const SingleChildScrollView(child: BeuiNotFoundStacked()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('scroll reveal: shows without a scrollable, and keeps state', (
    tester,
  ) async {
    _Counter.made = 0;
    await tester.pumpWidget(
      beuiTestApp(const BeuiScrollReveal(child: _Counter())),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<Opacity>(find.byType(Opacity)).opacity, 1);
    expect(_Counter.made, 1);
  });

  testWidgets('slide button: caught on its way back, the thumb stays put', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(const BeuiSlideActionButton(child: Text('Slide'))),
    );
    final thumb = find.byKey(const ValueKey('beui-slide-action-thumb'));
    final first = await tester.startGesture(tester.getCenter(thumb));
    await first.moveBy(const Offset(30, 0));
    await first.moveBy(const Offset(100, 0));
    await tester.pump();
    await first.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    final caught = tester.getCenter(thumb);
    final second = await tester.startGesture(caught);
    await second.moveBy(const Offset(19, 0));
    await tester.pump();
    expect(tester.getCenter(thumb).dx, greaterThan(caught.dx - 25));
    await second.up();
    await tester.pumpAndSettle();
  });

  testWidgets('dock: magnifies the item under the pointer right to left', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        Directionality(
          textDirection: TextDirection.rtl,
          child: BeuiDock(
            magnify: true,
            items: [
              for (final icon in [
                LucideIcons.house,
                LucideIcons.mail,
                LucideIcons.calendar,
                LucideIcons.star,
                LucideIcons.heart,
              ])
                BeuiDockItem(icon: icon, onTap: () {}),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.byIcon(LucideIcons.house)));
    await tester.pumpAndSettle();
    double scale(IconData icon) => tester
        .widget<Transform>(
          find
              .ancestor(of: find.byIcon(icon), matching: find.byType(Transform))
              .first,
        )
        .transform
        .storage[0];
    expect(scale(LucideIcons.house), greaterThan(1.4));
    expect(scale(LucideIcons.heart), moreOrLessEquals(1, epsilon: 0.01));
  });

  testWidgets('loader: a new speed takes hold', (tester) async {
    Widget loader(double speed) => beuiTestApp(
      BeuiLoader(variant: BeuiLoaderVariant.percent, speed: speed),
    );
    await tester.pumpWidget(loader(1000));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('0%'), findsOneWidget);
    await tester.pumpWidget(loader(1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('0%'), findsNothing);
  });

  testWidgets('card: only an interactive card rings, and only for keys', (
    tester,
  ) async {
    Widget card(bool interactive) => beuiTestApp(
      BeuiCard(
        interactive: interactive,
        child: TextButton(onPressed: () {}, child: const Text('Go')),
      ),
    );
    bool ringed() =>
        tester.widget<BeuiFocusRing>(find.byType(BeuiFocusRing).first).focused;
    await tester.pumpWidget(card(false));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(ringed(), isFalse);
    await tester.pumpWidget(card(true));
    await tester.pumpAndSettle();
    expect(ringed(), isTrue);
    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();
    expect(ringed(), isFalse);
  });

  testWidgets('number ticker: a formatter may use any character', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(BeuiNumberTicker(value: 7, formatNumber: (v) => '🔥$v')),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('🔥'), findsOneWidget);
  });
}

class _Card implements BeuiSwipeDeckItem {
  const _Card(this.id);

  @override
  final String id;

  @override
  String get label => 'Card $id';
}

/// Counts how often its state is made.
class _Counter extends StatefulWidget {
  const _Counter();

  static int made = 0;

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  @override
  void initState() {
    super.initState();
    _Counter.made++;
  }

  @override
  Widget build(BuildContext context) => const SizedBox(width: 80, height: 40);
}
