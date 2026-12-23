import 'package:beui/beui.dart';
import 'package:beui/src/motion/_anchored_panel.dart';
import 'package:beui/src/motion/_disclosure.dart';
import 'package:beui/src/motion/_press_target.dart';
import 'package:beui/src/motion/_clip_resize_frame.dart';
import 'package:beui/src/motion/_corner_morph.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

void main() {
  testWidgets('a press target is one focusable, named button', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(
        BeuiPressTarget(
          label: 'Go',
          onActivate: (_) {},
          builder: (context, state) => const SizedBox.square(dimension: 48),
        ),
      ),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Go')),
      isSemantics(
        label: 'Go',
        isButton: true,
        isEnabled: true,
        isFocusable: true,
        hasTapAction: true,
        hasFocusAction: true,
      ),
    );
    handle.dispose();
  });

  testWidgets('a closed disclosure is out of the tab order', (tester) async {
    final hidden = FocusNode(debugLabel: 'hidden');
    addTearDown(hidden.dispose);
    Widget app({required bool open}) => beuiTestApp(
      BeuiAgentDisclosureInternal(
        open: open,
        child: TextButton(
          focusNode: hidden,
          onPressed: () {},
          child: const Text('Hidden'),
        ),
      ),
    );
    await tester.pumpWidget(app(open: false));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(hidden.hasFocus, isFalse);
    await tester.pumpWidget(app(open: true));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(hidden.hasFocus, isTrue);
    await tester.pumpWidget(app(open: false));
    await tester.pumpAndSettle();
    expect(hidden.hasFocus, isFalse);
  });

  testWidgets('a corner morph turned round mid-way does not jump', (
    tester,
  ) async {
    final c = AnimationController(
      vsync: tester,
      duration: beuiCornerMorphIn,
      reverseDuration: beuiCornerMorphOut,
    );
    addTearDown(c.dispose);
    await tester.pumpWidget(
      beuiTestApp(
        BeuiCornerMorph(
          animation: c,
          child: const SizedBox(width: 200, height: 100),
        ),
      ),
    );
    double shown() {
      final clip = tester.widget<ClipRRect>(
        find.descendant(
          of: find.byType(BeuiCornerMorph),
          matching: find.byType(ClipRRect),
        ),
      );
      return clip.clipper!.getClip(const Size(200, 100)).width;
    }

    c.forward();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    var before = shown();
    expect(before, inExclusiveRange(60, 199));
    c.reverse();
    await tester.pump();
    expect(shown(), closeTo(before, 1));
    await tester.pump(const Duration(milliseconds: 20));
    before = shown();
    c.forward();
    await tester.pump();
    expect(shown(), closeTo(before, 1));
    await tester.pumpAndSettle();
    expect(shown(), 200);
    c.reverse();
    await tester.pumpAndSettle();
    expect(shown(), closeTo(16, 0.01));
  });

  testWidgets('a panel sits at the painted edge of a scaled trigger', (
    tester,
  ) async {
    final trigger = GlobalKey();
    await tester.pumpWidget(
      beuiTestApp(
        Transform.scale(
          scale: 0.5,
          child: BeuiOverlay(
            open: true,
            overlayBuilder: (context, animation, link) => BeuiAnchoredPanel(
              anchorKey: trigger,
              builder: (context, spot) =>
                  const SizedBox(key: ValueKey('panel'), width: 90, height: 60),
            ),
            child: SizedBox(key: trigger, width: 200, height: 80),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final edge = tester.getRect(find.byKey(trigger));
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('panel'))),
      edge.bottomLeft + const Offset(0, 8),
    );
  });

  testWidgets('a clip frame can be measured without being laid out', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiClipResizeFrame(child: SizedBox(width: 80, height: 40)),
      ),
    );
    final box = tester.renderObject<RenderBox>(
      find.byType(BeuiClipResizeFrame),
    );
    expect(box.getDryLayout(const BoxConstraints(maxWidth: 200)).height, 42);
    expect(tester.takeException(), isNull);
  });
}
