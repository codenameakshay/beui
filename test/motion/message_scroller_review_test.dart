// Regressions found by reading back while an answer streams, with lazy rows,
// prepended history, a cleared conversation, the keyboard and a small window.
import 'package:beui/beui.dart';
import 'package:beui/src/motion/_transcript.dart';
import 'package:beui/src/motion/_viewport_follow.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

Widget _box(Widget child, {double width = 300, double height = 300}) =>
    beuiTestApp(SizedBox(width: width, height: height, child: child));

Widget _row(int id, {double height = 80}) => BeuiMessageScrollerAnchor(
  key: ValueKey('row-$id'),
  id: 'm$id',
  label: 'Message $id',
  child: SizedBox(height: height, child: Text('row $id')),
);

Widget _eager(
  List<int> ids, {
  double tail = 0,
  ValueChanged<int>? onUnread,
  ValueChanged<bool>? onFollow,
  BeuiMessageScrollerNavigation? navigation,
}) => BeuiMessageScroller(
  navigation: navigation,
  onUnreadCountChange: onUnread,
  onFollowChange: onFollow,
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final id in ids) _row(id),
      SizedBox(height: tail),
    ],
  ),
);

ScrollPosition _position(WidgetTester tester) => tester
    .stateList<ScrollableState>(find.byType(Scrollable))
    .firstWhere((s) => s.position.axis == Axis.vertical)
    .position;

BeuiMessageScrollerState _state(WidgetTester tester) =>
    tester.state(find.byType(BeuiMessageScroller));

double _below(WidgetTester tester) {
  final p = _position(tester);
  return p.maxScrollExtent - p.pixels;
}

void main() {
  testWidgets('a slow drag up leaves a fast stream', (tester) async {
    final ids = [for (var i = 0; i < 12; i++) i];
    await tester.pumpWidget(_box(_eager(ids)));
    await tester.pumpAndSettle();
    final drag = await tester.startGesture(
      tester.getCenter(find.byType(BeuiMessageScroller)),
    );
    for (var i = 1; i <= 30; i++) {
      await drag.moveBy(const Offset(0, 8));
      await tester.pumpWidget(_box(_eager(ids, tail: i * 4)));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await drag.up();
    await tester.pumpAndSettle();
    expect(_state(tester).isFollowing, isFalse);
    expect(_below(tester), greaterThan(200));
  });

  testWidgets('a nudge that stays at the end keeps following', (tester) async {
    final ids = [for (var i = 0; i < 12; i++) i];
    await tester.pumpWidget(_box(_eager(ids)));
    await tester.pumpAndSettle();
    final drag = await tester.startGesture(
      tester.getCenter(find.byType(BeuiMessageScroller)),
    );
    await drag.moveBy(const Offset(0, 25));
    await drag.moveBy(const Offset(0, 5));
    await tester.pumpWidget(_box(_eager(ids, tail: 10)));
    await tester.pump(const Duration(milliseconds: 400));
    await drag.up();
    await tester.pumpAndSettle();
    expect(_state(tester).isFollowing, isTrue);
    expect(_below(tester), closeTo(0, 0.5));
  });

  testWidgets('older history loaded above is not new', (tester) async {
    final counts = <int>[];
    await tester.pumpWidget(
      _box(_eager([for (var i = 20; i < 40; i++) i], onUnread: counts.add)),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(BeuiMessageScroller), const Offset(0, 400));
    await tester.pumpAndSettle();
    await tester.pumpWidget(
      _box(_eager([for (var i = 10; i < 40; i++) i], onUnread: counts.add)),
    );
    await tester.pumpAndSettle();
    expect(counts, isEmpty);
    await tester.pumpWidget(
      _box(_eager([for (var i = 10; i < 42; i++) i], onUnread: counts.add)),
    );
    await tester.pumpAndSettle();
    expect(_state(tester).unreadCount, 2);
  });

  testWidgets('the rail follows the order on screen, not of arrival', (
    tester,
  ) async {
    Widget at(List<int> ids) =>
        _box(_eager(ids, navigation: BeuiMessageScrollerNavigation.rail));
    await tester.pumpWidget(at([for (var i = 4; i < 10; i++) i]));
    await tester.pumpAndSettle();
    await tester.pumpWidget(at([for (var i = 0; i < 10; i++) i]));
    await tester.pumpAndSettle();
    await tester.tap(
      find.bySemanticsLabel('Go to conversation message 1 of 10'),
    );
    await tester.pumpAndSettle();
    expect(_state(tester).isFollowing, isFalse);
    expect(_position(tester).pixels, lessThan(1));
  });

  testWidgets('a cleared conversation follows again', (tester) async {
    await tester.pumpWidget(_box(_eager([for (var i = 0; i < 12; i++) i])));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(BeuiMessageScroller), const Offset(0, 400));
    await tester.pumpAndSettle();
    expect(
      find.byTooltip('Jump to latest').evaluate().isNotEmpty ||
          find.byIcon(LucideIcons.arrow_down).evaluate().isNotEmpty,
      isTrue,
    );
    await tester.pumpWidget(_box(_eager(const [0])));
    await tester.pumpAndSettle();
    expect(_state(tester).isFollowing, isTrue);
    expect(find.byIcon(LucideIcons.arrow_down), findsNothing);
  });

  testWidgets('the end stays in view when the viewport shrinks', (
    tester,
  ) async {
    final ids = [for (var i = 0; i < 12; i++) i];
    await tester.pumpWidget(_box(_eager(ids)));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_box(_eager(ids), height: 160));
    await tester.pumpAndSettle();
    expect(_below(tester), closeTo(0, 0.5));
  });

  group('lazy rows', () {
    Widget lazy(
      int count, {
      int first = 0,
      ValueChanged<int>? onUnread,
      double Function(int id)? height,
    }) => BeuiMessageScroller.builder(
      itemCount: count,
      onUnreadCountChange: onUnread,
      itemBuilder: (_, i) =>
          _row(first + i, height: height?.call(first + i) ?? 80),
    );

    testWidgets('open at the end, whatever the row heights', (tester) async {
      await tester.pumpWidget(
        _box(lazy(60, height: (id) => id < 30 ? 30 : 200)),
      );
      await tester.pumpAndSettle();
      expect(_below(tester), closeTo(0, 0.5));
      expect(find.text('row 59'), findsOneWidget);
    });

    testWidgets('a row that grows by itself is followed', (tester) async {
      final tall = ValueNotifier<double>(80);
      addTearDown(tall.dispose);
      await tester.pumpWidget(
        _box(
          BeuiMessageScroller.builder(
            itemCount: 20,
            itemBuilder: (_, i) => i < 19
                ? _row(i)
                : ValueListenableBuilder(
                    valueListenable: tall,
                    builder: (_, h, _) => _row(i, height: h),
                  ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      tall.value = 240;
      await tester.pumpAndSettle();
      expect(_below(tester), closeTo(0, 0.5));
    });

    testWidgets('reading back counts no old row as new', (tester) async {
      final counts = <int>[];
      await tester.pumpWidget(_box(lazy(60, onUnread: counts.add)));
      await tester.pumpAndSettle();
      for (var i = 0; i < 6; i++) {
        await tester.drag(
          find.byType(BeuiMessageScroller),
          Offset(0, i < 4 ? 250 : -250),
        );
        await tester.pumpAndSettle();
      }
      expect(counts, isEmpty);
      // Two new messages, then ten older ones above.
      await tester.pumpWidget(_box(lazy(62, onUnread: counts.add)));
      await tester.pumpAndSettle();
      expect(_state(tester).unreadCount, 2);
      await tester.pumpWidget(_box(lazy(72, first: -10, onUnread: counts.add)));
      await tester.pumpAndSettle();
      expect(_state(tester).unreadCount, 2);
    });
  });

  testWidgets('the focused transcript scrolls from the keyboard', (
    tester,
  ) async {
    await tester.pumpWidget(_box(_eager([for (var i = 0; i < 20; i++) i])));
    await tester.pumpAndSettle();
    final end = _position(tester).pixels;
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    Future<double> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
      return _position(tester).pixels;
    }

    expect(await press(LogicalKeyboardKey.arrowUp), lessThan(end));
    expect(await press(LogicalKeyboardKey.pageUp), lessThan(end - 200));
    expect(await press(LogicalKeyboardKey.home), 0);
    expect(_state(tester).isFollowing, isFalse);
    expect(await press(LogicalKeyboardKey.end), closeTo(end, 1));
    expect(_state(tester).isFollowing, isTrue);
  });

  testWidgets('a button inside the transcript does not ring the transcript', (
    tester,
  ) async {
    final inner = FocusNode();
    addTearDown(inner.dispose);
    await tester.pumpWidget(
      _box(
        BeuiMessageScroller(
          child: TextButton(
            focusNode: inner,
            onPressed: () {},
            child: const Text('Copy'),
          ),
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    final handle = tester.ensureSemantics();
    inner.requestFocus();
    await tester.pumpAndSettle();
    expect(
      find.semantics
          .byPredicate(
            (n) => n
                .getSemanticsData()
                .flagsCollection
                .isFocused
                .toString()
                .endsWith('isTrue'),
          )
          .evaluate()
          .map((n) => n.label),
      ['Copy'],
    );
    handle.dispose();
  });

  testWidgets('the jump button is one node with its name and action', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_box(_eager([for (var i = 0; i < 12; i++) i])));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(BeuiMessageScroller), const Offset(0, 400));
    await tester.pumpAndSettle();
    final data = find.semantics
        .byPredicate(
          (n) =>
              !n.isMergedIntoParent &&
              n.getSemanticsData().label == 'Jump to latest',
        )
        .evaluate()
        .single
        .getSemanticsData();
    expect(data.hasAction(SemanticsAction.tap), isTrue);
    expect(data.flagsCollection.isButton, isTrue);
    handle.dispose();
  });

  testWidgets('jumping by keyboard hands focus to the transcript', (
    tester,
  ) async {
    await tester.pumpWidget(_box(_eager([for (var i = 0; i < 12; i++) i])));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(BeuiMessageScroller), const Offset(0, 400));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byIcon(LucideIcons.arrow_down), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.home);
    await tester.pumpAndSettle();
    expect(_position(tester).pixels, 0);
  });

  group('live edge follower', () {
    Widget host(int lines, {bool streaming = true}) => _box(
      BeuiCodeBlock(
        code: [for (var i = 0; i < lines; i++) 'line $i'].join('\n'),
        status: streaming
            ? BeuiCodeBlockStatus.streaming
            : BeuiCodeBlockStatus.complete,
        maxHeight: 200,
      ),
      height: 400,
    );
    BeuiJumpToLatest pill(WidgetTester tester) =>
        tester.widget(find.byType(BeuiJumpToLatest));

    testWidgets('overlapping follows never read as the reader leaving', (
      tester,
    ) async {
      await tester.pumpWidget(host(30));
      await pumpFrames(tester, 20);
      for (var lines = 34; lines < 80; lines += 4) {
        await tester.pumpWidget(host(lines));
        await pumpFrames(tester, 5, frame: const Duration(milliseconds: 16));
        expect(pill(tester).visible, isFalse, reason: '$lines lines');
      }
    });

    testWidgets('a slow drag up leaves a fast stream', (tester) async {
      await tester.pumpWidget(host(40));
      await pumpFrames(tester, 20);
      final drag = await tester.startGesture(
        tester.getCenter(find.text('line 38', findRichText: true).first),
      );
      for (var i = 1; i <= 24; i++) {
        await drag.moveBy(const Offset(0, 6));
        await tester.pumpWidget(host(40 + i));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await drag.up();
      await pumpFrames(tester, 20);
      expect(pill(tester).visible, isTrue);
    });

    testWidgets('content that shrinks to fit takes the pill away', (
      tester,
    ) async {
      await tester.pumpWidget(host(40));
      await pumpFrames(tester, 20);
      await tester.drag(find.byType(BeuiCodeBlock), const Offset(0, 150));
      await pumpFrames(tester, 20);
      expect(pill(tester).visible, isTrue);
      await tester.pumpWidget(host(3));
      await pumpFrames(tester, 20);
      expect(pill(tester).visible, isFalse);
    });
  });

  group('stream announcer', () {
    testWidgets('a corrected tail does not repeat what was heard', (
      tester,
    ) async {
      final heard = <String>[];
      final announcer = BeuiStreamAnnouncer(onChunk: heard.add);
      addTearDown(announcer.dispose);
      announcer.update('First one. Secnd');
      await tester.pump(kBeuiAnnounceThrottle);
      announcer.update('First one. Second one. ');
      await tester.pump(kBeuiAnnounceThrottle);
      expect(heard, ['First one.', 'Second one.']);
    });

    testWidgets('full-width stops end a sentence too', (tester) async {
      final heard = <String>[];
      final announcer = BeuiStreamAnnouncer(onChunk: heard.add);
      addTearDown(announcer.dispose);
      announcer.update('你好。再');
      await tester.pump(kBeuiAnnounceThrottle);
      expect(heard, ['你好。']);
    });
  });
}
