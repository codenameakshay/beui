import 'package:beui/beui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

/// The child at 2x text scale, as a user with large type would see it.
Widget _scaled2(Widget child) => Builder(
  builder: (context) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: const TextScaler.linear(2)),
    child: child,
  ),
);

/// Presses Tab until the primary focus is on [target] or inside it.
Future<void> _tabTo(WidgetTester tester, Finder target) async {
  for (var i = 0; i < 30; i++) {
    final primary = FocusManager.instance.primaryFocus;
    final element = tester.element(target.first);
    if (primary != null &&
        (Focus.maybeOf(element) == primary ||
            _isAncestor(primary.context, element))) {
      return;
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
  }
  fail('Tab never reached the target');
}

bool _isAncestor(BuildContext? context, Element element) {
  if (context == null) return false;
  var found = false;
  context.visitAncestorElements((ancestor) {
    if (ancestor == element) {
      found = true;
      return false;
    }
    return true;
  });
  return found;
}

final _sources = [
  BeuiCitationItem(
    id: 'motion',
    title: Text('Motion for React'),
    domain: Text('motion.dev'),
    url: 'https://motion.dev/docs/react',
  ),
  BeuiCitationItem(
    id: 'aria',
    title: Text('ARIA practices'),
    domain: Text('w3.org'),
    url: 'https://www.w3.org/WAI/ARIA/apg/',
  ),
];

void main() {
  group('BeuiStreamingResponse contract', () {
    testWidgets('labels override every action and the source count', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        beuiTestApp(
          BeuiStreamingResponse(
            status: BeuiStreamingResponseStatus.complete,
            copyText: 'Antwort',
            onRetry: () {},
            sources: _sources,
            onCopy: () async {},
            labels: const {
              'copy': 'Kopieren',
              'copied': 'Kopiert',
              'retry': 'Wiederholen',
              'helpful': 'Hilfreich',
              'notHelpful': 'Nicht hilfreich',
              'sources': '{count} Quellen',
            },
            child: const Text('Die Antwort.'),
          ),
          width: 400,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Kopieren'), findsOneWidget);
      expect(find.bySemanticsLabel('Wiederholen'), findsOneWidget);
      expect(find.bySemanticsLabel('Hilfreich'), findsOneWidget);
      expect(find.bySemanticsLabel('Nicht hilfreich'), findsOneWidget);
      expect(find.text('2 Quellen'), findsOneWidget);

      await tester.tap(find.byIcon(LucideIcons.copy));
      await tester.pump();
      expect(find.bySemanticsLabel('Kopiert'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('the source count goes through the number formatter', (
      tester,
    ) async {
      await tester.pumpWidget(
        BeuiLocaleProvider(
          formatNumber: (n) => '#$n',
          child: beuiTestApp(
            BeuiStreamingResponse(
              status: BeuiStreamingResponseStatus.complete,
              sources: _sources,
              labels: const {'sources': '{count} Quellen'},
              child: const Text('Antwort.'),
            ),
            width: 400,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('#2 Quellen'), findsOneWidget);
    });

    testWidgets('a copy that throws shows no copied state', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        beuiTestApp(
          BeuiStreamingResponse(
            status: BeuiStreamingResponseStatus.complete,
            onCopy: () async => throw StateError('clipboard refused'),
            child: const Text('Antwort.'),
          ),
          width: 400,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(LucideIcons.copy));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Copied'), findsNothing);
      expect(find.bySemanticsLabel('Copy response'), findsOneWidget);
      expect(tester.takeException(), isNull);
      handle.dispose();
    });

    testWidgets('a copy that works confirms, then reverts after 1.6s', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      var copies = 0;
      await tester.pumpWidget(
        beuiTestApp(
          BeuiStreamingResponse(
            status: BeuiStreamingResponseStatus.complete,
            onCopy: () async => copies++,
            child: const Text('Antwort.'),
          ),
          width: 400,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(LucideIcons.copy));
      await tester.pumpAndSettle();
      expect(copies, 1);
      expect(find.bySemanticsLabel('Copied'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 1700));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Copy response'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('a chosen rating fills in, and a second press clears it', (
      tester,
    ) async {
      final chosen = <BeuiStreamingResponseFeedback>[];
      await tester.pumpWidget(
        beuiTestApp(
          BeuiStreamingResponse(
            status: BeuiStreamingResponseStatus.complete,
            onFeedbackChange: chosen.add,
            child: const Text('Antwort.'),
          ),
          width: 400,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(LucideIcons.thumbs_up), findsOneWidget);

      await tester.tap(find.byIcon(LucideIcons.thumbs_up));
      await tester.pumpAndSettle();
      expect(chosen, [BeuiStreamingResponseFeedback.up]);
      // The outlined glyph is replaced by the filled drawing.
      expect(find.byIcon(LucideIcons.thumbs_up), findsNothing);

      // Filled now, so the action is found by its name, not its glyph.
      await tester.tap(find.bySemanticsLabel('Helpful'));
      await tester.pumpAndSettle();
      expect(chosen.last, BeuiStreamingResponseFeedback.none);
      expect(find.byIcon(LucideIcons.thumbs_up), findsOneWidget);
    });

    testWidgets('the rating works by keyboard alone', (tester) async {
      final handle = tester.ensureSemantics();
      final chosen = <BeuiStreamingResponseFeedback>[];
      await tester.pumpWidget(
        beuiTestApp(
          BeuiStreamingResponse(
            status: BeuiStreamingResponseStatus.complete,
            onFeedbackChange: chosen.add,
            child: const Text('Antwort.'),
          ),
          width: 400,
        ),
      );
      await tester.pumpAndSettle();
      await _tabTo(tester, find.byIcon(LucideIcons.thumbs_down));
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(chosen, [BeuiStreamingResponseFeedback.down]);
      handle.dispose();
    });

    testWidgets('a press scales to 0.95, and reduced motion holds still', (
      tester,
    ) async {
      Future<double> pressedScale(bool reduce) async {
        await tester.pumpWidget(
          beuiTestApp(
            BeuiStreamingResponse(
              status: BeuiStreamingResponseStatus.complete,
              copyText: 'Antwort',
              child: const Text('Antwort.'),
            ),
            width: 400,
            reduce: reduce,
          ),
        );
        await tester.pumpAndSettle();
        // The action's own press handlers, called directly: the gesture arena
        // would hold the press back until the pointer settles.
        final presses = tester
            .widgetList<GestureDetector>(
              find.ancestor(
                of: find.byIcon(LucideIcons.copy),
                matching: find.byType(GestureDetector),
              ),
            )
            .where((g) => g.onTapDown != null)
            .toList();
        for (final press in presses) {
          press.onTapDown!(
            TapDownDetails(
              kind: PointerDeviceKind.touch,
              globalPosition: Offset.zero,
              localPosition: Offset.zero,
            ),
          );
        }
        // Stepped in 16ms frames, as the spring needs to move.
        for (var t = 0; t < 300; t += 16) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        // Only the transforms above the icon: the press is one of them.
        final scales = tester
            .widgetList<Transform>(
              find.ancestor(
                of: find.byIcon(LucideIcons.copy),
                matching: find.byType(Transform),
              ),
            )
            .where((t) => t.transform.storage[1].abs() < 1e-9)
            .map((t) => t.transform.storage[0])
            .toList();
        for (final press in presses) {
          press.onTapUp!(
            TapUpDetails(
              kind: PointerDeviceKind.touch,
              globalPosition: Offset.zero,
              localPosition: Offset.zero,
            ),
          );
        }
        await tester.pumpAndSettle();
        return scales.reduce((a, b) => a < b ? a : b);
      }

      expect(await pressedScale(false), closeTo(0.95, 0.01));
      expect(await pressedScale(true), 1.0);
    });

    testWidgets('disposing right after a copy does not throw', (tester) async {
      await tester.pumpWidget(
        beuiTestApp(
          BeuiStreamingResponse(
            status: BeuiStreamingResponseStatus.complete,
            copyText: 'Antwort',
            child: const Text('Antwort.'),
          ),
          width: 400,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(LucideIcons.copy));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
    });

    testWidgets('text at 2x scale fits a 360px response without overflow', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(
          _scaled2(
            SingleChildScrollView(
              child: BeuiStreamingResponse(
                status: BeuiStreamingResponseStatus.complete,
                copyText: 'Antwort',
                onRetry: () {},
                sources: _sources,
                child: const Text('Eine etwas längere Antwort, die umbricht.'),
              ),
            ),
          ),
          width: 360,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('a bubble hugs the typing dots, then grows with the text', (
    tester,
  ) async {
    Future<double> width({required bool hasContent}) async {
      await tester.pumpWidget(
        beuiTestApp(
          BeuiMessageBubble(
            child: BeuiMessageBubbleContent(
              child: BeuiStreamingResponse(
                status: BeuiStreamingResponseStatus.streaming,
                placeholder: const BeuiMessageTyping(),
                hasContent: hasContent,
                child: const Text('Hello there'),
              ),
            ),
          ),
          width: 360,
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));
      return tester.getSize(find.byType(BeuiStreamingResponse)).width;
    }

    expect(await width(hasContent: false), 20);
    expect(await width(hasContent: true), inExclusiveRange(20, 200));
  });
}
