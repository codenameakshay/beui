import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

/// The panels of both popovers live in the root overlay. These cover what that
/// changes: nesting, placement against the trigger, and the keyboard.
void main() {
  Widget popover({
    required bool morph,
    required Widget content,
    required Widget child,
    bool? open,
    bool top = false,
    ValueChanged<bool>? onOpenChange,
  }) => morph
      ? BeuiMorphPopover(
          open: open,
          onOpenChange: onOpenChange,
          side: top ? BeuiMorphPopoverSide.top : BeuiMorphPopoverSide.bottom,
          content: content,
          child: child,
        )
      : BeuiPopover(
          open: open,
          onOpenChange: onOpenChange,
          side: top ? BeuiPopoverSide.top : BeuiPopoverSide.bottom,
          content: content,
          child: child,
        );
  Widget trigger(String name) =>
      SizedBox(width: 80, height: 40, child: Text(name));
  const panel = ValueKey('panel');

  for (final morph in [false, true]) {
    final name = morph ? 'morph' : 'goo';

    testWidgets('$name: a press in a popover inside it is not outside', (
      tester,
    ) async {
      final outer = <bool>[];
      final inner = <bool>[];
      var hits = 0;
      await tester.pumpWidget(
        beuiTestApp(
          popover(
            morph: morph,
            onOpenChange: outer.add,
            content: SizedBox(
              width: 200,
              height: 90,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: popover(
                  morph: morph,
                  onOpenChange: inner.add,
                  content: SizedBox(
                    width: 150,
                    height: 80,
                    child: TextButton(
                      onPressed: () => hits++,
                      child: const Text('Deep'),
                    ),
                  ),
                  child: trigger('Inner'),
                ),
              ),
            ),
            child: trigger('Outer'),
          ),
        ),
      );
      await tester.tap(find.text('Outer'));
      await pumpFrames(tester, 40);
      await tester.tap(find.text('Inner'));
      await pumpFrames(tester, 40);
      await tester.tap(find.text('Deep'));
      await pumpFrames(tester, 40);
      expect(hits, 1);
      expect(outer, [true]);
      expect(inner, [true]);

      // Escape goes to the innermost one, and only to that one.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await pumpFrames(tester, 40);
      expect(outer, [true]);
      expect(inner, [true, false]);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await pumpFrames(tester, 40);
      expect(outer, [true, false]);
    });

    testWidgets('$name: hangs from the trigger in a wide right-to-left box', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(
          Directionality(
            textDirection: TextDirection.rtl,
            // A stretched box: the trigger sits at its right end.
            child: SizedBox(
              width: 600,
              height: 40,
              child: popover(
                morph: morph,
                content: const SizedBox(key: panel, width: 140, height: 60),
                child: trigger('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await pumpFrames(tester, 40);
      final at = tester.getRect(find.text('Open'));
      final rect = tester.getRect(find.byKey(panel));
      if (morph) {
        expect(rect.right, moreOrLessEquals(at.right));
      } else {
        expect(rect.center.dx, moreOrLessEquals(at.center.dx));
      }
    });

    for (final scale in [0.5, 1.5]) {
      testWidgets('$name: keeps its screen margin at scale $scale', (
        tester,
      ) async {
        await tester.pumpWidget(
          beuiTestApp(
            alignment: Alignment.centerRight,
            Transform.scale(
              scale: scale,
              alignment: Alignment.centerRight,
              child: popover(
                morph: morph,
                content: const SizedBox(key: panel, width: 240, height: 60),
                child: trigger('Open'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await pumpFrames(tester, 40);
        // The goo panel pads its content by 16 and keeps 8 clear; the morph
        // panel pads nothing and keeps 12 clear. Both are scaled.
        final rect = tester.getRect(find.byKey(panel));
        if (morph && scale == 1.5) {
          // End-aligned with the trigger, so the margin moves it inward.
          expect(rect.right, moreOrLessEquals(800 - 12 * scale));
        } else {
          final inset = morph ? 12 : 24;
          expect(rect.right, moreOrLessEquals(800 - inset * scale));
        }
      });
    }

    testWidgets('$name: its text wraps when it opens from a one-line cell', (
      tester,
    ) async {
      const text = 'A note that needs more than one line to be read in full';
      await tester.pumpWidget(
        beuiTestApp(
          BeuiTable<String>(
            data: const ['a'],
            columns: [
              BeuiTableColumn(
                key: 'a',
                header: 'A',
                cell: (_) => popover(
                  morph: morph,
                  open: true,
                  content: const SizedBox(width: 160, child: Text(text)),
                  child: trigger('Open'),
                ),
              ),
            ],
            getRowId: (r, _) => r,
            height: 300,
            rowHeight: 48,
          ),
          width: 500,
        ),
      );
      await pumpFrames(tester, 40);
      // Its size says nothing: the panel sets that.
      final shown = tester.renderObject<RenderParagraph>(find.text(text));
      expect(shown.maxLines, isNull);
      // The panel is measured off stage, and has to come to the same size.
      final all = find.text(text, skipOffstage: false);
      expect(all, findsNWidgets(2));
      expect(tester.getSize(all.first), tester.getSize(all.last));
    });

    testWidgets('$name: Tab goes from the trigger through the panel', (
      tester,
    ) async {
      Widget button(String name) => TextButton(
        focusNode: FocusNode(debugLabel: name),
        onPressed: () {},
        child: Text(name),
      );
      for (final top in [false, true]) {
        var open = false;
        late StateSetter set;
        await tester.pumpWidget(
          beuiTestApp(
            StatefulBuilder(
              key: ValueKey(top),
              builder: (context, setState) {
                set = setState;
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    button('before'),
                    popover(
                      morph: morph,
                      top: top,
                      open: open,
                      onOpenChange: (v) => setState(() => open = v),
                      content: SizedBox(
                        width: 160,
                        height: 120,
                        child: Column(children: [button('p1'), button('p2')]),
                      ),
                      child: button('trigger'),
                    ),
                    // Beside the open panel on the screen.
                    button('after'),
                  ],
                );
              },
            ),
          ),
        );
        set(() => open = true);
        await pumpFrames(tester, 40);
        final order = <String?>[];
        for (var i = 0; i < 4; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          order.add(FocusManager.instance.primaryFocus?.debugLabel);
        }
        expect(order, ['trigger', 'p1', 'p2', 'after'], reason: 'top: $top');
      }
    });
  }

  testWidgets('goo: a panel taller than the screen takes taps to its end', (
    tester,
  ) async {
    var hits = 0;
    await tester.pumpWidget(
      beuiTestApp(
        alignment: Alignment.bottomCenter,
        popover(
          morph: false,
          top: true,
          content: SizedBox(
            width: 140,
            height: 700,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: TextButton(
                onPressed: () => hits++,
                child: const Text('Last'),
              ),
            ),
          ),
          child: trigger('Open'),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await pumpFrames(tester, 40);
    await tester.tap(find.text('Last'), warnIfMissed: false);
    expect(hits, 1);
  });

  testWidgets('goo: an outside press the owner refused is forgotten', (
    tester,
  ) async {
    final focus = FocusNode(debugLabel: 'trigger');
    addTearDown(focus.dispose);
    var open = false;
    var refuse = true;
    late StateSetter set;
    await tester.pumpWidget(
      beuiTestApp(
        StatefulBuilder(
          builder: (context, setState) {
            set = setState;
            return popover(
              morph: false,
              open: open,
              onOpenChange: (v) => setState(() => open = v || refuse),
              content: const SizedBox(width: 100, height: 40),
              child: TextButton(
                focusNode: focus,
                onPressed: () {},
                child: const Text('Open'),
              ),
            );
          },
        ),
      ),
    );
    focus.requestFocus();
    await tester.pump();
    set(() => open = true);
    await pumpFrames(tester, 40);
    await tester.tapAt(const Offset(5, 590));
    await pumpFrames(tester, 5);
    expect(open, isTrue);

    refuse = false;
    set(() => open = false);
    await pumpFrames(tester, 40);
    expect(focus.hasFocus, isTrue, reason: 'the owner closed it, not a press');
  });

  testWidgets('goo: an open popover adds no unnamed stop for a reader', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(
        popover(
          morph: false,
          content: const SizedBox(width: 100, height: 40),
          child: trigger('Open'),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await pumpFrames(tester, 40);
    final unnamed = find.semantics.byPredicate(
      (node) =>
          node.label.isEmpty &&
          node.getSemanticsData().hasAction(SemanticsAction.focus),
    );
    expect(unnamed, findsNothing);
    handle.dispose();
  });
}
