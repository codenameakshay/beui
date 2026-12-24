import 'package:beui/beui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

/// Real 16ms frames, enough for the zero-delay timer, the portal and the
/// placement. An instant label is fully opaque after them; a 180ms fade is not.
Future<void> _settleFrames(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// The label's own opacity, from the `Opacity` wrapping its surface.
double _labelOpacity(WidgetTester tester, String text) {
  final opacity = tester.widget<Opacity>(
    find.ancestor(of: find.text(text), matching: find.byType(Opacity)).first,
  );
  return opacity.opacity;
}

Future<TestGesture> _mouseAt(WidgetTester tester, Offset at) async {
  final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await gesture.addPointer(location: Offset.zero);
  await gesture.moveTo(at);
  await tester.pump();
  return gesture;
}

void main() {
  testWidgets('keyboard focus shows the label at once, without a fade', (
    tester,
  ) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(
      beuiTestApp(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            BeuiTooltip(
              content: const Text('Shortcut'),
              // A cold hover delay would normally hold the label back.
              delay: const Duration(seconds: 5),
              child: ElevatedButton(
                focusNode: focus,
                onPressed: () {},
                child: const Text('Save'),
              ),
            ),
          ],
        ),
      ),
    );
    await tester.pump();
    focus.requestFocus();
    // No fade to wait out: the label is fully opaque within these frames.
    await _settleFrames(tester);
    expect(find.text('Shortcut'), findsOneWidget);
    expect(_labelOpacity(tester, 'Shortcut'), 1);
    // Leaving the button by the keyboard closes it without a fade either.
    focus.unfocus();
    await _settleFrames(tester);
    expect(find.text('Shortcut'), findsNothing);
  });

  testWidgets(
    'a pointer crossing from one warm trigger to the next opens it at once',
    (tester) async {
      await tester.pumpWidget(
        beuiTestApp(
          BeuiTooltipProvider(
            child: Stack(
              children: [
                Positioned(
                  left: 100,
                  top: 300,
                  child: BeuiTooltip(
                    content: const Text('First'),
                    delay: const Duration(milliseconds: 100),
                    child: const SizedBox(width: 80, height: 40),
                  ),
                ),
                Positioned(
                  left: 400,
                  top: 300,
                  child: BeuiTooltip(
                    content: const Text('Second'),
                    delay: const Duration(milliseconds: 100),
                    child: const SizedBox(width: 80, height: 40),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      final gesture = await _mouseAt(tester, const Offset(140, 320));
      // The first label waits out its hover delay.
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump();
      expect(find.text('First'), findsOneWidget);

      // Crossing over: the second label appears in its first frame, no delay.
      await gesture.moveTo(const Offset(440, 320));
      await _settleFrames(tester);
      expect(find.text('Second'), findsOneWidget);
      expect(_labelOpacity(tester, 'Second'), 1);
      expect(find.text('First'), findsNothing);
      await gesture.removePointer();
    },
  );

  testWidgets('an inert anchor takes its label with it and reports the close', (
    tester,
  ) async {
    final changes = <bool>[];
    Widget build({required bool inert}) => beuiTestApp(
      IgnorePointer(
        ignoring: inert,
        child: BeuiTooltip(
          open: true,
          onOpenChange: changes.add,
          content: const Text('Still here'),
          child: const SizedBox(width: 80, height: 40),
        ),
      ),
    );
    await tester.pumpWidget(build(inert: false));
    await tester.pump();
    await tester.pump();
    expect(find.text('Still here'), findsOneWidget);

    await tester.pumpWidget(build(inert: true));
    await tester.pump();
    await tester.pump();
    expect(find.text('Still here'), findsNothing);
    expect(changes, [false]);
  });

  testWidgets(
    'Escape closes a tooltip inside an overlay and leaves the overlay open',
    (tester) async {
      var dismissals = 0;
      await tester.pumpWidget(
        beuiTestApp(
          BeuiOverlay(
            open: true,
            barrier: false,
            onDismiss: () => dismissals++,
            overlayBuilder: (context, animation, link) => Center(
              child: BeuiTooltip(
                defaultOpen: true,
                content: const Text('Inner hint'),
                child: const SizedBox(
                  width: 80,
                  height: 40,
                  child: Text('Anchor'),
                ),
              ),
            ),
            child: const SizedBox.shrink(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('Inner hint'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.pump();
      expect(find.text('Inner hint'), findsNothing);
      expect(dismissals, 0, reason: 'only the innermost layer closes');

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(dismissals, 1);
    },
  );

  testWidgets('a long label wraps within 320px and keeps the 13px radius', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        BeuiTooltip(
          open: true,
          content: const Text(
            'A longer readout that wraps onto a second line, so the surface must cap its width and keep rounded corners.',
          ),
          child: const SizedBox(width: 80, height: 40),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    final surface = tester.getSize(
      find
          .ancestor(
            of: find.textContaining('A longer readout'),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    expect(surface.width, lessThanOrEqualTo(320));
    // Two lines, so the surface is taller than a single pill.
    expect(surface.height, greaterThan(26));
    final box = tester
        .widgetList<DecoratedBox>(find.byType(DecoratedBox))
        .map((w) => w.decoration)
        .whereType<BoxDecoration>()
        .firstWhere((d) => d.borderRadius != null);
    expect(box.borderRadius, BorderRadius.circular(13));
  });

  testWidgets('a single-line label is a 26px pill', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        BeuiTooltip(
          open: true,
          content: const Text('One line'),
          child: const SizedBox(width: 80, height: 40),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    final surface = tester.getSize(
      find
          .ancestor(
            of: find.text('One line'),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    expect(surface.height, 26);
  });

  testWidgets('a hover that is pending when the trigger goes is cancelled', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        BeuiTooltip(
          content: const Text('Never shown'),
          delay: const Duration(milliseconds: 500),
          child: const SizedBox(width: 80, height: 40),
        ),
      ),
    );
    final gesture = await _mouseAt(tester, const Offset(400, 300));
    await tester.pump(const Duration(milliseconds: 100));
    // Tearing down with a timer still running fails the test if dispose misses it.
    await tester.pumpWidget(const SizedBox());
    await gesture.removePointer();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Never shown'), findsNothing);
  });

  testWidgets('a label that closes by keyboard leaves at once', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        BeuiTooltip(
          defaultOpen: true,
          content: const Text('Gone now'),
          child: const SizedBox(width: 80, height: 40),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Gone now'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump();
    expect(find.text('Gone now'), findsNothing);
  });
}
