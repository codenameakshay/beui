import 'package:beui/beui.dart';
import 'package:beui/src/motion/_icon_swap.dart';
import 'package:beui/src/motion/_transient_icon_swap.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

Widget _host(
  Widget image, {
  bool reduce = false,
  double width = 300,
  double textScale = 1,
  List<ThemeExtension<dynamic>> extensions = const [],
}) {
  Widget inner = SizedBox(width: width, child: image);
  if (textScale != 1) {
    final scaled = inner;
    inner = Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: scaled,
      ),
    );
  }
  return beuiTestApp(inner, reduce: reduce, extensions: extensions);
}

const _media = ColoredBox(color: Color(0xFF335577));

/// The semantics nodes that say [label] and are live regions: what a screen
/// reader is told to speak.
Iterable<SemanticsNode> _liveNodes(WidgetTester tester, String label) {
  final live = isSemantics(label: label, isLiveRegion: true);
  return find.semantics
      .byLabel(label)
      .evaluate()
      .where((node) => live.matches(node, <dynamic, dynamic>{}));
}

void main() {
  group('BeuiImageGeneration contract', () {
    testWidgets('labels name the status and the prompt per instance', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          const BeuiImageGeneration(
            status: BeuiImageGenerationStatus.generating,
            prompt: 'a fox',
            labels: {
              'generating': 'Zeichnet',
              'labelWithPrompt': '{status}: {prompt}',
              'quotedPrompt': '„{prompt}“',
            },
          ),
        ),
      );
      await tester.pump();
      expect(find.semantics.byLabel('Zeichnet: a fox'), findsOneWidget);
      expect(find.text('Zeichnet'), findsOneWidget);
      expect(find.text('„a fox“'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets(
      'the app provider names the status and retry; labels win over it',
      (tester) async {
        await tester.pumpWidget(
          _host(
            BeuiLocaleProvider(
              messages: const {
                'imageGeneration': {
                  'error': 'Fehlgeschlagen',
                  'retry': 'Nochmal',
                  'complete': 'Fertig',
                },
              },
              child: BeuiImageGeneration(
                status: BeuiImageGenerationStatus.error,
                onRetry: () {},
                labels: const {'error': 'Misslungen'},
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('Misslungen'), findsOneWidget);
        expect(find.text('Fehlgeschlagen'), findsNothing);
        expect(find.text('Nochmal'), findsOneWidget);
      },
    );

    testWidgets('a themed retry label wins over the English default', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          BeuiImageGeneration(
            status: BeuiImageGenerationStatus.error,
            onRetry: () {},
          ),
          extensions: [
            BeuiAgentTheme(
              strings: const BeuiAgentStrings().copyWith(retry: 'Retry now'),
            ),
          ],
        ),
      );
      await tester.pump();
      expect(find.text('Retry now'), findsOneWidget);
    });

    testWidgets('the status line is spoken by an announcer that takes room', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          const BeuiImageGeneration(
            status: BeuiImageGenerationStatus.generating,
            child: _media,
          ),
        ),
      );
      await tester.pump();
      // The frame and the announcer both say the status; the announcer is the
      // one that is a live region.
      expect(_liveNodes(tester, 'Generating image'), hasLength(1));

      await tester.pumpWidget(
        _host(
          const BeuiImageGeneration(
            status: BeuiImageGenerationStatus.complete,
            child: _media,
          ),
        ),
      );
      await tester.pump();
      expect(_liveNodes(tester, 'Image ready'), hasLength(1));
      semantics.dispose();
    });

    testWidgets('the frame is a 16px corner and the badge text is 11px', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const BeuiImageGeneration(
            status: BeuiImageGenerationStatus.complete,
            child: _media,
          ),
        ),
      );
      await tester.pump();
      final radii = tester
          .widgetList<DecoratedBox>(find.byType(DecoratedBox))
          .map((b) => b.decoration)
          .whereType<BoxDecoration>()
          .map((d) => d.borderRadius)
          .toList();
      expect(radii, contains(BorderRadius.circular(16)));
      expect(tester.widget<Text>(find.text('1024 × 1024')).style!.fontSize, 11);
    });

    testWidgets('the status mark swaps as the status moves on, then is bare', (
      tester,
    ) async {
      Widget image(BeuiImageGenerationStatus status) =>
          _host(BeuiImageGeneration(status: status, child: _media));
      await tester.pumpWidget(image(BeuiImageGenerationStatus.refining));
      await tester.pump();
      await tester.pumpWidget(image(BeuiImageGenerationStatus.complete));
      await tester.pump(const Duration(milliseconds: 16));
      // Mid swap the outgoing mark is still mounted, so it can fade out. The
      // wrapper itself stays in the tree; the swap inside it is what goes.
      expect(find.byType(BeuiTransientIconSwap), findsOneWidget);
      expect(find.byType(BeuiIconSwap), findsOneWidget);

      await pumpFrames(tester, 60);
      expect(find.byType(BeuiIconSwap), findsNothing);
      // A settled image holds no opacity, filter or transform layer.
      final frame = find.byType(BeuiImageGeneration);
      expect(
        find.descendant(of: frame, matching: find.byType(Opacity)),
        findsNothing,
      );
      expect(
        find.descendant(of: frame, matching: find.byType(ImageFiltered)),
        findsNothing,
      );
      expect(
        find.descendant(of: frame, matching: find.byType(AnimatedOpacity)),
        findsNothing,
      );
    });

    testWidgets('the retry slot holds no AnimatedOpacity at rest', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          BeuiImageGeneration(
            status: BeuiImageGenerationStatus.generating,
            child: _media,
            onRetry: () {},
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(AnimatedOpacity), findsNothing);
    });

    testWidgets('keyboard alone: Tab to retry, Enter retries once', (
      tester,
    ) async {
      var retries = 0;
      await tester.pumpWidget(
        _host(
          BeuiImageGeneration(
            status: BeuiImageGenerationStatus.error,
            child: _media,
            onRetry: () => retries++,
          ),
        ),
      );
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(retries, 1);
    });

    testWidgets('a hovered retry takes the faint foreground tint', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          BeuiImageGeneration(
            status: BeuiImageGenerationStatus.error,
            child: _media,
            onRetry: () {},
          ),
        ),
      );
      await tester.pump();
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(find.text('Try again')));
      await pumpFrames(tester, 20);

      final box = tester.widget<AnimatedContainer>(
        find
            .ancestor(
              of: find.text('Try again'),
              matching: find.byType(AnimatedContainer),
            )
            .first,
      );
      final color = (box.decoration as BoxDecoration).color!;
      expect(color.a, closeTo(0.06, 0.01));
    });

    testWidgets('reduced motion: a resized dither field is re-centred', (
      tester,
    ) async {
      Widget field(double width) => _host(
        const BeuiImageGeneration(
          status: BeuiImageGenerationStatus.generating,
          child: _media,
        ),
        reduce: true,
        width: width,
      );
      Finder painter() => find.byWidgetPredicate(
        (w) =>
            w is CustomPaint &&
            w.painter != null &&
            w.painter.runtimeType.toString() == '_DitherPainter',
      );

      await tester.pumpWidget(field(300));
      await tester.pump();
      await tester.pump();
      await tester.pumpWidget(field(240));
      await tester.pump();
      await tester.pump();

      final size = tester.getSize(painter());
      final pointer =
          (tester.widget<CustomPaint>(painter()).painter as dynamic)
                  .pointer
                  .value
              as Offset;
      expect(pointer.dx, closeTo(size.width / 2, 0.5));
      expect(pointer.dy, closeTo(size.height / 2, 0.5));
    });

    testWidgets('disposal in the middle of a status change throws nothing', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const BeuiImageGeneration(
            status: BeuiImageGenerationStatus.generating,
            child: _media,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pumpWidget(
        _host(
          const BeuiImageGeneration(
            status: BeuiImageGenerationStatus.complete,
            child: _media,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 40));
      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
    });

    testWidgets('text scale 2 at 360px keeps an error with a prompt in bounds', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          BeuiImageGeneration(
            status: BeuiImageGenerationStatus.error,
            prompt:
                'a very long prompt that keeps going well past one line of text',
            child: _media,
            onRetry: () {},
          ),
          width: 360,
          textScale: 2,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
