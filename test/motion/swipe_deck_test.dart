import 'package:beui/src/motion/swipe_deck.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

class _Item implements BeuiSwipeDeckItem {
  const _Item(this.id, this.label);

  @override
  final String id;

  @override
  final String label;
}

const _items = [
  _Item('lake', 'Lake Cabin'),
  _Item('loft', 'Studio Loft'),
  _Item('house', 'Concrete House'),
];

/// Pumps in 16ms steps, the way a real frame clock does.
Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

bool _spoken(String text) => find.bySemanticsLabel(text).evaluate().isNotEmpty;

Widget _deck({
  List<_Item> items = _items,
  List<BeuiSwipeDecision>? value,
  List<BeuiSwipeDecision> defaultValue = const [],
  ValueChanged<List<BeuiSwipeDecision>>? onValueChanged,
  void Function(_Item, BeuiSwipeDirection)? onSwipe,
  void Function(_Item, BeuiSwipeDirection)? onUndo,
  double threshold = 110,
  Map<String, String>? labels,
  bool sound = false,
}) {
  return BeuiSwipeDeck<_Item>(
    items: items,
    value: value,
    defaultValue: defaultValue,
    onValueChanged: onValueChanged,
    onSwipe: onSwipe,
    onUndo: onUndo,
    threshold: threshold,
    labels: labels,
    sound: sound,
    cardBuilder: (context, item) =>
        Center(child: Text(item.label, style: const TextStyle(fontSize: 18))),
  );
}

void main() {
  testWidgets('a button swipes the top card and the result is spoken', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final swiped = <String>[];
    await tester.pumpWidget(
      beuiTestApp(
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 300),
          child: _deck(
            onSwipe: (item, direction) =>
                swiped.add('${item.id} ${direction.name}'),
          ),
        ),
      ),
    );
    await _run(tester, 400);
    expect(_spoken('Card 1 of 3'), isTrue);
    await tester.tap(find.bySemanticsLabel('Like'));
    await _run(tester, 2400);
    expect(swiped, ['lake right']);
    expect(_spoken('Liked Lake Cabin'), isTrue);
    expect(_spoken('Card 2 of 3'), isTrue);
    expect(_spoken('Lake Cabin'), isFalse, reason: 'the card has left');
    handle.dispose();
  });

  testWidgets(
    'keyboard alone: Tab to Pass, press Enter, and the value is left',
    (tester) async {
      final handle = tester.ensureSemantics();
      final values = <List<BeuiSwipeDecision>>[];
      await tester.pumpWidget(
        beuiTestApp(
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 300),
            child: _deck(onValueChanged: values.add),
          ),
        ),
      );
      await _run(tester, 400);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await _run(tester, 100);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _run(tester, 2400);
      expect(values.last, const [
        BeuiSwipeDecision(id: 'lake', direction: BeuiSwipeDirection.left),
      ]);
      expect(_spoken('Passed on Lake Cabin'), isTrue);
      handle.dispose();
    },
  );

  testWidgets('a sideways drag past the threshold swipes right', (
    tester,
  ) async {
    final swiped = <BeuiSwipeDirection>[];
    await tester.pumpWidget(
      beuiTestApp(
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 300),
          child: _deck(onSwipe: (_, direction) => swiped.add(direction)),
        ),
      ),
    );
    await _run(tester, 400);
    await tester.drag(find.text('Lake Cabin'), const Offset(150, 0));
    await _run(tester, 2400);
    expect(swiped, [BeuiSwipeDirection.right]);
  });

  testWidgets('a short drag springs back without a swipe', (tester) async {
    final swiped = <BeuiSwipeDirection>[];
    await tester.pumpWidget(
      beuiTestApp(
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 300),
          child: _deck(onSwipe: (_, direction) => swiped.add(direction)),
        ),
      ),
    );
    await _run(tester, 400);
    await tester.drag(find.text('Lake Cabin'), const Offset(-60, 0));
    await _run(tester, 1200);
    expect(swiped, isEmpty);
    expect(find.text('Lake Cabin'), findsOneWidget);
  });

  testWidgets('a fast flick swipes even when it is short', (tester) async {
    final swiped = <BeuiSwipeDirection>[];
    await tester.pumpWidget(
      beuiTestApp(
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 300),
          child: _deck(onSwipe: (_, direction) => swiped.add(direction)),
        ),
      ),
    );
    await _run(tester, 400);
    await tester.fling(find.text('Lake Cabin'), const Offset(-60, 0), 1500);
    await _run(tester, 2400);
    expect(swiped, [BeuiSwipeDirection.left]);
  });

  testWidgets(
    'in a list, a sideways drag swipes the card and a vertical drag scrolls the page',
    (tester) async {
      final controller = ScrollController();
      final swiped = <BeuiSwipeDirection>[];
      await tester.pumpWidget(
        beuiTestApp(
          SizedBox(
            width: 300,
            height: 500,
            child: ListView(
              controller: controller,
              children: [
                const SizedBox(height: 80),
                SizedBox(
                  height: 420,
                  child: _deck(
                    onSwipe: (_, direction) => swiped.add(direction),
                  ),
                ),
                const SizedBox(height: 900),
              ],
            ),
          ),
        ),
      );
      await _run(tester, 400);

      await tester.drag(find.text('Lake Cabin'), const Offset(0, -120));
      await _run(tester, 800);
      expect(swiped, isEmpty, reason: 'a vertical drag belongs to the page');
      expect(controller.offset, greaterThan(0));

      final before = controller.offset;
      await tester.drag(find.text('Lake Cabin'), const Offset(-150, 0));
      await _run(tester, 2400);
      expect(swiped, [BeuiSwipeDirection.left]);
      expect(
        controller.offset,
        before,
        reason: 'a sideways drag leaves the page still',
      );
      controller.dispose();
    },
  );

  testWidgets('undo brings the card back and says so', (tester) async {
    final handle = tester.ensureSemantics();
    final undone = <BeuiSwipeDirection>[];
    await tester.pumpWidget(
      beuiTestApp(
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 300),
          child: _deck(onUndo: (_, direction) => undone.add(direction)),
        ),
      ),
    );
    await _run(tester, 400);
    await tester.tap(find.bySemanticsLabel('Like'));
    await _run(tester, 2400);
    expect(_spoken('Card 2 of 3'), isTrue);
    await tester.tap(find.bySemanticsLabel('Undo'));
    await _run(tester, 2400);
    expect(undone, [BeuiSwipeDirection.right]);
    expect(_spoken('Brought back Lake Cabin'), isTrue);
    expect(_spoken('Card 1 of 3'), isTrue);
    handle.dispose();
  });

  testWidgets('controlled: the buttons report, and the parent decides', (
    tester,
  ) async {
    final requests = <List<BeuiSwipeDecision>>[];
    await tester.pumpWidget(
      beuiTestApp(
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 300),
          child: _deck(value: const [], onValueChanged: requests.add),
        ),
      ),
    );
    await _run(tester, 400);
    await tester.tap(find.bySemanticsLabel('Like'));
    await _run(tester, 2400);
    expect(requests, hasLength(1));
    expect(find.text('Lake Cabin'), findsOneWidget);
  });

  testWidgets(
    'once every card is swiped, the empty message shows and the buttons stop',
    (tester) async {
      final handle = tester.ensureSemantics();
      final swiped = <BeuiSwipeDirection>[];
      await tester.pumpWidget(
        beuiTestApp(
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 300),
            child: _deck(
              defaultValue: const [
                BeuiSwipeDecision(
                  id: 'lake',
                  direction: BeuiSwipeDirection.left,
                ),
                BeuiSwipeDecision(
                  id: 'loft',
                  direction: BeuiSwipeDirection.right,
                ),
                BeuiSwipeDecision(
                  id: 'house',
                  direction: BeuiSwipeDirection.right,
                ),
              ],
              onSwipe: (_, direction) => swiped.add(direction),
            ),
          ),
        ),
      );
      await _run(tester, 400);
      expect(find.text('No more cards'), findsOneWidget);
      expect(_spoken('No more cards'), isTrue);
      await tester.tap(find.bySemanticsLabel('Like'), warnIfMissed: false);
      await _run(tester, 400);
      expect(swiped, isEmpty);
      handle.dispose();
    },
  );

  testWidgets(
    'hugs its content at 240px in a loose parent and never exceeds it',
    (tester) async {
      Future<double> widthIn(double maxWidth) async {
        await tester.pumpWidget(
          beuiTestApp(
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: _deck(),
            ),
          ),
        );
        await _run(tester, 100);
        return tester.getSize(find.byType(BeuiSwipeDeck<_Item>)).width;
      }

      expect(await widthIn(300), 240);
      expect(await widthIn(180), 180);
    },
  );

  testWidgets('reduced motion swipes in place, with no fling', (tester) async {
    final swiped = <BeuiSwipeDirection>[];
    await tester.pumpWidget(
      beuiTestApp(
        reduce: true,
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 300),
          child: _deck(onSwipe: (_, direction) => swiped.add(direction)),
        ),
      ),
    );
    await _run(tester, 100);
    await tester.drag(find.text('Lake Cabin'), const Offset(150, 0));
    await _run(tester, 400);
    expect(swiped, [BeuiSwipeDirection.right]);
    expect(find.text('Studio Loft'), findsOneWidget);
  });

  testWidgets('disposing mid swipe is clean', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 300),
          child: _deck(),
        ),
      ),
    );
    await _run(tester, 400);
    await tester.drag(find.text('Lake Cabin'), const Offset(150, 0));
    await _run(tester, 200);
    await tester.pumpWidget(const SizedBox());
    await _run(tester, 600);
    expect(tester.takeException(), isNull);
  });

  testWidgets('changing every prop mid swipe is safe', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 300),
          child: _deck(),
        ),
      ),
    );
    await _run(tester, 400);
    await tester.tap(find.bySemanticsLabel('Like'));
    await _run(tester, 200);
    await tester.pumpWidget(
      beuiTestApp(
        _deck(
          items: const [_Item('one', 'One'), _Item('two', 'Two')],
          threshold: 60,
          labels: const {'right': 'Love'},
        ),
      ),
    );
    await _run(tester, 400);
    await tester.pumpWidget(
      beuiTestApp(reduce: true, _deck(items: const [], threshold: 200)),
    );
    await _run(tester, 600);
    expect(tester.takeException(), isNull);
  });

  testWidgets('builds at 360px, right to left, text scale 2 and dark', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        dark: true,
        Directionality(
          textDirection: TextDirection.rtl,
          child: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 780),
              textScaler: TextScaler.linear(2),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 300),
              child: _deck(),
            ),
          ),
        ),
      ),
    );
    await _run(tester, 400);
    expect(tester.takeException(), isNull);
    expect(find.text('Lake Cabin'), findsOneWidget);
  });

  testWidgets('labels override the strings the deck speaks', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 300),
          child: _deck(
            labels: const {'right': 'Love', 'swipedRight': 'Loved {label}'},
          ),
        ),
      ),
    );
    await _run(tester, 400);
    await tester.tap(find.bySemanticsLabel('Love'));
    await _run(tester, 2400);
    expect(_spoken('Loved Lake Cabin'), isTrue);
    handle.dispose();
  });
}
