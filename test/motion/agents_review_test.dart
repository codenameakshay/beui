// Regressions found by reading answers with a screen reader, with large text,
// and over a long session: message bubble, streaming response, citations.
import 'dart:ui' show Tristate;

import 'package:beui/beui.dart';
import 'package:beui/src/motion/_transcript.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

Widget _app(Widget child, {double textScale = 1, double width = 360}) =>
    beuiTestApp(
      Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: SingleChildScrollView(child: child),
        ),
      ),
      width: width,
    );

/// Every node a screen reader stops on, as "label|role".
List<SemanticsData> _nodes(String label) => find.semantics
    .byPredicate(
      (node) =>
          !node.isMergedIntoParent &&
          node.getSemanticsData().label.contains(label),
    )
    .evaluate()
    .map((node) => node.getSemanticsData())
    .toList();

void main() {
  group('message bubble', () {
    testWidgets('collapsed text shows its lines at any text size', (
      tester,
    ) async {
      double height() => tester
          .getSize(
            find
                .ancestor(
                  of: find.text('line\n' * 20),
                  matching: find.byType(ShaderMask),
                )
                .first,
          )
          .height;
      Widget at(double scale) => _app(
        BeuiMessageBubble(
          child: BeuiMessageBubbleContent(
            child: BeuiMessageBubbleCollapsible(child: Text('line\n' * 20)),
          ),
        ),
        textScale: scale,
      );
      await tester.pumpWidget(at(1));
      final normal = tester.getSize(find.byType(BeuiMessageBubbleCollapsible));
      await tester.pumpWidget(at(2));
      final large = tester.getSize(find.byType(BeuiMessageBubbleCollapsible));
      expect(height(), greaterThan(0));
      // Four lines of 24px become four of 48px.
      expect(large.height - normal.height, greaterThanOrEqualTo(96));
      // The h-7 trigger under an 8px gap.
      expect(normal.height, 96 + 8 + 28);
      // The fade covers the lines shown, not the whole hidden text.
      expect(height(), 192);
    });

    testWidgets('a named interactive bubble says only its name', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await tester.pumpWidget(
        _app(
          BeuiMessageBubble(
            child: BeuiMessageBubbleContent(
              semanticLabel: 'Open answer',
              onTap: () => taps++,
              child: const Text('A very long body'),
            ),
          ),
        ),
      );
      expect(_nodes('long body'), isEmpty);
      final data = _nodes('Open answer').single;
      expect(data.label, 'Open answer');
      expect(data.hasAction(SemanticsAction.tap), isTrue);
      handle.dispose();
    });
  });

  group('streaming response', () {
    testWidgets('an answer already finished is not read out on arrival', (
      tester,
    ) async {
      final heard = <String>[];
      Widget at(String text, BeuiStreamingResponseStatus status) => _app(
        BeuiStreamingResponse(
          status: status,
          copyText: text,
          onAnnounce: heard.add,
          child: Text(text),
        ),
      );
      await tester.pumpWidget(
        at('Old answer. Done.', BeuiStreamingResponseStatus.complete),
      );
      await tester.pump(kBeuiAnnounceThrottle);
      await tester.pump(kBeuiAnnounceThrottle);
      expect(heard, isEmpty);
      // A retry is news, even when it says the same.
      await tester.pumpWidget(at('', BeuiStreamingResponseStatus.streaming));
      await tester.pumpWidget(
        at('Old answer. ', BeuiStreamingResponseStatus.streaming),
      );
      await tester.pump(kBeuiAnnounceThrottle);
      expect(heard, ['Old answer.']);
    });

    testWidgets('an empty copyText offers no copy', (tester) async {
      await tester.pumpWidget(
        _app(
          const BeuiStreamingResponse(
            status: BeuiStreamingResponseStatus.complete,
            copyText: '',
            child: Text('x'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(LucideIcons.copy), findsNothing);
    });

    testWidgets('the sources count is not cut at large text', (tester) async {
      await tester.pumpWidget(
        _app(
          const BeuiStreamingResponse(
            status: BeuiStreamingResponseStatus.complete,
            sources: [BeuiCitationItem(id: 'a', title: Text('A'))],
            child: Text('x'),
          ),
          textScale: 4,
        ),
      );
      await tester.pumpAndSettle();
      final text = find.textContaining('source');
      final row = find.ancestor(of: text, matching: find.byType(Row)).last;
      expect(
        tester.getSize(row).height,
        greaterThanOrEqualTo(tester.getSize(text).height),
      );
      expect(tester.getSize(text).height, greaterThanOrEqualTo(48));
    });

    testWidgets('each action is one node with name, state and action', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(
          BeuiStreamingResponse(
            status: BeuiStreamingResponseStatus.complete,
            copyText: 'x',
            onRetry: () {},
            sources: const [BeuiCitationItem(id: 'a', title: Text('A'))],
            child: const Text('x'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final label in [
        'Copy response',
        'Retry response',
        'Helpful',
        'Not helpful',
        '1 source',
      ]) {
        final data = _nodes(label).single;
        expect(data.label, label);
        expect(data.hasAction(SemanticsAction.tap), isTrue, reason: label);
        expect(
          data.flagsCollection.isFocused,
          isNot(Tristate.none),
          reason: label,
        );
      }
      handle.dispose();
    });
  });

  group('citations', () {
    final items = [
      for (final id in ['a', 'b', 'c'])
        BeuiCitationItem(id: id, title: Text('Source $id')),
    ];

    testWidgets('the header is one node, and a long title does not overflow', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_app(BeuiCitations(citations: items)));
      final data = _nodes('Sources, 3').single;
      expect(data.label, 'Sources, 3');
      expect(data.hasAction(SemanticsAction.tap), isTrue);
      expect(data.flagsCollection.isFocused, isNot(Tristate.none));
      handle.dispose();
      await tester.pumpWidget(
        _app(
          BeuiCitations(
            citations: items,
            title: const Text('Everything this long answer was based on'),
          ),
          textScale: 2,
          width: 220,
        ),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('settled rows hold no layer and slide when reordered', (
      tester,
    ) async {
      await tester.pumpWidget(_app(BeuiCitationList(citations: items)));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(BeuiCitationList),
          matching: find.byType(Opacity),
        ),
        findsNothing,
      );
      final from = tester.getTopLeft(find.text('Source c')).dy;
      await tester.pumpWidget(
        _app(BeuiCitationList(citations: items.reversed.toList())),
      );
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 32));
      final during = tester.getTopLeft(find.text('Source c')).dy;
      await tester.pumpAndSettle();
      final to = tester.getTopLeft(find.text('Source c')).dy;
      expect(to, lessThan(from));
      expect(during, inExclusiveRange(to, from));
    });

    testWidgets('a prefix starts clean once nothing uses it', (tester) async {
      Widget page(List<BeuiCitationItem> list) => _app(
        Column(
          children: [
            const BeuiCitation(citationId: 'b', idPrefix: 'shared'),
            BeuiCitationList(citations: list, idPrefix: 'shared'),
          ],
        ),
      );
      await tester.pumpWidget(page(items));
      await tester.pumpAndSettle();
      expect(find.text('2'), findsNWidgets(2));
      await tester.pumpWidget(_app(const SizedBox()));
      await tester.pumpWidget(
        _app(const BeuiCitation(citationId: 'b', idPrefix: 'shared')),
      );
      expect(find.text('2'), findsNothing);
    });
  });

  group('image generation', () {
    Widget at(BeuiImageGenerationStatus status, {double? progress}) => _app(
      BeuiImageGeneration(
        status: status,
        progress: progress,
        reserveErrorSlot: true,
        onRetry: () => retried++,
      ),
    );

    testWidgets('a hidden retry takes no focus and no Enter', (tester) async {
      retried = 0;
      await tester.pumpWidget(at(BeuiImageGenerationStatus.generating));
      for (var i = 0; i < 3; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
      }
      expect(retried, 0);
      await tester.pumpWidget(at(BeuiImageGenerationStatus.error));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byIcon(LucideIcons.rotate_ccw));
      expect(retried, 1);
    });

    testWidgets('says the status once, not each percent', (tester) async {
      final handle = tester.ensureSemantics();
      String live() => find.semantics
          .byPredicate((n) => n.getSemanticsData().flagsCollection.isLiveRegion)
          .evaluate()
          .map((n) => n.label)
          .join('|');
      await tester.pumpWidget(
        at(BeuiImageGenerationStatus.generating, progress: 0.1),
      );
      final said = live();
      expect(said, isNot(contains('%')));
      await tester.pumpWidget(
        at(BeuiImageGenerationStatus.generating, progress: 0.2),
      );
      expect(live(), said);
      expect(find.textContaining('20%'), findsOneWidget);
      expect(find.textContaining('10%'), findsNothing);
      handle.dispose();
    });
  });

  testWidgets('a reasoning phrase is not cut at large text as it changes', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const BeuiReasoningText(
          phrases: ['One', 'Two'],
          interval: Duration(milliseconds: 600),
        ),
        textScale: 2,
      ),
    );
    await tester.pump(const Duration(milliseconds: 620));
    await tester.pump(const Duration(milliseconds: 200));
    final letter = tester.getSize(find.text('T').first).height;
    final slot = find.ancestor(
      of: find.text('T').first,
      matching: find.byType(ClipRect),
    );
    expect(tester.getSize(slot.first).height, greaterThanOrEqualTo(letter));
  });
}

int retried = 0;
