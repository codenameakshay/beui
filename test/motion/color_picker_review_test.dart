// Regressions found by picking dark colors, grays and hues by keyboard, and by
// opening the panel near the edge of the screen.
import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _body = Column(
  mainAxisSize: MainAxisSize.min,
  children: [
    BeuiColorPickerArea(),
    SizedBox(height: 12),
    BeuiColorPickerHue(),
    SizedBox(height: 12),
    BeuiColorPickerAlpha(),
  ],
);

Widget _app(Widget child) => MaterialApp(
  theme: ThemeData(extensions: [BeuiColors.light()]),
  home: Scaffold(
    body: Center(child: SizedBox(width: 288, child: child)),
  ),
);

Future<void> _settle(WidgetTester tester, [int ms = 400]) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Future<void> _press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await _settle(tester, 48);
}

void main() {
  testWidgets('arrow steps add up on a dark color', (tester) async {
    final changes = <String>[];
    await tester.pumpWidget(
      _app(
        BeuiColorPicker(
          defaultValue: '#101820',
          onChanged: changes.add,
          child: _body,
        ),
      ),
    );
    await _press(tester, LogicalKeyboardKey.tab);
    for (var i = 0; i < 12; i++) {
      await _press(tester, LogicalKeyboardKey.arrowRight);
    }
    // 50% to 62% saturation at 13% brightness.
    expect(changes.last, '#0c1620');
  });

  testWidgets('passing through black keeps the hue, controlled or not', (
    tester,
  ) async {
    for (final controlled in [false, true]) {
      var color = '#0000ff';
      await tester.pumpWidget(
        _app(
          StatefulBuilder(
            key: ValueKey(controlled),
            builder: (context, setState) => BeuiColorPicker(
              value: controlled ? color : null,
              defaultValue: color,
              onChanged: (value) => setState(() => color = value),
              child: _body,
            ),
          ),
        ),
      );
      await _press(tester, LogicalKeyboardKey.tab);
      // Page Up and Page Down move the brightness by 10.
      await _press(tester, LogicalKeyboardKey.pageDown);
      expect(color, '#0000e6');
      for (var i = 0; i < 9; i++) {
        await _press(tester, LogicalKeyboardKey.pageDown);
      }
      expect(color, '#000000');
      for (var i = 0; i < 10; i++) {
        await _press(tester, LogicalKeyboardKey.pageUp);
      }
      expect(color, '#0000ff', reason: 'controlled: $controlled');
    }
  });

  testWidgets('End on the hue rail stays at its end', (tester) async {
    final changes = <String>[];
    await tester.pumpWidget(
      _app(
        BeuiColorPicker(
          defaultValue: '#00ff00',
          onChanged: changes.add,
          child: _body,
        ),
      ),
    );
    await _press(tester, LogicalKeyboardKey.tab);
    await _press(tester, LogicalKeyboardKey.tab);
    await _press(tester, LogicalKeyboardKey.end);
    expect(changes.last, '#ff0000');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowLeft);
    await _settle(tester);
    expect(changes.last, '#ff0008', reason: '358 degrees: a held key repeats');
  });

  testWidgets('a refused color snaps back', (tester) async {
    await tester.pumpWidget(
      _app(const BeuiColorPicker(value: '#ff0000', child: _swatched)),
    );
    await tester.tapAt(tester.getCenter(find.byType(BeuiColorPickerArea)));
    await _settle(tester);
    expect(find.widgetWithText(TextField, 'FF0000'), findsOneWidget);
  });

  testWidgets('a constant body follows alpha', (tester) async {
    late StateSetter update;
    var alpha = true;
    await tester.pumpWidget(
      _app(
        StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return BeuiColorPicker(alpha: alpha, child: _body);
          },
        ),
      ),
    );
    update(() => alpha = false);
    await _settle(tester);
    expect(tester.getSize(find.byType(BeuiColorPickerAlpha)).height, 0);
  });

  testWidgets('the panel stays on the screen near the bottom', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(extensions: [BeuiColors.light()]),
        home: const Scaffold(
          body: Align(
            alignment: Alignment.bottomRight,
            child: BeuiColorPicker(
              trigger: BeuiColorPickerTrigger(),
              child: _body,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(BeuiColorPickerTrigger));
    await _settle(tester, 1000);
    final panel = tester.getRect(
      find.byKey(const ValueKey('color-picker-panel-surface')),
    );
    final trigger = tester.getRect(find.byType(BeuiColorPickerTrigger));
    expect(panel.bottom, lessThanOrEqualTo(trigger.top));
    expect(panel.top, greaterThanOrEqualTo(0));
    expect(panel.right, lessThanOrEqualTo(800));
  });
}

const _swatched = Column(
  mainAxisSize: MainAxisSize.min,
  children: [BeuiColorPickerArea(), BeuiColorPickerHex()],
);
