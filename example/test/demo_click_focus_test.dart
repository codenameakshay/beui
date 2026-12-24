// A focus outline is for the keyboard. Clicking something with a mouse must not
// leave one on it, as `:focus-visible` does not in a browser.
import 'package:beui/beui.dart';
import 'package:beui/src/motion/_focus_ring.dart';
import 'package:beui_example/explorer/catalog.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Outlines that a click should leave: a text field's, as in a browser, and the
/// mark on the end of a selected range.
const _expected = {'password-reveal', 'heat-calendar'};

void main() {
  for (final section in ExploreSection.values) {
    testWidgets('a click leaves no focus outline: ${section.title}', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final bad = <String>[];
      final rings = find.byType(BeuiFocusRing);
      for (final entry in entriesFor(section)) {
        if (entry.slug.endsWith('-sound')) continue;
        if (_expected.contains(entry.slug)) continue;
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey(entry.slug),
            theme: ThemeData(
              fontFamily: 'Geist',
              extensions: [
                BeuiColors.of(BeuiColorTheme.defaultMono, Brightness.light),
              ],
            ),
            home: Scaffold(
              body: Center(child: Builder(builder: entry.builder)),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 400));
        final count = rings.evaluate().length.clamp(0, 12);
        for (var i = 0; i < count; i++) {
          if (i >= rings.evaluate().length) break;
          final box = tester.getRect(rings.at(i));
          if (!(Offset.zero & const Size(900, 2400)).contains(box.center)) {
            continue;
          }
          await tester.tapAt(box.center, kind: PointerDeviceKind.mouse);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));
          final lit = tester
              .widgetList<BeuiFocusRing>(rings)
              .where((ring) => ring.focused)
              .length;
          if (lit > 0) {
            bad.add('${entry.slug} #$i');
            break;
          }
        }
        while (tester.takeException() != null) {}
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 30));
      while (tester.takeException() != null) {}
      expect(bad, isEmpty);
    });
  }
}
