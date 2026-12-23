import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

Widget _app(Widget child, {TextDirection? direction}) => MaterialApp(
  theme: BeuiTextTheme.trackingNormal(
    ThemeData.light().copyWith(
      extensions: <ThemeExtension<dynamic>>[BeuiColors.light()],
    ),
  ),
  home: Scaffold(
    body: Builder(
      builder: (context) => Directionality(
        textDirection: direction ?? TextDirection.ltr,
        child: Center(child: child),
      ),
    ),
  ),
);

Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Future<void> _key(
  WidgetTester tester,
  LogicalKeyboardKey key, {
  int times = 1,
}) async {
  for (var i = 0; i < times; i++) {
    await tester.sendKeyEvent(key);
    await tester.pump();
  }
}

void main() {
  testWidgets('labels override the translated name of a control', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        BeuiColorPicker(
          trigger: const BeuiColorPickerTrigger(),
          defaultOpen: true,
          labels: const {'dialog': 'Couleur', 'hex': 'Code hexa'},
          child: const Column(
            mainAxisSize: MainAxisSize.min,
            children: [BeuiColorPickerHex()],
          ),
        ),
      ),
    );
    await _run(tester, 800);
    expect(find.semantics.byLabel('Couleur'), findsOneWidget);
    expect(find.semantics.byLabel('Code hexa'), findsOneWidget);
    expect(find.semantics.byLabel('Color picker'), findsNothing);
  });

  testWidgets('the panel stays open through an area drag that leaves it', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        BeuiColorPicker(
          trigger: const BeuiColorPickerTrigger(),
          defaultOpen: true,
          child: const Column(
            mainAxisSize: MainAxisSize.min,
            children: [BeuiColorPickerArea()],
          ),
        ),
      ),
    );
    await _run(tester, 800);
    final area = find.bySemanticsLabel('Saturation and brightness');
    final start = tester.getCenter(area);
    final gesture = await tester.startGesture(start);
    // Drag well below the panel, rebuilding the picker on every move.
    for (var i = 0; i < 20; i++) {
      await gesture.moveBy(const Offset(0, 25));
      await tester.pump();
    }
    await gesture.up();
    await _run(tester, 800);
    expect(find.semantics.byLabel('Color picker'), findsOneWidget);
  });

  testWidgets('keyboard moves the hue slider, and the color follows', (
    tester,
  ) async {
    final changes = <String>[];
    await tester.pumpWidget(
      _app(
        BeuiColorPicker(
          defaultValue: '#3478f6',
          onChanged: changes.add,
          child: const Column(
            mainAxisSize: MainAxisSize.min,
            children: [BeuiColorPickerArea(), BeuiColorPickerHue()],
          ),
        ),
      ),
    );
    await _key(tester, LogicalKeyboardKey.tab);
    await _key(tester, LogicalKeyboardKey.tab);
    await _key(tester, LogicalKeyboardKey.arrowRight);
    expect(changes, isNotEmpty);
    expect(changes.last, isNot('#3478f6'));
  });

  testWidgets('Escape drops a half-typed hex and shows the color set', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const BeuiColorPicker(
          defaultValue: '#123456',
          child: BeuiColorPickerHex(),
        ),
      ),
    );
    await tester.tap(find.byType(TextField));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'ab');
    await _key(tester, LogicalKeyboardKey.escape);
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).controller.text,
      '123456',
    );
  });

  testWidgets('a rejected hex is refused and the old color stays', (
    tester,
  ) async {
    final commits = <String>[];
    await tester.pumpWidget(
      _app(
        BeuiColorPicker(
          defaultValue: '#123456',
          onCommit: commits.add,
          child: const BeuiColorPickerHex(),
        ),
      ),
    );
    await tester.tap(find.byType(TextField));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'zz');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(commits, isEmpty);
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).controller.text,
      '123456',
    );
  });

  testWidgets('disposal mid-open is clean', (tester) async {
    await tester.pumpWidget(
      _app(
        BeuiColorPicker(
          trigger: const BeuiColorPickerTrigger(),
          defaultOpen: true,
          child: const Column(
            mainAxisSize: MainAxisSize.min,
            children: [BeuiColorPickerArea()],
          ),
        ),
      ),
    );
    await _run(tester, 160);
    await tester.pumpWidget(_app(const SizedBox()));
    await _run(tester, 800);
    expect(tester.takeException(), isNull);
  });

  testWidgets('text scale 2 in 360px and RTL lay out without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: BeuiTextTheme.trackingNormal(
          ThemeData.light().copyWith(
            extensions: <ThemeExtension<dynamic>>[BeuiColors.light()],
          ),
        ),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: const Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: Center(
                  child: BeuiColorPicker(
                    trigger: BeuiColorPickerTrigger(),
                    defaultOpen: true,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        BeuiColorPickerArea(),
                        BeuiColorPickerHex(),
                        BeuiColorPickerChannels(),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await _run(tester, 800);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a bad hex shakes, and the letters ignore the translation', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiColorPicker(
          labels: {'red': 'Rot', 'green': 'Grün', 'blue': 'Blau'},
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [BeuiColorPickerHex(), BeuiColorPickerChannels()],
          ),
        ),
        width: 320,
      ),
    );
    expect(find.text('R'), findsOneWidget);
    expect(find.text('G'), findsOneWidget);
    final hex = find.byType(TextField).first;
    double left() => tester.getTopLeft(hex).dx;
    final rest = left();
    await tester.enterText(hex, 'zz');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(left(), lessThan(rest));
    await tester.pumpAndSettle();
    expect(left(), rest);
    expect(tester.widget<TextField>(hex).controller!.text, '3478F6');
  });

  testWidgets('presets work from the keyboard and by touch', (tester) async {
    final picked = <String>[];
    await tester.pumpWidget(
      beuiTestApp(
        BeuiColorPicker(
          onCommit: picked.add,
          child: const Row(
            children: [
              BeuiColorPickerPreset(item: BeuiColorPickerPresetItem('#e55656')),
              BeuiColorPickerPreset(item: BeuiColorPickerPresetItem('#65a65a')),
            ],
          ),
        ),
        width: 320,
      ),
    );
    await tester.tap(find.byType(BeuiColorPickerPreset).first);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(picked, ['#e55656', '#65a65a']);
  });
}
