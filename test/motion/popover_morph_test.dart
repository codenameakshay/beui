import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

Widget _app({
  bool? open,
  ValueChanged<bool>? onOpenChange,
  bool defaultOpen = false,
  BeuiMorphPopoverSide side = BeuiMorphPopoverSide.bottom,
  BeuiMorphPopoverAlign align = BeuiMorphPopoverAlign.end,
  bool reduce = false,
}) => beuiTestApp(
  BeuiMorphPopover(
    open: open,
    defaultOpen: defaultOpen,
    onOpenChange: onOpenChange,
    side: side,
    align: align,
    content: const SizedBox(
      width: 180,
      height: 120,
      child: Center(child: Text('Panel body')),
    ),
    child: const SizedBox(
      width: 120,
      height: 40,
      child: Center(child: Text('Trigger')),
    ),
  ),
  reduce: reduce,
);

void main() {
  testWidgets('tap toggles open via onOpenChange (uncontrolled)', (
    tester,
  ) async {
    final changes = <bool>[];
    await tester.pumpWidget(_app(onOpenChange: changes.add));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Trigger'));
    await tester.pumpAndSettle();
    expect(changes.last, isTrue);
    expect(find.text('Panel body'), findsWidgets);
  });

  testWidgets('controlled open renders the panel content', (tester) async {
    await tester.pumpWidget(_app(open: true));
    await tester.pumpAndSettle();
    expect(find.text('Panel body'), findsWidgets);
  });

  testWidgets('Escape closes the popover', (tester) async {
    final changes = <bool>[];
    await tester.pumpWidget(_app(defaultOpen: true, onOpenChange: changes.add));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(changes.last, isFalse);
  });

  testWidgets('motion: the morph scales nothing, the panel keeps its size', (
    tester,
  ) async {
    // Upstream popover-morph.tsx: "Keep the panel and content at their final
    // size ... without scaling". The clip carries the morph, so no Transform.
    await tester.pumpWidget(_app(open: true));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(BeuiMorphPopover),
        matching: find.byType(Transform),
      ),
      findsNothing,
    );
    final opacities = tester.widgetList<Opacity>(
      find.descendant(
        of: find.byType(BeuiMorphPopover),
        matching: find.byType(Opacity),
      ),
    );
    expect(opacities, isNotEmpty);
    for (final o in opacities) {
      expect(o.opacity, 1.0);
    }
  });

  testWidgets('reduced motion drops the scale Transform, keeps opacity', (
    tester,
  ) async {
    await tester.pumpWidget(_app(open: true, reduce: true));
    await tester.pumpAndSettle();
    // Panel still visible (opacity kept)...
    expect(find.text('Panel body'), findsWidgets);
    // ...but the morph's scale Transform is not applied under reduced motion.
    // Transform.scale renders a Transform; without it the panel is un-scaled.
    final transforms = tester.widgetList<Transform>(
      find.descendant(
        of: find.byType(BeuiMorphPopover),
        matching: find.byType(Transform),
      ),
    );
    for (final t in transforms) {
      // No scaling component (identity on the diagonal) under reduced motion.
      expect(t.transform.entry(0, 0), 1.0);
      expect(t.transform.entry(1, 1), 1.0);
    }
  });

  testWidgets('open-state golden', (tester) async {
    await tester.pumpWidget(_app(open: true));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp), // the panel is in the root overlay
      matchesGoldenFile('goldens/beui_popover_morph.png'),
    );
  });
}
