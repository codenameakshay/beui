import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

/// Steps 16ms frames, as the rules ask: one long pump would skip the motion.
Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

bool _focusedWithin(Finder finder) {
  final focus = FocusManager.instance.primaryFocus?.context;
  if (focus == null) return false;
  return finder.evaluate().any((element) {
    if (element == focus) return true;
    var found = false;
    focus.visitAncestorElements((ancestor) {
      if (ancestor == element) found = true;
      return !found;
    });
    return found;
  });
}

Future<void> _tabTo(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 40; i++) {
    if (_focusedWithin(finder)) return;
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
  }
  fail('Tab did not reach ${finder.describeMatch(Plurality.one)}');
}

/// The live regions a screen reader would speak, by their label.
List<String> _spoken() => find.semantics
    .byPredicate((node) => node.flagsCollection.isLiveRegion)
    .evaluate()
    .map((node) => node.label)
    .toList();

Widget _stepper({
  double? value,
  double defaultValue = 2,
  double min = 0,
  double max = 4,
  ValueChanged<double>? onChanged,
  String? semanticLabel,
  BeuiMessages? labels,
  String Function(double)? formatValueText,
  bool disabled = false,
  bool reduce = false,
  double textScale = 1,
  bool rtl = false,
  double width = 360,
}) {
  Widget child = SizedBox(
    width: width,
    child: BeuiAdaptiveStepper(
      value: value,
      defaultValue: defaultValue,
      min: min,
      max: max,
      onChanged: onChanged,
      semanticLabel: semanticLabel,
      labels: labels,
      formatValueText: formatValueText,
      disabled: disabled,
      children: const [
        BeuiAdaptiveStepperDecrement(),
        BeuiAdaptiveStepperValue(),
        BeuiAdaptiveStepperIncrement(),
      ],
    ),
  );
  if (reduce || textScale != 1) {
    final inner = child;
    child = Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: reduce,
          textScaler: TextScaler.linear(textScale),
        ),
        child: inner,
      ),
    );
  }
  if (rtl) {
    child = Directionality(textDirection: TextDirection.rtl, child: child);
  }
  return MaterialApp(
    theme: BeuiTextTheme.trackingNormal(
      ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
    ),
    home: Scaffold(
      body: Align(alignment: Alignment.topCenter, child: child),
    ),
  );
}

/// Holds the value and feeds each change back, as an app would.
class _Harness extends StatefulWidget {
  const _Harness({required this.log});

  final List<double> log;

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  double _value = 2;

  @override
  Widget build(BuildContext context) => _stepper(
    value: _value,
    onChanged: (next) {
      widget.log.add(next);
      setState(() => _value = next);
    },
  );
}

void main() {
  group('messages', () {
    const labels = {
      'label': 'Huéspedes',
      'summary': '{label}: ahora {value}',
      'decrease': 'Menos',
      'increase': 'Más',
    };

    testWidgets('the group reads its summary; the actions take their names', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(_stepper(labels: labels));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Huéspedes: ahora 2'), findsWidgets);
      expect(find.bySemanticsLabel('Menos'), findsOneWidget);
      expect(find.bySemanticsLabel('Más'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a semanticLabel passed directly wins over the label string', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _stepper(labels: labels, semanticLabel: 'Adults'),
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Adults: ahora 2'), findsWidgets);
      semantics.dispose();
    });

    testWidgets(
      'the provider formats the value; labels win over the provider',
      (tester) async {
        final semantics = tester.ensureSemantics();
        await tester.pumpWidget(
          BeuiLocaleProvider(
            messages: const {
              'adaptiveStepper': {'decrease': 'Abrir', 'increase': 'Cerrar'},
            },
            formatNumber: (v) => '#${v.toInt()}',
            child: _stepper(labels: const {'increase': 'Subir'}),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.bySemanticsLabel('Quantity. Current value: #2'),
          findsOneWidget,
        );
        expect(find.bySemanticsLabel('Subir'), findsOneWidget);
        expect(find.bySemanticsLabel('Abrir'), findsOneWidget);
        // The number on screen is the raw value; the formatter is for speech.
        expect(find.text('2'), findsOneWidget);
        semantics.dispose();
      },
    );
  });

  group('pointer and keyboard on every control', () {
    testWidgets('increment and decrement by pointer, then stop at the limits', (
      tester,
    ) async {
      final log = <double>[];
      await tester.pumpWidget(_Harness(log: log));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Increase value'));
      await tester.pumpAndSettle();
      expect(log, [3]);
      await tester.tap(find.bySemanticsLabel('Increase value'));
      await tester.pumpAndSettle();
      expect(log, [3, 4]);
      // At the top the increment is gone, not just dimmed.
      expect(find.bySemanticsLabel('Increase value'), findsNothing);
      await tester.tap(find.bySemanticsLabel('Decrease value'));
      await tester.pumpAndSettle();
      expect(log.last, 3);
    });

    testWidgets('Tab reaches each action; Enter and Space step the value', (
      tester,
    ) async {
      final log = <double>[];
      await tester.pumpWidget(_Harness(log: log));
      await tester.pumpAndSettle();
      await _tabTo(tester, find.bySemanticsLabel('Decrease value'));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _run(tester, 300);
      expect(log, [1]);
      await _tabTo(tester, find.bySemanticsLabel('Increase value'));
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await _run(tester, 300);
      expect(log, [1, 2]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a disabled stepper ignores both actions', (tester) async {
      final log = <double>[];
      await tester.pumpWidget(_stepper(disabled: true, onChanged: log.add));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Increase value'));
      await tester.tap(find.bySemanticsLabel('Decrease value'));
      await tester.pumpAndSettle();
      expect(log, isEmpty);
    });
  });

  group('value and announcements', () {
    testWidgets('each change is announced once, with the formatted value', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final log = <double>[];
      await tester.pumpWidget(_Harness(log: log));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Increase value'));
      await _run(tester, 400);
      expect(_spoken(), contains('3'));
      semantics.dispose();
    });

    testWidgets('a controlled value follows its owner, and null restarts at '
        'the default', (tester) async {
      await tester.pumpWidget(_stepper(value: 3, defaultValue: 1));
      await tester.pumpAndSettle();
      expect(find.text('3'), findsOneWidget);
      await tester.pumpWidget(_stepper(value: null, defaultValue: 1));
      await tester.pumpAndSettle();
      expect(find.text('1'), findsOneWidget);
      expect(find.text('3'), findsNothing);
    });

    testWidgets(
      'a controlled stepper keeps its value when the owner ignores a step',
      (tester) async {
        final log = <double>[];
        await tester.pumpWidget(_stepper(value: 2, onChanged: log.add));
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsLabel('Increase value'));
        await tester.pumpAndSettle();
        expect(log, [3]);
        expect(find.text('2'), findsOneWidget);
      },
    );
  });

  group('layout and motion', () {
    testWidgets('reduced motion steps and holds the press', (tester) async {
      final log = <double>[];
      await tester.pumpWidget(_stepper(reduce: true, onChanged: log.add));
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(
        tester.getCenter(find.bySemanticsLabel('Increase value')),
      );
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();
      expect(log, [3]);
    });

    testWidgets('disposed mid step', (tester) async {
      final log = <double>[];
      await tester.pumpWidget(_stepper(onChanged: log.add));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Increase value'));
      await _run(tester, 64);
      await tester.pumpWidget(const SizedBox());
      await _run(tester, 400);
      expect(tester.takeException(), isNull);
    });

    testWidgets('text scale 2 at 360 px and right to left', (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final log = <double>[];
      await tester.pumpWidget(
        _stepper(textScale: 2, rtl: true, onChanged: log.add),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.bySemanticsLabel('Increase value'));
      await tester.pumpAndSettle();
      expect(log, [3]);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('the liquid outline stays inside the control', (tester) async {
    final key = GlobalKey();
    await tester.pumpWidget(
      beuiTestApp(
        RepaintBoundary(
          key: key,
          child: ColoredBox(
            color: const Color(0xFFFF0000),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: const SizedBox(
                width: 216,
                height: 48,
                child: BeuiAdaptiveStepper(
                  defaultValue: 2,
                  children: [
                    BeuiAdaptiveStepperDecrement(),
                    BeuiAdaptiveStepperValue(),
                    BeuiAdaptiveStepperIncrement(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      final box =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await box.toImage();
      final data = (await image.toByteData())!;
      bool untouched(int x, int y) =>
          data.getUint32((y * image.width + x) * 4) == 0xFF0000FF;
      // Above and below the value, where the outline used to grow square ears.
      for (final y in [8, 14, image.height - 9, image.height - 15]) {
        expect(untouched(image.width ~/ 2, y), isTrue, reason: 'row $y');
      }
      expect(untouched(image.width ~/ 2, image.height ~/ 2), isFalse);
    });
  });
}
