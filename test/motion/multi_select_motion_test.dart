import 'dart:math' as math;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:beui/src/motion/multi_select.dart';
import 'package:beui/src/theme/beui_colors.dart';
import 'package:beui/src/theme/beui_text_theme.dart';

const _items = [
  BeuiMultiSelectOption(value: 'design', label: 'Design'),
  BeuiMultiSelectOption(value: 'engineering', label: 'Engineering'),
  BeuiMultiSelectOption(value: 'product', label: 'Product'),
];

/// Holds the controlled value so a test can add a value without opening the
/// list, and removes through the chip's own button.
class _Harness extends StatefulWidget {
  const _Harness({
    required this.initial,
    this.items = _items,
    this.width = 340,
    this.reduce = false,
    this.rtl = false,
    this.disabled = false,
    super.key,
  });

  final List<String> initial;
  final List<BeuiMultiSelectOption> items;
  final double width;
  final bool reduce;
  final bool rtl;
  final bool disabled;

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  late List<String> values = List<String>.of(widget.initial);

  void set(List<String> next) => setState(() => values = next);

  @override
  Widget build(BuildContext context) {
    Widget child = Scaffold(
      body: Center(
        child: SizedBox(
          width: widget.width,
          child: BeuiMultiSelect(
            items: widget.items,
            value: values,
            disabled: widget.disabled,
            onChanged: (next) => setState(() => values = next),
            placeholder: 'Choose teams',
          ),
        ),
      ),
    );
    if (widget.rtl) {
      child = Directionality(textDirection: TextDirection.rtl, child: child);
    }
    return MaterialApp(
      theme: BeuiTextTheme.trackingNormal(
        ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
      ),
      home: widget.reduce
          ? MediaQuery(
              data: const MediaQueryData(disableAnimations: true),
              child: child,
            )
          : child,
    );
  }
}

final _harnessKey = GlobalKey<_HarnessState>();

/// Steps frames of 16ms, as the harness requires. One long pump skips motion.
Future<void> _advance(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// The chip's label inside the trigger. The open list is outside the trigger,
/// so this finds the chip alone.
Finder _chipText(String label) => find.descendant(
  of: find.byType(BeuiMultiSelectTrigger),
  matching: find.text(label),
);

/// The lowest opacity of the chip's own wrappers. The trigger is 1 when
/// enabled, so only the chip's motion can lower it.
double _chipOpacity(WidgetTester tester, String label) {
  final opacities = tester.widgetList<Opacity>(
    find.ancestor(of: _chipText(label), matching: find.byType(Opacity)),
  );
  return opacities.map((o) => o.opacity).reduce(math.min);
}

/// The chip's transform: the enter motion's translation and scale.
Matrix4 _chipMatrix(WidgetTester tester, String label) {
  final matrix = Matrix4.identity();
  final transforms = tester.widgetList<Transform>(
    find.ancestor(of: _chipText(label), matching: find.byType(Transform)),
  );
  for (final transform in transforms) {
    matrix.multiply(transform.transform);
  }
  return matrix;
}

Finder _token(String value) =>
    find.byKey(ValueKey('beui_multi_select_token_$value'));

Finder _leaving(String value) =>
    find.byKey(ValueKey('beui_multi_select_leaving_$value'));

void main() {
  group('chip enter', () {
    testWidgets('a new chip fades in over 180ms and rises on the swap spring', (
      tester,
    ) async {
      await tester.pumpWidget(_Harness(key: _harnessKey, initial: []));
      await tester.pump();
      _harnessKey.currentState!.set(const ['design']);
      await tester.pump();

      await _advance(tester, 40);
      final opacity = _chipOpacity(tester, 'Design');
      expect(opacity, greaterThan(0));
      expect(opacity, lessThan(1));
      final early = _chipMatrix(tester, 'Design');
      expect(early.getTranslation().y, greaterThan(0));
      expect(early.getTranslation().y, lessThan(6));
      expect(early.entry(0, 0), lessThan(1));
      expect(early.entry(0, 0), greaterThan(0.92));

      await _advance(tester, 1200);
      expect(_chipOpacity(tester, 'Design'), 1);
      final rest = _chipMatrix(tester, 'Design');
      expect(rest.getTranslation().y, closeTo(0, 0.01));
      expect(rest.entry(0, 0), closeTo(1, 0.001));
    });

    testWidgets('chips on the first build do not enter', (tester) async {
      await tester.pumpWidget(
        _Harness(key: _harnessKey, initial: ['design', 'engineering']),
      );
      await tester.pump();
      expect(_chipOpacity(tester, 'Design'), 1);
      expect(_chipMatrix(tester, 'Design').getTranslation().y, 0);
      expect(_chipMatrix(tester, 'Engineering').entry(0, 0), 1);

      // A later chip does not replay the entrance of the ones already there.
      _harnessKey.currentState!.set(const ['design', 'engineering', 'product']);
      await tester.pump();
      await _advance(tester, 16);
      expect(_chipOpacity(tester, 'Design'), 1);
      expect(_chipMatrix(tester, 'Design').getTranslation().y, 0);
    });

    testWidgets('reduced motion fades over 150ms and does not move', (
      tester,
    ) async {
      await tester.pumpWidget(
        _Harness(key: _harnessKey, initial: [], reduce: true),
      );
      await tester.pump();
      _harnessKey.currentState!.set(const ['design']);
      await tester.pump();
      await _advance(tester, 16);
      expect(_chipOpacity(tester, 'Design'), lessThan(1));
      expect(_chipMatrix(tester, 'Design').getTranslation().y, 0);
      expect(_chipMatrix(tester, 'Design').entry(0, 0), 1);
      await _advance(tester, 200);
      expect(_chipOpacity(tester, 'Design'), 1);
    });
  });

  group('chip exit', () {
    testWidgets('a removed chip is wiped from its start edge, then removed', (
      tester,
    ) async {
      await tester.pumpWidget(
        _Harness(key: _harnessKey, initial: ['design', 'engineering']),
      );
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Remove Design'));
      await tester.pump();

      expect(_leaving('design'), findsOneWidget);
      // While it leaves it takes no taps and no semantics.
      final ignoring = tester
          .widgetList<IgnorePointer>(
            find.descendant(
              of: _leaving('design'),
              matching: find.byType(IgnorePointer),
            ),
          )
          .map((w) => w.ignoring);
      expect(ignoring, isNotEmpty);
      expect(ignoring.every((v) => v), isTrue);
      expect(find.bySemanticsLabel('Remove Design'), findsNothing);

      final clip = tester.widget<ClipPath>(
        find.descendant(
          of: _leaving('design'),
          matching: find.byType(ClipPath),
        ),
      );
      final size = tester.getSize(_leaving('design'));
      final early = clip.clipper!.getClip(size).getBounds();
      expect(early.left, lessThan(size.width * .5));
      expect(early.right, closeTo(size.width, 0.5));

      await _advance(tester, 80);
      final mid = tester
          .widget<ClipPath>(
            find.descendant(
              of: _leaving('design'),
              matching: find.byType(ClipPath),
            ),
          )
          .clipper!
          .getClip(size)
          .getBounds();
      expect(mid.left, greaterThan(early.left));
      expect(mid.left, lessThan(size.width));

      await _advance(tester, 300);
      expect(_leaving('design'), findsNothing);
      expect(_chipText('Design'), findsNothing);
      expect(_chipText('Engineering'), findsOneWidget);
    });

    testWidgets('right to left the wipe comes from the other edge', (
      tester,
    ) async {
      await tester.pumpWidget(
        _Harness(key: _harnessKey, initial: ['design'], rtl: true),
      );
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Remove Design'));
      await tester.pump();
      await _advance(tester, 80);
      final clip = tester.widget<ClipPath>(
        find.descendant(
          of: _leaving('design'),
          matching: find.byType(ClipPath),
        ),
      );
      final size = tester.getSize(_leaving('design'));
      final bounds = clip.clipper!.getClip(size).getBounds();
      expect(bounds.left, closeTo(0, 0.5));
      expect(bounds.right, lessThan(size.width));
    });

    testWidgets('a value that comes back while its chip leaves takes it back', (
      tester,
    ) async {
      await tester.pumpWidget(_Harness(key: _harnessKey, initial: ['design']));
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Remove Design'));
      await tester.pump();
      await _advance(tester, 40);
      expect(_leaving('design'), findsOneWidget);

      _harnessKey.currentState!.set(const ['design']);
      await tester.pump();
      expect(_leaving('design'), findsNothing);
      expect(_token('design'), findsOneWidget);
      expect(_chipText('Design'), findsOneWidget);
      // It enters again from its faded-out start.
      await _advance(tester, 16);
      expect(_chipOpacity(tester, 'Design'), lessThan(1));
      await _advance(tester, 1200);
      expect(_chipOpacity(tester, 'Design'), 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('removing several chips quickly leaves each one a wipe', (
      tester,
    ) async {
      await tester.pumpWidget(
        _Harness(
          key: _harnessKey,
          initial: ['design', 'engineering', 'product'],
        ),
      );
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Remove Design'));
      await tester.pump();
      await _advance(tester, 16);
      await tester.tap(find.bySemanticsLabel('Remove Engineering'));
      await tester.pump();
      expect(_leaving('design'), findsOneWidget);
      expect(_leaving('engineering'), findsOneWidget);
      await _advance(tester, 400);
      expect(_leaving('design'), findsNothing);
      expect(_leaving('engineering'), findsNothing);
      expect(_chipText('Product'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('disposing mid animation does not throw', (tester) async {
      await tester.pumpWidget(_Harness(key: _harnessKey, initial: ['design']));
      await tester.pump();
      _harnessKey.currentState!.set(const ['design', 'engineering']);
      await _advance(tester, 40);
      await tester.tap(find.bySemanticsLabel('Remove Design'));
      await _advance(tester, 40);
      await tester.pumpWidget(const SizedBox());
      await _advance(tester, 400);
      expect(tester.takeException(), isNull);
    });

    testWidgets('reduced motion removes at once and does not wipe', (
      tester,
    ) async {
      await tester.pumpWidget(
        _Harness(key: _harnessKey, initial: ['design'], reduce: true),
      );
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Remove Design'));
      await tester.pump();
      expect(_leaving('design'), findsNothing);
      expect(_chipText('Design'), findsNothing);
    });
  });

  group('re-flow', () {
    testWidgets('a chip that wraps glides from where it was in the field', (
      tester,
    ) async {
      await tester.pumpWidget(
        _Harness(
          key: _harnessKey,
          initial: ['design', 'engineering', 'product'],
          width: 200,
        ),
      );
      await tester.pump();
      await _advance(tester, 800);
      // In the field, not on screen: the field is centred, so it moves itself
      // when it loses a line, and its chips move with it.
      Offset inField() =>
          tester.getTopLeft(_chipText('Engineering')) -
          tester.getTopLeft(find.byType(BeuiMultiSelect));
      final before = inField();
      await tester.tap(find.bySemanticsLabel('Remove Design'));
      await tester.pump();
      // The first frame draws it where it was, then it glides.
      final first = inField();
      expect(first.dx, closeTo(before.dx, 1));
      expect(first.dy, closeTo(before.dy, 1));

      await _advance(tester, 1200);
      final settled = inField();
      expect(settled, isNot(before));
    });

    testWidgets('chips that are there do not glide on their first frame', (
      tester,
    ) async {
      await tester.pumpWidget(
        _Harness(key: _harnessKey, initial: ['design', 'engineering']),
      );
      await tester.pump();
      final first = tester.getTopLeft(_chipText('Engineering'));
      await _advance(tester, 16);
      expect(tester.getTopLeft(_chipText('Engineering')), first);
    });

    testWidgets('reduced motion re-flows at once', (tester) async {
      await tester.pumpWidget(
        _Harness(
          key: _harnessKey,
          initial: ['design', 'engineering', 'product'],
          width: 200,
          reduce: true,
        ),
      );
      await tester.pump();
      final before = tester.getTopLeft(_chipText('Engineering'));
      await tester.tap(find.bySemanticsLabel('Remove Design'));
      await tester.pump();
      final after = tester.getTopLeft(_chipText('Engineering'));
      expect(after, isNot(before));
      await _advance(tester, 16);
      expect(tester.getTopLeft(_chipText('Engineering')), after);
    });
  });

  group('chip geometry', () {
    testWidgets(
      'chip is 28 high with 10px ends and a 20px X that sits 6px in',
      (tester) async {
        await tester.pumpWidget(
          _Harness(key: _harnessKey, initial: ['design']),
        );
        await tester.pumpAndSettle();
        final chip = tester.getRect(_token('design'));
        expect(chip.height, 28);
        final label = tester.getTopLeft(_chipText('Design'));
        expect(label.dx - chip.left, 10);

        final boxes = tester
            .renderObjectList<RenderBox>(
              find.descendant(
                of: _token('design'),
                matching: find.byType(DecoratedBox),
              ),
            )
            .where((box) => box.size == const Size(20, 20))
            .toList();
        expect(boxes, isNotEmpty);
        final button =
            boxes.first.localToGlobal(Offset.zero) & boxes.first.size;
        // The X ends 6px inside the right edge: the 10px pad less the -mr-1.
        expect(chip.right - button.right, 6);
        expect(button.center.dy, closeTo(chip.center.dy, 0.5));
      },
    );

    testWidgets('a long label may use the whole field and then ellipsizes', (
      tester,
    ) async {
      const long = BeuiMultiSelectOption(
        value: 'long',
        label: 'An extremely long option name that cannot possibly fit here',
      );
      await tester.pumpWidget(
        _Harness(
          key: _harnessKey,
          items: [long],
          initial: ['long'],
          width: 300,
        ),
      );
      await tester.pumpAndSettle();
      final chip = tester.getSize(_token('long'));
      // The trigger's content is the field less 20px of padding and 24px of
      // chevron; the chip takes that line and no more.
      expect(chip.width, greaterThan(180));
      expect(chip.width, lessThanOrEqualTo(300));
      expect(
        tester.widget<Text>(_chipText(long.label)).overflow,
        TextOverflow.ellipsis,
      );
    });

    testWidgets('the X is a button: tap, Enter and Space remove the chip', (
      tester,
    ) async {
      await tester.pumpWidget(
        _Harness(key: _harnessKey, initial: ['design', 'engineering']),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Remove Design'));
      await tester.pumpAndSettle();
      expect(_harnessKey.currentState!.values, ['engineering']);
    });

    testWidgets('disabled field: the X does nothing', (tester) async {
      await tester.pumpWidget(
        _Harness(key: _harnessKey, initial: ['design'], disabled: true),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Remove Design'));
      await tester.pumpAndSettle();
      expect(_harnessKey.currentState!.values, ['design']);
    });
  });

  group('row text', () {
    /// The colour the row's text is drawn in now, which is animated.
    Color rowColor(WidgetTester tester, String label) {
      final text = tester.widget<RichText>(
        find
            .descendant(
              of: find.byType(BeuiMultiSelectList),
              matching: find.descendant(
                of: find.text(label),
                matching: find.byType(RichText),
              ),
            )
            .first,
      );
      return text.text.style!.color!;
    }

    testWidgets('a pointer moves the highlight and the text fades over 150ms', (
      tester,
    ) async {
      final colors = BeuiColors.light();
      await tester.pumpWidget(_Harness(key: _harnessKey, initial: const []));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      expect(rowColor(tester, 'Design'), colors.foreground);
      expect(rowColor(tester, 'Engineering'), colors.mutedForeground);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(find.text('Engineering').last));
      await tester.pump();
      await _advance(tester, 40);
      expect(rowColor(tester, 'Engineering'), isNot(colors.mutedForeground));
      expect(rowColor(tester, 'Engineering'), isNot(colors.foreground));

      await _advance(tester, 300);
      expect(rowColor(tester, 'Engineering'), colors.foreground);
      expect(rowColor(tester, 'Design'), colors.mutedForeground);
    });

    testWidgets('a key moves the highlight and the text at once', (
      tester,
    ) async {
      final colors = BeuiColors.light();
      await tester.pumpWidget(_Harness(key: _harnessKey, initial: const []));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await _advance(tester, 16);
      expect(rowColor(tester, 'Engineering'), colors.foreground);
      expect(rowColor(tester, 'Design'), colors.mutedForeground);
    });
  });

  group('remove button', () {
    testWidgets('hover fills foreground at 10% and turns the X foreground', (
      tester,
    ) async {
      await tester.pumpWidget(_Harness(key: _harnessKey, initial: ['design']));
      await tester.pumpAndSettle();
      final colors = BeuiColors.light();

      // The round fill, not the chip's own muted background.
      Color? fill() => tester
          .widgetList<DecoratedBox>(
            find.descendant(
              of: _token('design'),
              matching: find.byType(DecoratedBox),
            ),
          )
          .map((w) => w.decoration)
          .whereType<BoxDecoration>()
          .where((d) => d.shape == BoxShape.circle && d.color != null)
          .map((d) => d.color!)
          .firstOrNull;
      Color glyph() => tester
          .widget<Icon>(
            find.descendant(of: _token('design'), matching: find.byType(Icon)),
          )
          .color!;

      expect(fill()!.a, 0);
      expect(glyph(), colors.mutedForeground);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      // Over the X itself: the drawn icon, not a guess from the chip's middle.
      await mouse.moveTo(
        tester.getCenter(
          find.descendant(of: _token('design'), matching: find.byType(Icon)),
        ),
      );
      await tester.pump();
      await _advance(tester, 40);
      expect(fill()!.a, greaterThan(0));
      expect(fill()!.a, lessThan(.1));

      await _advance(tester, 300);
      expect(fill()!.a, closeTo(.1, 0.005));
      expect(fill()!.r, colors.foreground.r);
      expect(glyph(), colors.foreground);
    });

    testWidgets('keyboard focus shows the 2px ring; a tap does not', (
      tester,
    ) async {
      await tester.pumpWidget(_Harness(key: _harnessKey, initial: ['design']));
      await tester.pumpAndSettle();
      bool ringed() => tester
          .widgetList<DecoratedBox>(
            find.descendant(
              of: _token('design'),
              matching: find.byType(DecoratedBox),
            ),
          )
          .map((w) => w.decoration)
          .whereType<BoxDecoration>()
          .any((d) => d.border != null && d.shape == BoxShape.circle);

      // Tab from the field lands on the chip's X, the field's previous stop.
      await tester.tap(
        find.descendant(
          of: find.byType(BeuiMultiSelectTrigger),
          matching: find.byType(TextField),
        ),
      );
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(ringed(), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(_harnessKey.currentState!.values, isEmpty);
    });

    testWidgets('Space removes the focused chip too', (tester) async {
      await tester.pumpWidget(_Harness(key: _harnessKey, initial: ['design']));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BeuiMultiSelectTrigger),
          matching: find.byType(TextField),
        ),
      );
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(_harnessKey.currentState!.values, isEmpty);
    });
  });

  testWidgets('scrolling the page does not send the chips flying', (
    tester,
  ) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    var hue = 0;
    late StateSetter repaint;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
        home: Scaffold(
          body: SingleChildScrollView(
            controller: scroll,
            child: StatefulBuilder(
              builder: (context, setState) {
                repaint = setState;
                return Column(
                  children: [
                    SizedBox(height: 300, child: Text('$hue')),
                    const SizedBox(
                      width: 340,
                      child: BeuiMultiSelect(
                        items: _items,
                        defaultValue: ['design', 'product'],
                      ),
                    ),
                    const SizedBox(height: 1200),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Offset gap() =>
        tester.getTopLeft(find.text('Design')) -
        tester.getTopLeft(find.byType(BeuiMultiSelect));
    final rest = gap();
    scroll.jumpTo(200);
    repaint(() => hue++);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect((gap() - rest).distance, lessThan(0.1));
    }
  });

  testWidgets('a dialog that measures its content can hold the field', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
        home: const Scaffold(
          body: AlertDialog(
            content: SizedBox(
              width: 300,
              child: IntrinsicHeight(
                child: BeuiMultiSelect(
                  items: _items,
                  defaultValue: ['design', 'engineering', 'product'],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
