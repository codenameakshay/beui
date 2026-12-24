import 'package:beui/beui.dart';
import 'package:beui/src/motion/_bubble_run_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

/// A row, or a group of rows, in the themed app at [width]. [textScale] and
/// [direction] are applied inside the app, where `MaterialApp` cannot reset
/// them.
Widget _wrap(
  Widget child, {
  bool reduce = false,
  double width = 400,
  double textScale = 1,
  TextDirection? direction,
}) {
  Widget inner = child;
  if (textScale != 1) {
    // Capture the child first, so the builder does not nest itself.
    final scaled = child;
    inner = Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: scaled,
      ),
    );
  }
  if (direction != null) {
    inner = Directionality(textDirection: direction, child: inner);
  }
  return beuiTestApp(inner, width: width, reduce: reduce);
}

/// A row with a bubble, the way a transcript builds one.
BeuiMessage _bubbleRow(
  BeuiMessageFrom from,
  String text, {
  BeuiMessages? labels,
  bool animateIn = false,
}) {
  return BeuiMessage(
    from: from,
    labels: labels,
    animateIn: animateIn,
    children: [
      const BeuiMessageAvatar(placeholder: true),
      BeuiMessageContent(
        children: [
          BeuiMessageBubble(child: BeuiMessageBubbleContent(child: Text(text))),
        ],
      ),
    ],
  );
}

/// The bubble surfaces in tree order: every decoration with a fill and a
/// corner radius.
List<BoxDecoration> _bubbleSurfaces(WidgetTester tester) => tester
    .widgetList<DecoratedBox>(find.byType(DecoratedBox))
    .map((b) => b.decoration)
    .whereType<BoxDecoration>()
    .where((d) => d.borderRadius != null && d.color != null)
    .toList();

void main() {
  group('BeuiMessage contract', () {
    testWidgets('labels name the row and the typing dots per instance', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _wrap(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _bubbleRow(
                BeuiMessageFrom.user,
                'hallo',
                labels: const {'user': 'Nutzernachricht'},
              ),
              const BeuiMessage(
                from: BeuiMessageFrom.assistant,
                labels: {'assistant': 'Antwort'},
                children: [BeuiMessageTyping(label: null)],
              ),
            ],
          ),
        ),
      );
      // The typing dots repeat forever, so the frames are pumped, not settled.
      await pumpFrames(tester, 10);

      expect(find.semantics.byLabel('Nutzernachricht'), findsOneWidget);
      expect(find.semantics.byLabel('Antwort'), findsOneWidget);
      expect(find.semantics.byLabel('Responding'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('the app provider names rows and typing; labels win over it', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _wrap(
          BeuiLocaleProvider(
            messages: const {
              'message': {
                'user': 'Nutzer',
                'assistant': 'Assistent',
                'typing': 'Antwortet',
              },
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _bubbleRow(BeuiMessageFrom.user, 'a'),
                _bubbleRow(
                  BeuiMessageFrom.assistant,
                  'b',
                  labels: const {'assistant': 'Bot'},
                ),
                const BeuiMessage(
                  from: BeuiMessageFrom.assistant,
                  children: [BeuiMessageTyping()],
                ),
              ],
            ),
          ),
        ),
      );
      await pumpFrames(tester, 10);

      expect(find.semantics.byLabel('Nutzer'), findsOneWidget);
      expect(find.semantics.byLabel('Bot'), findsOneWidget);
      // The row without its own label takes the provider's string.
      expect(find.semantics.byLabel('Assistent'), findsOneWidget);
      expect(find.semantics.byLabel('Antwortet'), findsOneWidget);
      semantics.dispose();
    });

    for (final direction in [TextDirection.ltr, TextDirection.rtl]) {
      testWidgets(
        'a run from one speaker tightens its facing corner, then the other '
        'speaker starts its own run (${direction.name})',
        (tester) async {
          await tester.pumpWidget(
            _wrap(
              BeuiMessageGroup(
                children: [
                  _bubbleRow(BeuiMessageFrom.user, 'u1'),
                  _bubbleRow(BeuiMessageFrom.user, 'u2'),
                  _bubbleRow(BeuiMessageFrom.assistant, 'a1'),
                  _bubbleRow(BeuiMessageFrom.assistant, 'a2'),
                  _bubbleRow(BeuiMessageFrom.user, 'u3'),
                ],
              ),
              direction: direction,
            ),
          );
          await tester.pumpAndSettle();

          final surfaces = _bubbleSurfaces(tester)
              .map((d) => (d.borderRadius! as BorderRadiusDirectional))
              .map((r) => r.resolve(direction))
              .toList();
          expect(surfaces, hasLength(5));

          // The speaker's corner is always tight (6px). The facing corner on
          // the top is tight only when the row follows one from its speaker.
          // Which side is the speaker's flips in RTL; the test reads both
          // sides, so the same expectation holds in either direction.
          double top(BorderRadius r, BeuiMessageFrom side) =>
              side == BeuiMessageFrom.user
              ? (direction == TextDirection.ltr ? r.topRight.x : r.topLeft.x)
              : (direction == TextDirection.ltr ? r.topLeft.x : r.topRight.x);

          // u1 opens the run: full top corner. u2 follows u1: tight top.
          expect(top(surfaces[0], BeuiMessageFrom.user), 16);
          expect(top(surfaces[1], BeuiMessageFrom.user), 6);
          // a1 starts the other speaker's run: full top corner. a2 follows.
          expect(top(surfaces[2], BeuiMessageFrom.assistant), 16);
          expect(top(surfaces[3], BeuiMessageFrom.assistant), 6);
          // u3 follows an assistant, so it opens a new run.
          expect(top(surfaces[4], BeuiMessageFrom.user), 16);
        },
      );
    }

    testWidgets('a marker between two same-speaker rows breaks the run', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          BeuiMessageGroup(
            children: [
              _bubbleRow(BeuiMessageFrom.user, 'u1'),
              const BeuiMessageMarker(child: Text('Today')),
              _bubbleRow(BeuiMessageFrom.user, 'u2'),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      final surfaces = _bubbleSurfaces(tester)
          .map((d) => d.borderRadius)
          .whereType<BorderRadiusDirectional>()
          .toList();
      expect(surfaces, hasLength(2));
      final second = surfaces[1].resolve(TextDirection.ltr);
      expect(second.topRight.x, 16);
    });

    testWidgets('the marker is a 12px radius, not a full pill', (tester) async {
      await tester.pumpWidget(
        _wrap(const BeuiMessageMarker(child: Text('Today'))),
      );
      await tester.pumpAndSettle();

      final radii = tester
          .widgetList<DecoratedBox>(find.byType(DecoratedBox))
          .map((b) => b.decoration)
          .whereType<BoxDecoration>()
          .map((d) => d.borderRadius)
          .whereType<BorderRadius>()
          .toList();
      expect(radii, contains(BorderRadius.circular(12)));
    });

    testWidgets('the header and footer lose their inset: text lines up with '
        'the bubble edge', (tester) async {
      await tester.pumpWidget(
        _wrap(
          BeuiMessage(
            from: BeuiMessageFrom.assistant,
            children: [
              const BeuiMessageAvatar(placeholder: true),
              BeuiMessageContent(
                children: [
                  const BeuiMessageHeader(children: [Text('Ada')]),
                  BeuiMessageBubble(
                    child: BeuiMessageBubbleContent(child: Text('hi')),
                  ),
                  const BeuiMessageFooter(children: [Text('Sent')]),
                ],
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      final bubbleLeft = tester
          .getTopLeft(
            find
                .byWidgetPredicate(
                  (w) =>
                      w is DecoratedBox &&
                      w.decoration is BoxDecoration &&
                      (w.decoration as BoxDecoration).color != null &&
                      (w.decoration as BoxDecoration).borderRadius != null,
                )
                .first,
          )
          .dx;
      expect(tester.getTopLeft(find.text('Ada')).dx, closeTo(bubbleLeft, 0.5));
      expect(tester.getTopLeft(find.text('Sent')).dx, closeTo(bubbleLeft, 0.5));
    });

    testWidgets('a settled row holds no Opacity and no transform', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const BeuiMessage(
            from: BeuiMessageFrom.user,
            animateIn: true,
            children: [Text('settled')],
          ),
        ),
      );
      // Mid entrance the row is still popping in.
      await tester.pump(const Duration(milliseconds: 30));
      expect(
        find.descendant(
          of: find.byType(BeuiMessage),
          matching: find.byType(Opacity),
        ),
        findsWidgets,
      );

      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(BeuiMessage),
          matching: find.byType(Opacity),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(BeuiMessage),
          matching: find.byType(Transform),
        ),
        findsNothing,
      );
    });

    testWidgets('reduced motion keeps the fade and drops the pop', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const BeuiMessage(
            from: BeuiMessageFrom.assistant,
            animateIn: true,
            children: [Text('calm')],
          ),
          reduce: true,
        ),
      );
      await tester.pump(const Duration(milliseconds: 30));
      final transforms = tester.widgetList<Transform>(
        find.descendant(
          of: find.byType(BeuiMessage),
          matching: find.byType(Transform),
        ),
      );
      for (final t in transforms) {
        expect(t.transform.getMaxScaleOnAxis(), 1);
      }
      expect(
        find.descendant(
          of: find.byType(BeuiMessage),
          matching: find.byType(Opacity),
        ),
        findsOneWidget,
      );
      await tester.pumpAndSettle();
    });

    testWidgets('disposal in the middle of the entrance throws nothing', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(_bubbleRow(BeuiMessageFrom.user, 'bye', animateIn: true)),
      );
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
    });

    testWidgets('text scale 2 at 360px lays out a run without overflow', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          BeuiMessageGroup(
            children: [
              _bubbleRow(
                BeuiMessageFrom.user,
                'A long question that has to wrap across several lines '
                'at this width.',
              ),
              _bubbleRow(BeuiMessageFrom.user, 'Follow up.'),
            ],
          ),
          width: 360,
          textScale: 2,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('a run holds through scroller anchors and into a bubble group', (
    tester,
  ) async {
    BeuiMessage row(String id) => BeuiMessage(
      from: BeuiMessageFrom.user,
      children: [
        BeuiMessageContent(
          children: [
            BeuiMessageBubbleGroup(
              children: [
                BeuiMessageBubble(
                  child: BeuiMessageBubbleContent(child: Text(id)),
                ),
              ],
            ),
          ],
        ),
      ],
    );
    await tester.pumpWidget(
      beuiTestApp(
        BeuiMessageGroup(
          children: [
            for (final id in ['one', 'two'])
              BeuiMessageScrollerAnchor(
                id: id,
                from: BeuiMessageFrom.user,
                child: row(id),
              ),
          ],
        ),
        width: 360,
      ),
    );
    await tester.pumpAndSettle();
    bool follows(String id) => BubbleRunScope.of(tester.element(find.text(id)));
    expect(follows('one'), isFalse);
    expect(follows('two'), isTrue);
  });
}
