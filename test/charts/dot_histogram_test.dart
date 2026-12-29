import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show PointerDeviceKind, SemanticsRole;

import 'package:beui/beui.dart';
import 'package:beui/src/charts/_xy_parts.dart' show BeuiXYDataTable;
import 'package:beui/src/charts/dot_histogram/model.dart';
import 'package:beui/src/charts/dot_histogram/paint.dart';
import 'package:beui/src/charts/dot_histogram/simulation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show SemanticsNode;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

List<BeuiDotHistogramPoint> _sampleData() => [
  for (var i = 0; i < 60; i++)
    BeuiDotHistogramPoint(
      id: 'day-$i',
      value: (i % 12) - 6.0,
      date: DateTime.utc(2020 + (i % 3), 1, 1).add(Duration(days: i)),
    ),
];

/// One list for every build, as a new one starts the chart over.
final _shared = _sampleData();

Widget _wrap(
  Widget child, {
  Brightness brightness = Brightness.light,
  bool disableAnimations = false,
  TextDirection textDirection = TextDirection.ltr,
  double textScale = 1.0,
  double? width,
}) {
  final colors = brightness == Brightness.dark
      ? BeuiColors.dark()
      : BeuiColors.light();
  return MaterialApp(
    theme: ThemeData(brightness: brightness).copyWith(extensions: [colors]),
    home: MediaQuery(
      data: MediaQueryData(
        disableAnimations: disableAnimations,
        textScaler: TextScaler.linear(textScale),
      ),
      child: Directionality(
        textDirection: textDirection,
        child: Scaffold(
          body: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: width != null
                  ? SizedBox(width: width, child: child)
                  : child,
            ),
          ),
        ),
      ),
    ),
  );
}

Finder _sliderByLabel(String label) => find.byWidgetPredicate(
  (widget) =>
      widget is Semantics &&
      widget.properties.slider == true &&
      widget.properties.label == label,
);

/// Web-safe 32-bit multiply reference matching `example/lib/demos/dot_histogram_demo.dart`.
int _imul(int a, int b) {
  final ah = (a & 0xffffffff) >>> 16;
  final al = a & 0xffff;
  final bh = (b & 0xffffffff) >>> 16;
  final bl = b & 0xffff;
  final u = ((al * bl) + (((ah * bl + al * bh) & 0xffff) << 16)) & 0xffffffff;
  return u >= 0x80000000 ? u - 0x100000000 : u;
}

int _i32(int value) {
  final u = value & 0xffffffff;
  return u >= 0x80000000 ? u - 0x100000000 : u;
}

double Function() _seeded(int seed) {
  var state = _i32(seed);
  return () {
    state = _i32(state + 0x6d2b79f5);
    var mix = _imul(state ^ ((state & 0xffffffff) >>> 15), 1 | state);
    mix = _i32(mix + _imul(mix ^ ((mix & 0xffffffff) >>> 7), 61 | mix)) ^ mix;
    return ((mix ^ ((mix & 0xffffffff) >>> 14)) & 0xffffffff) / 4294967296.0;
  };
}

void main() {
  test('web-safe imul and seeded PRNG match JavaScript exactly', () {
    expect(_imul(0x12345678, 0x9abcdef0), 606937216);
    expect(_imul(-1, -1), 1);
    expect(_imul(-123456789, 987654321), 67153019);

    final random = _seeded(7);
    expect(random(), closeTo(0.011704753153026104, 1e-15));
    expect(random(), closeTo(0.06195825757458806, 1e-15));
    expect(random(), closeTo(0.97690763277933, 1e-15));
    expect(random(), closeTo(0.6990287057124078, 1e-15));
    expect(random(), closeTo(0.5214452685322613, 1e-15));
  });

  test('model handles invalid points, equal values, and single year', () {
    final model = buildDotHistogram([
      const BeuiDotHistogramPoint(id: 'nan', value: double.nan, date: 0),
      const BeuiDotHistogramPoint(id: 'inf', value: double.infinity, date: 0),
      const BeuiDotHistogramPoint(id: 'bad-date', value: 1, date: 'not-a-date'),
      BeuiDotHistogramPoint(id: 'a', value: 5, date: DateTime.utc(2024, 3, 1)),
      BeuiDotHistogramPoint(id: 'b', value: 5, date: '2024-07-04T00:00:00Z'),
    ], 12);

    expect(model.points.length, 2);
    expect(model.yearFrom, 2024);
    expect(model.yearTo, 2024);
    expect(model.min < model.max, isTrue);

    final equalDomain = buildDotHistogram(
      [const BeuiDotHistogramPoint(id: 'a', value: 5, date: 0)],
      12,
      (5, 5),
    );
    expect(equalDomain.min < equalDomain.max, isTrue);
  });

  test('simulation settles and stops cleanly', () {
    final model = buildDotHistogram(_sampleData(), 12, (-6, 6));
    final home = histogramLayout(model, 400, 287, 276);
    final sim = DotSimulation(model.points.length)..started = true;
    rainDotSimulation(sim, home, 288);

    final scene = DotScene(
      mask: Uint8List(model.points.length),
      bins: Uint16List.fromList([for (final p in model.points) p.bin]),
      hover: -1,
      hasRange: false,
      box: null,
      height: 288,
    );

    var active = true;
    for (var i = 0; i < 400 && active; i++) {
      active = stepDotSimulation(sim, scene, 1 / 60);
    }
    expect(active, isFalse);
    finishDotSimulation(sim, scene);
    expect(sim.x[0], closeTo(home.x[0], 0.01));
    expect(sim.y[0], closeTo(home.y[0], 0.01));
  });

  testWidgets('exposes data table, range sliders, and disabled button', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _wrap(
        BeuiDotHistogram(
          data: _sampleData(),
          label: 'Daily moves',
          unit: 'days',
          bins: 12,
          domain: const (-6, 6),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Semantics &&
            w.properties.role == SemanticsRole.table &&
            w.properties.label == 'Daily moves data',
      ),
      findsOneWidget,
    );
    expect(_sliderByLabel('Daily moves: range start'), findsOneWidget);
    expect(_sliderByLabel('Daily moves: range end'), findsOneWidget);
    final button = tester.widget<BeuiButton>(find.byType(BeuiButton));
    expect(button.onPressed, isNull);
    expect(find.text('Show by year'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('keyboard selection enables timeline and announces count', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    BeuiDotHistogramRange? lastRange;
    await tester.pumpWidget(
      _wrap(
        BeuiDotHistogram(
          data: _sampleData(),
          label: 'Daily moves',
          unit: 'days',
          bins: 12,
          domain: const (-6, 6),
          onSelectionChange: (range) => lastRange = range,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final endFinder = _sliderByLabel('Daily moves: range end');
    final endFocus = tester.widget<Focus>(
      find.ancestor(of: endFinder, matching: find.byType(Focus)).first,
    );
    endFocus.focusNode!.requestFocus();
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.home);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();

    expect(lastRange, isNotNull);
    expect(lastRange!.count, 15);
    expect(tester.widget<Semantics>(endFinder).properties.value, '-3');

    final showButton = find.text('Show by year');
    expect(showButton, findsOneWidget);
    await tester.tap(showButton);
    await tester.pumpAndSettle();

    expect(find.text('Put back'), findsOneWidget);
    expect(find.textContaining('15 days in all'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('Escape and Clear selection restore default state', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        BeuiDotHistogram(
          data: _sampleData(),
          label: 'Daily moves',
          unit: 'days',
          bins: 12,
          domain: const (-6, 6),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final startFinder = _sliderByLabel('Daily moves: range start');
    final startFocus = tester.widget<Focus>(
      find.ancestor(of: startFinder, matching: find.byType(Focus)).first,
    );
    startFocus.focusNode!.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();

    expect(
      tester.widget<BeuiButton>(find.byType(BeuiButton)).onPressed,
      isNotNull,
    );

    // Clear with Escape key.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(
      tester.widget<BeuiButton>(find.byType(BeuiButton)).onPressed,
      isNull,
    );

    // Re-select and clear via the chip's Clear selection button using keyboard.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    final clearSemantics = find.byWidgetPredicate(
      (w) =>
          w is Semantics &&
          w.properties.button == true &&
          w.properties.label == 'Clear selection',
    );
    expect(clearSemantics, findsOneWidget);
    final clearAction = tester
        .widget<Semantics>(clearSemantics)
        .properties
        .onTap;
    expect(clearAction, isNotNull);
    clearAction!();
    await tester.pumpAndSettle();

    expect(
      tester.widget<BeuiButton>(find.byType(BeuiButton)).onPressed,
      isNull,
    );
    final endFinder = _sliderByLabel('Daily moves: range end');
    final endFocus = tester.widget<Focus>(
      find.ancestor(of: endFinder, matching: find.byType(Focus)).first,
    );
    expect(endFocus.focusNode!.hasFocus, isTrue);
  });

  testWidgets('empty dot histogram shows readable empty state', (tester) async {
    await tester.pumpWidget(_wrap(const BeuiDotHistogram(data: [])));
    await tester.pumpAndSettle();

    expect(find.text('No data'), findsOneWidget);
    expect(_sliderByLabel('Dot histogram: range start'), findsNothing);
    expect(_sliderByLabel('Dot histogram: range end'), findsNothing);
  });

  testWidgets('mouse drag selects a range and auto-releases to timeline', (
    tester,
  ) async {
    BeuiDotHistogramRange? lastRange;
    await tester.pumpWidget(
      _wrap(
        BeuiDotHistogram(
          data: _sampleData(),
          label: 'Daily moves',
          unit: 'days',
          bins: 12,
          domain: const (-6, 6),
          onSelectionChange: (range) => lastRange = range,
        ),
        width: 500,
      ),
    );
    await tester.pumpAndSettle();

    final rect = tester.getRect(
      find
          .descendant(
            of: find.byType(BeuiDotHistogram),
            matching: find.byType(CustomPaint),
          )
          .first,
    );
    final gesture = await tester.startGesture(
      Offset(rect.left + rect.width * 0.2, rect.bottom - 20),
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveTo(
      Offset(rect.left + rect.width * 0.5, rect.bottom - 20),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await gesture.up();
    await tester.pumpAndSettle();

    expect(lastRange, isNotNull);
    expect(find.text('Put back'), findsOneWidget);

    await tester.tap(find.text('Put back'));
    await tester.pumpAndSettle();
    expect(find.text('Show by year'), findsOneWidget);
  });

  testWidgets('vertical touch drag still scrolls parent ScrollView', (
    tester,
  ) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData().copyWith(extensions: [BeuiColors.light()]),
        home: Scaffold(
          body: SingleChildScrollView(
            controller: controller,
            child: Column(
              children: [
                BeuiDotHistogram(
                  data: _sampleData(),
                  bins: 12,
                  domain: const (-6, 6),
                ),
                const SizedBox(height: 800),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final rect = tester.getRect(
      find
          .descendant(
            of: find.byType(BeuiDotHistogram),
            matching: find.byType(CustomPaint),
          )
          .first,
    );
    await tester.timedDragFrom(
      rect.center,
      const Offset(0, -240),
      const Duration(milliseconds: 300),
      pointer: 1,
    );
    await tester.pumpAndSettle();

    expect(controller.offset, greaterThan(50));
  });

  testWidgets(
    'works under dark theme, 320px width, RTL, scaled text, reduced motion, and data replacement',
    (tester) async {
      final dataA = _sampleData();
      final dataB = [
        for (var i = 0; i < 24; i++)
          BeuiDotHistogramPoint(
            id: 'b-$i',
            value: (i % 6) - 3.0,
            date: DateTime.utc(2025, 1, 1).add(Duration(days: i)),
          ),
      ];

      await tester.pumpWidget(
        _wrap(
          BeuiDotHistogram(
            data: dataA,
            title: const Text('Moves'),
            bins: 12,
            domain: const (-6, 6),
          ),
          brightness: Brightness.dark,
          disableAnimations: true,
          textDirection: TextDirection.rtl,
          textScale: 1.4,
          width: 320,
        ),
      );
      await tester.pumpAndSettle();

      // Select a range, then swap data mid-selection.
      final startFinder = _sliderByLabel('Dot histogram: range start');
      final startFocus = tester.widget<Focus>(
        find.ancestor(of: startFinder, matching: find.byType(Focus)).first,
      );
      startFocus.focusNode!.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(
        tester.widget<BeuiButton>(find.byType(BeuiButton)).onPressed,
        isNotNull,
      );

      // Replace data: selection must clear.
      await tester.pumpWidget(
        _wrap(
          BeuiDotHistogram(
            data: dataB,
            title: const Text('Moves'),
            bins: 6,
            domain: const (-3, 3),
          ),
          brightness: Brightness.dark,
          disableAnimations: true,
          textDirection: TextDirection.rtl,
          textScale: 1.4,
          width: 320,
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester.widget<BeuiButton>(find.byType(BeuiButton)).onPressed,
        isNull,
      );
    },
  );

  testWidgets('unscaled layout size ignores ancestor Transform.scale', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        Transform.scale(
          scale: 0.6,
          child: SizedBox(
            width: 500,
            child: BeuiDotHistogram(
              data: _sampleData(),
              bins: 12,
              domain: const (-6, 6),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final paintSize = tester.getSize(
      find
          .descendant(
            of: find.byType(BeuiDotHistogram),
            matching: find.byType(CustomPaint),
          )
          .first,
    );
    expect(paintSize.width, 500);
    expect(paintSize.height, 288);
  });

  test('a date stays in its own year in every time zone', () {
    final model = buildDotHistogram([
      BeuiDotHistogramPoint(id: 'a', value: 1, date: DateTime(2026)),
      const BeuiDotHistogramPoint(id: 'b', value: 1, date: '2026-01-01'),
      BeuiDotHistogramPoint(
        id: 'c',
        value: 1,
        date: DateTime.utc(2026).millisecondsSinceEpoch,
      ),
      // Past what a date can hold.
      const BeuiDotHistogramPoint(id: 'd', value: 1, date: 9e15),
    ], 12);
    expect([for (final p in model.points) p.year], [2026, 2026, 2026]);
  });

  testWidgets('its data table reaches screen readers and takes no room', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _wrap(BeuiDotHistogram(data: _sampleData(), unit: 'days', bins: 12)),
    );
    await tester.pumpAndSettle();
    var node = tester.getSemantics(find.byType(BeuiDotHistogram));
    while (node.parent != null) {
      node = node.parent!;
    }
    final labels = <String>[];
    void visit(SemanticsNode node) {
      labels.add(node.label);
      node.visitChildren((child) {
        visit(child);
        return true;
      });
    }

    visit(node);
    expect(labels, containsAll(['Dot histogram data', 'Range', 'Count']));
    expect(tester.getSize(find.byType(BeuiXYDataTable)).height, 0);
    handle.dispose();
  });

  testWidgets('leaving a column and coming straight back shows the card', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(BeuiDotHistogram(data: _sampleData(), unit: 'days', bins: 12)),
    );
    await tester.pumpAndSettle();
    final plot = tester.getCenter(find.byType(BeuiDotHistogram));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: const Offset(2, 2));
    for (final at in [plot, const Offset(2, 2), plot]) {
      await mouse.moveTo(at);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      expect(tester.takeException(), isNull);
    }
    await tester.pumpAndSettle();
    expect(find.textContaining(' days · '), findsOneWidget);
  });

  testWidgets('a drag can start on the chip, but not on its button', (
    tester,
  ) async {
    final ranges = <BeuiDotHistogramRange?>[];
    await tester.pumpWidget(
      _wrap(
        BeuiDotHistogram(
          data: _sampleData(),
          unit: 'days',
          bins: 12,
          domain: const (-6, 6),
          autoRelease: false,
          onSelectionChange: ranges.add,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final plot = tester.getCenter(find.byType(BeuiDotHistogram));
    final mouse = await tester.startGesture(
      plot - const Offset(100, 0),
      kind: PointerDeviceKind.mouse,
    );
    await mouse.moveTo(plot + const Offset(100, 0));
    await mouse.up();
    await tester.pumpAndSettle();
    final before = ranges.length;
    final chip = tester.getCenter(find.textContaining(' days'));
    final again = await tester.startGesture(
      chip,
      kind: PointerDeviceKind.mouse,
    );
    await again.moveTo(chip + const Offset(200, 0));
    await again.up();
    await tester.pumpAndSettle();
    expect(ranges.length, greaterThan(before));
    await tester.tapAt(
      tester.getCenter(find.byIcon(LucideIcons.x)) + const Offset(12, 0),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(ranges.last, isNull);
  });

  testWidgets('the dots wait until the chart is on the screen', (tester) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(extensions: [BeuiColors.light()]),
        home: Scaffold(
          body: SingleChildScrollView(
            controller: scroll,
            child: Column(
              children: [
                const SizedBox(height: 1500),
                BeuiDotHistogram(data: _sampleData(), bins: 12),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.hasRunningAnimations, isFalse);
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpAndSettle();
  });

  testWidgets('a short touch drag selects up to the finger', (tester) async {
    BeuiDotHistogramRange? range;
    await tester.pumpWidget(
      _wrap(
        BeuiDotHistogram(
          data: _shared,
          autoRelease: false,
          onSelectionChange: (next) => range = next,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final plot = tester.getRect(
      find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is DotHistogramPainter,
      ),
    );
    final finger = await tester.startGesture(plot.center);
    await finger.moveBy(const Offset(200, 0));
    await finger.up();
    await tester.pumpAndSettle();
    final whole =
        _shared.map((p) => p.value).reduce(math.max) -
        _shared.map((p) => p.value).reduce(math.min);
    expect(range!.high - range!.low, greaterThan(whole * 0.15));
  });

  testWidgets('dots never leave the plot', (tester) async {
    await tester.pumpWidget(_wrap(BeuiDotHistogram(data: _shared)));
    await tester.pump(const Duration(milliseconds: 100));
    final paint = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is DotHistogramPainter,
    );
    final plot = tester.getRect(paint);
    expect(paint, paints..clipRect(rect: Offset.zero & plot.size));
    await tester.pumpAndSettle();
  });

  testWidgets('after new data, the hover card appears in place', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(BeuiDotHistogram(data: _shared)));
    await tester.pumpAndSettle();
    final plot = tester.getRect(
      find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is DotHistogramPainter,
      ),
    );

    double cardX() => tester.getTopLeft(find.textContaining('points · ')).dx;
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: plot.centerLeft + const Offset(30, 0));
    await mouse.moveTo(plot.centerLeft + const Offset(32, 0));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_wrap(BeuiDotHistogram(data: _sampleData())));
    await mouse.moveTo(plot.centerRight - const Offset(200, 0));
    await tester.pump();
    await tester.pump();
    final first = cardX();
    await tester.pumpAndSettle();
    expect(first, closeTo(cardX(), 0.5));
  });

  testWidgets('draws its year labels again when a font arrives', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(BeuiDotHistogram(data: _shared)));
    await tester.pumpAndSettle();
    final canvas = tester.renderObject(
      find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is DotHistogramPainter,
      ),
    );
    expect(canvas.debugNeedsPaint, isFalse);
    await tester.binding.handleSystemMessage({'type': 'fontsChange'});
    expect(canvas.debugNeedsPaint, isTrue);
    await tester.pumpAndSettle();
  });

  testWidgets('the dots come in when a larger window shows the chart', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(extensions: [BeuiColors.light()]),
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                const SizedBox(height: 520),
                BeuiDotHistogram(data: _shared),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    bool started() => tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((paint) => paint.painter)
        .whereType<DotHistogramPainter>()
        .single
        .sim!
        .started;
    expect(started(), isFalse);
    tester.view.physicalSize = const Size(800, 1000);
    await tester.pumpAndSettle();
    expect(started(), isTrue);
  });
}
