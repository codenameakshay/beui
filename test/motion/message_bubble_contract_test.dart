import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

/// The child in the themed app, at [textScale] and [direction]. The scale and
/// direction are applied inside the app: `MaterialApp` resets both above it.
Widget _wrap(
  Widget child, {
  bool reduce = false,
  double width = 400,
  double textScale = 1,
  TextDirection? direction,
}) {
  Widget inner = child;
  if (textScale != 1) {
    // Capture the child first: a closure that read `inner` would see the
    // Builder it is assigned to, and nest itself until the stack overflows.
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

const _long =
    'Line one of a long reply.\n'
    'Line two of a long reply.\n'
    'Line three of a long reply.\n'
    'Line four of a long reply.\n'
    'Line five of a long reply.\n'
    'Line six of a long reply.';

/// The bubble surfaces: every decoration that has a corner radius and a fill.
List<BoxDecoration> _surfaces(WidgetTester tester) => tester
    .widgetList<DecoratedBox>(find.byType(DecoratedBox))
    .map((b) => b.decoration)
    .whereType<BoxDecoration>()
    .where((d) => d.borderRadius != null && d.color != null)
    .toList();

BorderRadius _corners(BoxDecoration d) =>
    (d.borderRadius! as BorderRadiusDirectional).resolve(TextDirection.ltr);

void main() {
  group('BeuiMessageBubble contract', () {
    testWidgets('labels override Show more and Show less per instance', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const BeuiMessageBubble(
            labels: {'showMore': 'Mehr', 'showLess': 'Weniger'},
            child: BeuiMessageBubbleContent(
              child: BeuiMessageBubbleCollapsible(
                collapsedLines: 2,
                child: Text(_long),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Mehr'), findsOneWidget);
      await tester.tap(find.text('Mehr'));
      await tester.pumpAndSettle();
      expect(find.text('Weniger'), findsOneWidget);
    });

    testWidgets(
      'the collapsible reads the bubble labels unless it sets its own',
      (tester) async {
        await tester.pumpWidget(
          _wrap(
            const BeuiMessageBubble(
              labels: {'showMore': 'Bubble'},
              child: BeuiMessageBubbleContent(
                child: BeuiMessageBubbleCollapsible(
                  labels: {'showMore': 'Own'},
                  child: Text(_long),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Own'), findsOneWidget);
        expect(find.text('Bubble'), findsNothing);
      },
    );

    testWidgets('the app provider labels the collapsible', (tester) async {
      await tester.pumpWidget(
        BeuiLocaleProvider(
          messages: const {
            'messageBubble': {'showMore': 'Plus'},
          },
          child: _wrap(
            const BeuiMessageBubble(
              child: BeuiMessageBubbleContent(
                child: BeuiMessageBubbleCollapsible(
                  collapsedLines: 2,
                  child: Text(_long),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Plus'), findsOneWidget);
    });

    testWidgets('moreLabel still wins over labels', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const BeuiMessageBubble(
            child: BeuiMessageBubbleContent(
              child: BeuiMessageBubbleCollapsible(
                labels: {'showMore': 'Mehr'},
                moreLabel: Text('Custom more'),
                child: Text(_long),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Custom more'), findsOneWidget);
      expect(find.text('Mehr'), findsNothing);
    });

    testWidgets(
      'controlled open is driven by the parent, and back to null hands control to the state',
      (tester) async {
        bool? open = true;
        await tester.pumpWidget(
          _wrap(
            StatefulBuilder(
              builder: (context, setState) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  BeuiMessageBubble(
                    child: BeuiMessageBubbleContent(
                      child: BeuiMessageBubbleCollapsible(
                        open: open,
                        onOpenChange: (v) => setState(() => open = v),
                        child: const Text(_long),
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() => open = null),
                    child: const Text('uncontrol'),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Show less'), findsOneWidget);

        // Going back to null: the state takes the last controlled value (open),
        // so the text does not jump shut.
        await tester.tap(find.text('uncontrol'));
        await tester.pumpAndSettle();
        expect(find.text('Show less'), findsOneWidget);

        // And now the state owns it: a tap closes it.
        await tester.tap(find.text('Show less'));
        await tester.pumpAndSettle();
        expect(find.text('Show more'), findsOneWidget);
      },
    );

    testWidgets('solid uses the primary and primary-foreground tokens', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const BeuiMessageBubble(
            variant: BeuiMessageBubbleVariant.solid,
            child: BeuiMessageBubbleContent(child: Text('Solid')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final colors = BeuiColors.light();
      final surface = _surfaces(tester).single;
      expect(surface.color, colors.primary);
      final text = tester.widget<Text>(find.text('Solid'));
      final ambient = DefaultTextStyle.of(
        tester.element(find.text('Solid')),
      ).style;
      expect(text.style?.color ?? ambient.color, colors.primaryForeground);
    });

    testWidgets(
      'the speaker-side corner is tight, and a run tightens the facing corner',
      (tester) async {
        await tester.pumpWidget(
          _wrap(
            const BeuiMessageBubbleGroup(
              children: [
                BeuiMessageBubble(
                  align: BeuiMessageBubbleSide.end,
                  child: BeuiMessageBubbleContent(child: Text('first')),
                ),
                BeuiMessageBubble(
                  align: BeuiMessageBubbleSide.end,
                  child: BeuiMessageBubbleContent(child: Text('second')),
                ),
                BeuiMessageBubble(
                  align: BeuiMessageBubbleSide.start,
                  child: BeuiMessageBubbleContent(child: Text('reply')),
                ),
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();
        final surfaces = _surfaces(tester);
        expect(surfaces, hasLength(3));

        // First of the end run: only the bottom-end corner is tight.
        final first = _corners(surfaces[0]);
        expect(first.bottomRight.x, 6);
        expect(first.topRight.x, 16);

        // Second of the run: the top-end corner joins in, so the run reads as one.
        final second = _corners(surfaces[1]);
        expect(second.topRight.x, 6);
        expect(second.bottomRight.x, 6);

        // The start-side reply starts a new speaker: its bottom-left is tight and
        // its top-left stays round.
        final reply = _corners(surfaces[2]);
        expect(reply.bottomLeft.x, 6);
        expect(reply.topLeft.x, 16);
      },
    );

    testWidgets('the corners mirror in RTL', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const BeuiMessageBubble(
            align: BeuiMessageBubbleSide.end,
            child: BeuiMessageBubbleContent(child: Text('rtl')),
          ),
          direction: TextDirection.rtl,
        ),
      );
      await tester.pumpAndSettle();
      final resolved = _surfaces(
        tester,
      ).single.borderRadius!.resolve(TextDirection.rtl);
      // The speaker of an end bubble is on the left in RTL.
      expect(resolved.bottomLeft.x, 6);
      expect(resolved.bottomRight.x, 16);
    });

    testWidgets('a settled pop holds no Opacity or Transform on the surface', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const BeuiMessageBubble(
            animateIn: true,
            child: BeuiMessageBubbleContent(child: Text('pop')),
          ),
        ),
      );
      // Mid pop: the surface is still animating.
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 16));
      expect(
        find.descendant(
          of: find.byType(BeuiMessageBubbleContent),
          matching: find.byType(Opacity),
        ),
        findsWidgets,
      );

      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(BeuiMessageBubbleContent),
          matching: find.byType(Opacity),
        ),
        findsNothing,
        reason: 'a settled bubble must not keep an Opacity layer',
      );
      expect(
        find.descendant(
          of: find.byType(BeuiMessageBubbleContent),
          matching: find.byType(Transform),
        ),
        findsNothing,
        reason: 'a settled bubble must not keep a scale transform',
      );
      expect(find.text('pop'), findsOneWidget);
    });

    testWidgets(
      'streamed text grows the surface at once, with no size spring',
      (tester) async {
        Widget bubble(String text) => _wrap(
          BeuiMessageBubble(
            animateIn: true,
            child: BeuiMessageBubbleContent(child: Text(text)),
          ),
        );
        await tester.pumpWidget(bubble('Short.'));
        await tester.pumpAndSettle();

        const grown =
            'A much longer streamed sentence that wraps onto a second line '
            'so the surface has to grow with it.';
        await tester.pumpWidget(bubble(grown));
        await tester.pump(const Duration(milliseconds: 16));

        final surface = find.descendant(
          of: find.byType(BeuiMessageBubbleContent),
          matching: find.byWidgetPredicate(
            (w) => w is DecoratedBox && w.decoration is BoxDecoration,
          ),
        );
        final grownHeight = tester.getSize(surface.first).height;
        await tester.pumpAndSettle();
        final settledHeight = tester.getSize(surface.first).height;
        expect(
          grownHeight,
          closeTo(settledHeight, 0.5),
          reason: 'the surface follows the text, it does not spring to it',
        );
        expect(settledHeight, greaterThan(40));
      },
    );

    testWidgets('Show more wipes the text in, then the mask is gone', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const BeuiMessageBubble(
            child: BeuiMessageBubbleContent(
              child: BeuiMessageBubbleCollapsible(
                collapsedLines: 2,
                child: Text(_long),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final collapsible = find.byType(BeuiMessageBubbleCollapsible);
      expect(
        find.descendant(of: collapsible, matching: find.byType(ShaderMask)),
        findsOneWidget,
        reason: 'clamped text fades out with a mask',
      );

      await tester.tap(find.text('Show more'));
      await tester.pump(const Duration(milliseconds: 16));
      // Mid wipe: the mask is still doing its work.
      expect(
        find.descendant(of: collapsible, matching: find.byType(ShaderMask)),
        findsOneWidget,
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: collapsible, matching: find.byType(ShaderMask)),
        findsNothing,
        reason: 'the fully shown text holds no mask layer',
      );
    });

    testWidgets('closing clamps straight back, with no height animation', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const BeuiMessageBubble(
            child: BeuiMessageBubbleContent(
              child: BeuiMessageBubbleCollapsible(
                collapsedLines: 2,
                child: Text(_long),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final collapsedH = tester
          .getSize(find.byType(BeuiMessageBubbleCollapsible))
          .height;
      await tester.tap(find.text('Show more'));
      await tester.pumpAndSettle();
      final openH = tester
          .getSize(find.byType(BeuiMessageBubbleCollapsible))
          .height;
      expect(openH, greaterThan(collapsedH + 20));

      await tester.tap(find.text('Show less'));
      await tester.pump(const Duration(milliseconds: 16));
      expect(
        tester.getSize(find.byType(BeuiMessageBubbleCollapsible)).height,
        closeTo(collapsedH, 1),
        reason: 'a closing body is at its clamped height on the first frame',
      );
    });

    testWidgets('reduced motion: opening shows the whole text with no wipe', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const BeuiMessageBubble(
            child: BeuiMessageBubbleContent(
              child: BeuiMessageBubbleCollapsible(
                collapsedLines: 2,
                child: Text(_long),
              ),
            ),
          ),
          reduce: true,
        ),
      );
      await tester.pumpAndSettle();
      final collapsible = find.byType(BeuiMessageBubbleCollapsible);
      final collapsedH = tester.getSize(collapsible).height;

      await tester.tap(find.text('Show more'));
      await tester.pump(const Duration(milliseconds: 16));
      expect(
        tester.getSize(collapsible).height,
        greaterThan(collapsedH + 20),
        reason: 'reduced motion snaps the height at once',
      );
      expect(
        find.descendant(of: collapsible, matching: find.byType(ShaderMask)),
        findsNothing,
        reason: 'and there is no wipe to play',
      );
    });

    testWidgets('disposal in the middle of a wipe throws nothing', (
      tester,
    ) async {
      Widget tree(bool show) => _wrap(
        show
            ? const BeuiMessageBubble(
                child: BeuiMessageBubbleContent(
                  child: BeuiMessageBubbleCollapsible(
                    collapsedLines: 2,
                    child: Text(_long),
                  ),
                ),
              )
            : const SizedBox.shrink(),
      );
      await tester.pumpWidget(tree(true));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Show more'));
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pumpWidget(tree(false));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('text scale 2 at 360px lays out without overflow', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const BeuiMessageBubbleGroup(
            children: [
              BeuiMessageBubble(
                align: BeuiMessageBubbleSide.end,
                variant: BeuiMessageBubbleVariant.solid,
                child: BeuiMessageBubbleContent(
                  child: Text(
                    'A reply that is long enough to wrap twice at this size.',
                  ),
                ),
              ),
              BeuiMessageBubble(
                child: BeuiMessageBubbleContent(
                  child: BeuiMessageBubbleCollapsible(
                    collapsedLines: 2,
                    child: Text(_long),
                  ),
                ),
              ),
            ],
          ),
          width: 360,
          textScale: 2,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Show more'), findsOneWidget);
    });
  });

  testWidgets('show more and less keep the state of what is inside', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiMessageBubbleCollapsible(
          collapsedLines: 2,
          child: Column(children: [_Counter(), SizedBox(height: 200)]),
        ),
        width: 360,
      ),
    );
    await tester.tap(find.text('count 0'));
    await tester.pump();
    expect(find.text('count 1'), findsOneWidget);
    await tester.tap(find.text('Show more'));
    await tester.pumpAndSettle();
    expect(find.text('count 1'), findsOneWidget);
    await tester.tap(find.text('Show less'));
    await tester.pumpAndSettle();
    expect(find.text('count 1'), findsOneWidget);
  });
}

class _Counter extends StatefulWidget {
  const _Counter();

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int _count = 0;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: () => setState(() => _count++),
    child: Text('count $_count'),
  );
}
