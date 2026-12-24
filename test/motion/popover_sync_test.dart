import 'package:beui/beui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

Future<void> _frames(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// Opacity of the panel's content layer, the `Opacity` above its text.
double _panelOpacity(WidgetTester tester) => tester
    .widget<Opacity>(
      find
          .ancestor(of: find.text('Panel'), matching: find.byType(Opacity))
          .first,
    )
    .opacity;

const _trigger = ValueKey('trigger');

/// Hover callbacks from `FocusableActionDetector` only fire in traditional
/// highlight mode. The test default is touch, which a desktop pointer never
/// leaves for a hover popover, so switch and restore it.
void _traditionalHighlight() {
  FocusManager.instance.highlightStrategy =
      FocusHighlightStrategy.alwaysTraditional;
  addTearDown(
    () => FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.automatic,
  );
}

void main() {
  testWidgets('a pointer waits 100ms before a hover popover opens', (
    tester,
  ) async {
    _traditionalHighlight();
    final opens = <bool>[];
    await tester.pumpWidget(
      beuiTestApp(
        BeuiPopover(
          trigger: BeuiPopoverTrigger.hover,
          onOpenChange: opens.add,
          content: const Text('Panel'),
          child: SizedBox(
            key: _trigger,
            width: 80,
            height: 40,
            child: DecoratedBox(
              decoration: BoxDecoration(color: Color(0x00000000)),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    await gesture.moveTo(tester.getCenter(find.byKey(_trigger)));
    await _frames(tester, 60);
    expect(opens, isEmpty, reason: 'still inside the intent delay');
    await _frames(tester, 80);
    expect(opens, [true]);
    await gesture.removePointer();
  });

  testWidgets(
    'a pointer that passes straight through never opens a hover popover',
    (tester) async {
      _traditionalHighlight();
      final opens = <bool>[];
      await tester.pumpWidget(
        beuiTestApp(
          BeuiPopover(
            trigger: BeuiPopoverTrigger.hover,
            onOpenChange: opens.add,
            content: const Text('Panel'),
            child: SizedBox(
              key: _trigger,
              width: 80,
              height: 40,
              child: DecoratedBox(
                decoration: BoxDecoration(color: Color(0x00000000)),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      final centre = tester.getCenter(find.byKey(_trigger));
      await gesture.moveTo(centre);
      await _frames(tester, 50);
      await gesture.moveTo(const Offset(700, 560));
      await _frames(tester, 300);
      expect(opens, isEmpty);
      await gesture.removePointer();
    },
  );

  testWidgets('keyboard focus opens a hover popover at once', (tester) async {
    final focus = FocusNode();
    final opens = <bool>[];
    addTearDown(focus.dispose);
    await tester.pumpWidget(
      beuiTestApp(
        BeuiPopover(
          trigger: BeuiPopoverTrigger.hover,
          onOpenChange: opens.add,
          content: const Text('Panel'),
          child: ElevatedButton(
            focusNode: focus,
            onPressed: () {},
            child: const Text('Go'),
          ),
        ),
      ),
    );
    await tester.pump();
    focus.requestFocus();
    // The focus callback runs in the same frame: no intent delay.
    await tester.pump();
    expect(opens, [true]);
  });

  testWidgets(
    'Escape inside a modal closes the popover and leaves the modal open',
    (tester) async {
      var modalDismissals = 0;
      await tester.pumpWidget(
        beuiTestApp(
          BeuiOverlay(
            open: true,
            barrier: false,
            onDismiss: () => modalDismissals++,
            overlayBuilder: (context, animation, link) => Center(
              child: BeuiPopover(
                defaultOpen: true,
                content: const Text('Panel'),
                child: SizedBox(
                  key: _trigger,
                  width: 80,
                  height: 40,
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: Color(0x00000000)),
                  ),
                ),
              ),
            ),
            child: const SizedBox.shrink(),
          ),
        ),
      );
      await _frames(tester, 400);
      expect(find.text('Panel'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _frames(tester, 400);
      expect(find.text('Panel'), findsNothing);
      expect(modalDismissals, 0, reason: 'only the popover is innermost');

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(modalDismissals, 1);
    },
  );

  testWidgets('reduced motion fades the panel in and out instead of morphing', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        reduce: true,
        BeuiPopover(
          content: const Text('Panel'),
          child: SizedBox(
            key: _trigger,
            width: 80,
            height: 40,
            child: DecoratedBox(
              decoration: BoxDecoration(color: Color(0x00000000)),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(_trigger));
    await tester.pump();
    await tester.pump(); // the overlay mounts the panel a frame later
    // The first frame is not yet opaque: a fade, not a snap.
    expect(_panelOpacity(tester), lessThan(1));
    await _frames(tester, 75);
    final mid = _panelOpacity(tester);
    expect(mid, greaterThan(0.2));
    expect(mid, lessThan(1));
    await _frames(tester, 200);
    expect(_panelOpacity(tester), 1);

    // Closing fades out over 120ms, and the panel is gone once it has.
    await tester.tap(find.byKey(_trigger));
    await tester.pump();
    await _frames(tester, 48);
    expect(find.text('Panel'), findsOneWidget, reason: 'still fading out');
    expect(_panelOpacity(tester), lessThan(1));
    await _frames(tester, 200);
    expect(find.text('Panel'), findsNothing);
  });

  testWidgets(
    'disposing a hover popover mid intent delay leaves no timer behind',
    (tester) async {
      _traditionalHighlight();
      await tester.pumpWidget(
        beuiTestApp(
          BeuiPopover(
            trigger: BeuiPopoverTrigger.hover,
            content: const Text('Panel'),
            child: SizedBox(
              key: _trigger,
              width: 80,
              height: 40,
              child: DecoratedBox(
                decoration: BoxDecoration(color: Color(0x00000000)),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      await gesture.moveTo(tester.getCenter(find.byKey(_trigger)));
      await _frames(tester, 40);
      // The open timer is still pending here. Dispose must cancel it, or the
      // test fails for a pending timer.
      await tester.pumpWidget(const SizedBox());
      await gesture.removePointer();
      await _frames(tester, 200);
    },
  );
}
