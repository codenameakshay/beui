import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

Future<void> _frames(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// A controlled morph popover whose trigger is a button, so the keyboard can
/// open it, as a real consumer would wire it.
class _Harness extends StatefulWidget {
  const _Harness({
    required this.triggerFocus,
    required this.chooseFocus,
    required this.otherFocus,
  });

  final FocusNode triggerFocus;
  final FocusNode chooseFocus;
  final FocusNode otherFocus;

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  bool open = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        BeuiMorphPopover(
          open: open,
          onOpenChange: (v) => setState(() => open = v),
          content: SizedBox(
            width: 160,
            height: 40,
            child: ElevatedButton(
              focusNode: widget.chooseFocus,
              onPressed: () => setState(() => open = false),
              child: const Text('Choose'),
            ),
          ),
          child: ElevatedButton(
            focusNode: widget.triggerFocus,
            onPressed: () => setState(() => open = !open),
            child: const Text('Trigger'),
          ),
        ),
        const SizedBox(height: 300),
        TextButton(
          focusNode: widget.otherFocus,
          onPressed: () {},
          child: const Text('Other'),
        ),
      ],
    );
  }
}

void main() {
  testWidgets('Escape hands focus back to the trigger', (tester) async {
    final trigger = FocusNode();
    final choose = FocusNode();
    final other = FocusNode();
    addTearDown(() {
      trigger.dispose();
      choose.dispose();
      other.dispose();
    });
    await tester.pumpWidget(
      beuiTestApp(
        _Harness(triggerFocus: trigger, chooseFocus: choose, otherFocus: other),
      ),
    );
    trigger.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _frames(tester, 600);
    expect(find.text('Choose'), findsOneWidget);
    expect(trigger.hasFocus, isFalse, reason: 'focus moved into the panel');

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await _frames(tester, 400);
    expect(find.text('Choose'), findsNothing);
    expect(trigger.hasFocus, isTrue);
  });

  testWidgets('choosing something inside hands focus back to the trigger', (
    tester,
  ) async {
    final trigger = FocusNode();
    final choose = FocusNode();
    final other = FocusNode();
    addTearDown(() {
      trigger.dispose();
      choose.dispose();
      other.dispose();
    });
    await tester.pumpWidget(
      beuiTestApp(
        _Harness(triggerFocus: trigger, chooseFocus: choose, otherFocus: other),
      ),
    );
    trigger.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _frames(tester, 600);

    choose.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _frames(tester, 400);
    expect(find.text('Choose'), findsNothing);
    expect(trigger.hasFocus, isTrue);
  });

  testWidgets('a press outside on another control keeps focus there', (
    tester,
  ) async {
    final trigger = FocusNode();
    final choose = FocusNode();
    final other = FocusNode();
    addTearDown(() {
      trigger.dispose();
      choose.dispose();
      other.dispose();
    });
    await tester.pumpWidget(
      beuiTestApp(
        _Harness(triggerFocus: trigger, chooseFocus: choose, otherFocus: other),
      ),
    );
    trigger.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _frames(tester, 600);

    await tester.tap(find.text('Other'));
    await _frames(tester, 400);
    expect(find.text('Choose'), findsNothing);
    expect(
      trigger.hasFocus,
      isFalse,
      reason: 'the press outside moved focus to the other control',
    );
  });

  testWidgets(
    'the focus ring shows only for keyboard focus, inset within the border',
    (tester) async {
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      addTearDown(
        () => FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.automatic,
      );
      final trigger = FocusNode();
      final choose = FocusNode();
      final other = FocusNode();
      addTearDown(() {
        trigger.dispose();
        choose.dispose();
        other.dispose();
      });
      await tester.pumpWidget(
        beuiTestApp(
          _Harness(
            triggerFocus: trigger,
            chooseFocus: choose,
            otherFocus: other,
          ),
        ),
      );
      trigger.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _frames(tester, 600);

      bool isRing(Widget w) =>
          w is DecoratedBox &&
          w.decoration is BoxDecoration &&
          (w.decoration as BoxDecoration).border?.top.width == 2;
      final ring = find.byWidgetPredicate(isRing);
      expect(ring, findsOneWidget);
      // Inset by the 1px border, so the clip never cuts it: the ring sits inside
      // the panel's bounds, one pixel in from each edge.
      // The panel is the 160x40 content box; the ring is that box less the border.
      final panel = tester.getRect(
        find.widgetWithText(ElevatedButton, 'Choose'),
      );
      expect(tester.getRect(ring), panel.deflate(1));

      // Focus that did not come from the keyboard shows no ring.
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTouch;
      await tester.pump();
      await _frames(tester, 100);
      expect(find.byWidgetPredicate(isRing), findsNothing);
    },
  );
}
