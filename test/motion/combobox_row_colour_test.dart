import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:beui/src/motion/combobox.dart';
import 'package:beui/src/theme/beui_colors.dart';
import 'package:beui/src/theme/beui_text_theme.dart';

Widget _app() => MaterialApp(
  theme: BeuiTextTheme.trackingNormal(
    ThemeData.light().copyWith(
      extensions: <ThemeExtension<dynamic>>[BeuiColors.light()],
    ),
  ),
  home: Scaffold(
    body: Center(
      child: SizedBox(
        width: 260,
        child: BeuiCombobox(
          defaultOpen: true,
          trigger: const BeuiComboboxTrigger(
            child: BeuiComboboxInput(label: 'Search fruits'),
          ),
          content: const BeuiComboboxContent(
            child: BeuiComboboxList(
              ariaLabel: 'Fruits',
              children: <Widget>[
                BeuiComboboxItem(
                  value: 'apple',
                  textValue: 'Apple',
                  child: Text('Apple'),
                ),
                BeuiComboboxItem(
                  value: 'banana',
                  textValue: 'Banana',
                  child: Text('Banana'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  ),
);

/// Steps frames of 16ms, as the harness requires.
Future<void> _advance(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// The colour the row's text is drawn in now. The row's
/// [AnimatedDefaultTextStyle] holds the target; the text carries the
/// animated value.
Color _rowColor(WidgetTester tester, String label) {
  final text = tester.widget<RichText>(
    find
        .descendant(of: find.text(label), matching: find.byType(RichText))
        .first,
  );
  return text.text.style!.color!;
}

void main() {
  final colors = BeuiColors.light();

  testWidgets(
    'a pointer glides the highlight and the row colour fades over 150ms',
    (tester) async {
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
      expect(_rowColor(tester, 'Apple'), colors.foreground);
      expect(_rowColor(tester, 'Banana'), colors.mutedForeground);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(find.text('Banana')));
      await tester.pump();
      await _advance(tester, 40);
      final mid = _rowColor(tester, 'Banana');
      expect(mid, isNot(colors.mutedForeground));
      expect(mid, isNot(colors.foreground));

      await _advance(tester, 300);
      expect(_rowColor(tester, 'Banana'), colors.foreground);
      expect(_rowColor(tester, 'Apple'), colors.mutedForeground);
    },
  );

  testWidgets('a key moves the highlight and the row colour at once', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    expect(_rowColor(tester, 'Apple'), colors.foreground);

    await tester.tap(find.byType(TextField));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await _advance(tester, 16);
    expect(_rowColor(tester, 'Banana'), colors.foreground);
    expect(_rowColor(tester, 'Apple'), colors.mutedForeground);
  });
}
