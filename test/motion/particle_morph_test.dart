import 'dart:ui' as ui;
import 'dart:ui' show SemanticsFlag;

import 'package:beui/beui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

const _heartPath =
    'M19 14c1.49-1.46 3-3.21 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.76 0-3 .5-4.5 2-1.5-1.5-2.74-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.3 1.5 4.05 3 5.5l7 7Z';
const _boltPath =
    'M4 14a1 1 0 0 1-.78-1.63l9.9-10.2a.5.5 0 0 1 .86.46l-1.92 6.02A1 1 0 0 0 13 10h7a1 1 0 0 1 .78 1.63l-9.9 10.2a.5.5 0 0 1-.86-.46l1.92-6.02A1 1 0 0 0 11 14z';
const _checkPath = 'M20 6 9 17l-5-5';

Widget _host(
  Widget child, {
  Brightness brightness = Brightness.light,
  bool disableAnimations = false,
  TextDirection textDirection = TextDirection.ltr,
  double textScale = 1.0,
  double width = 400,
}) {
  final colors = brightness == Brightness.dark
      ? BeuiColors.dark()
      : BeuiColors.light();
  return MaterialApp(
    theme: ThemeData(brightness: brightness, extensions: [colors]),
    home: Directionality(
      textDirection: textDirection,
      child: MediaQuery(
        data: MediaQueryData(
          size: Size(width, 600),
          disableAnimations: disableAnimations,
          textScaler: TextScaler.linear(textScale),
        ),
        child: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: width, child: child),
          ),
        ),
      ),
    ),
  );
}

Future<int> _countPaintedPixels(
  WidgetTester tester,
  GlobalKey key,
  Color expected,
) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  return await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 1);
        final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        image.dispose();
        final bytes = data!.buffer.asUint8List();
        final er = (expected.r * 255).round();
        final eg = (expected.g * 255).round();
        final eb = (expected.b * 255).round();
        var count = 0;
        for (var i = 0; i < bytes.length; i += 4) {
          if (bytes[i + 3] > 20 &&
              (bytes[i] - er).abs() < 40 &&
              (bytes[i + 1] - eg).abs() < 40 &&
              (bytes[i + 2] - eb).abs() < 40) {
            count++;
          }
        }
        return count;
      }) ??
      0;
}

Future<List<int>> _snapshotRgba(WidgetTester tester, GlobalKey key) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  return await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 1);
        final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        image.dispose();
        return data!.buffer.asUint8List().toList();
      }) ??
      const [];
}

Future<void> _settleWordSampling(WidgetTester tester) async {
  // Let the offscreen Picture.toImage + toByteData future complete.
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }
}

void main() {
  test('BeuiParticleShape compares by content', () {
    const w1 = BeuiParticleShape.word('hello');
    const w2 = BeuiParticleShape.word('hello');
    const w3 = BeuiParticleShape.word('world');
    expect(w1, equals(w2));
    expect(w1.hashCode, equals(w2.hashCode));
    expect(w1, isNot(equals(w3)));
    expect(w1.label, 'hello');

    const i1 = BeuiParticleShape.icon(
      label: 'Done',
      path: _checkPath,
      strokeWidth: 3,
    );
    const i2 = BeuiParticleShape.icon(
      label: 'Done',
      path: _checkPath,
      strokeWidth: 3,
    );
    const i3 = BeuiParticleShape.icon(
      label: 'Check',
      path: _checkPath,
      strokeWidth: 3,
    );
    expect(i1, equals(i2));
    expect(i1.hashCode, equals(i2.hashCode));
    expect(i1, isNot(equals(i3)));
    expect(i1.label, 'Done');
    expect((i1 as BeuiParticleIcon).viewBox, 24);
  });

  testWidgets('is an image named after its current shape', (tester) async {
    final handle = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        _host(const BeuiParticleMorph(shape: BeuiParticleShape.word('hello'))),
      );
      await tester.pump();
      expect(find.bySemanticsLabel('hello'), findsOneWidget);
      final wordNode = tester.getSemantics(find.byType(BeuiParticleMorph));
      expect(wordNode.flagsCollection.isImage, isTrue);
      expect(wordNode.label, 'hello');

      await tester.pumpWidget(
        _host(
          const BeuiParticleMorph(
            shape: BeuiParticleShape.icon(
              label: 'Done',
              path: _checkPath,
              strokeWidth: 3,
            ),
          ),
        ),
      );
      await tester.pump();
      final iconNode = tester.getSemantics(find.byType(BeuiParticleMorph));
      expect(iconNode.flagsCollection.isImage, isTrue);
      expect(iconNode.label, 'Done');
    } finally {
      handle.dispose();
    }
  });

  testWidgets('sizes immediately and paints filled and stroked icons', (
    tester,
  ) async {
    final key = GlobalKey();
    const dotColor = Color(0xff112233);

    await tester.pumpWidget(
      _host(
        RepaintBoundary(
          key: key,
          child: const BeuiParticleMorph(
            shape: BeuiParticleShape.icon(label: 'Heart', path: _heartPath),
            color: dotColor,
          ),
        ),
      ),
    );
    // Size is established on the very first frame (default height = 160).
    expect(
      tester.getSize(find.byType(BeuiParticleMorph)),
      const Size(400, 160),
    );
    await tester.pump();
    final heartPixels = await _countPaintedPixels(tester, key, dotColor);
    expect(heartPixels, greaterThan(500));

    // Stroked Check icon paints dots too.
    await tester.pumpWidget(
      _host(
        RepaintBoundary(
          key: key,
          child: const BeuiParticleMorph(
            shape: BeuiParticleShape.icon(
              label: 'Check',
              path: _checkPath,
              strokeWidth: 3,
            ),
            color: dotColor,
          ),
        ),
        disableAnimations: true,
      ),
    );
    await tester.pump();
    final checkPixels = await _countPaintedPixels(tester, key, dotColor);
    expect(checkPixels, greaterThan(100));
  });

  testWidgets('samples word shapes asynchronously and draws dots', (
    tester,
  ) async {
    final key = GlobalKey();
    const dotColor = Color(0xff112233);

    await tester.pumpWidget(
      _host(
        RepaintBoundary(
          key: key,
          child: const BeuiParticleMorph(
            shape: BeuiParticleShape.word('hello'),
            color: dotColor,
          ),
        ),
      ),
    );
    await tester.pump();
    await _settleWordSampling(tester);
    final wordPixels = await _countPaintedPixels(tester, key, dotColor);
    expect(wordPixels, greaterThan(200));
  });

  testWidgets('morphs between shapes, calls onSettled, and stops ticker', (
    tester,
  ) async {
    var settled = 0;
    await tester.pumpWidget(
      _host(
        BeuiParticleMorph(
          shape: const BeuiParticleShape.icon(label: 'Heart', path: _heartPath),
          onSettled: () => settled++,
        ),
      ),
    );
    await tester.pump();
    expect(settled, 0);

    // Inline equal icon does not re-trigger a morph.
    await tester.pumpWidget(
      _host(
        BeuiParticleMorph(
          shape: const BeuiParticleShape.icon(label: 'Heart', path: _heartPath),
          onSettled: () => settled++,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(settled, 0);

    // Switch to Bolt -> morphs and settles.
    await tester.pumpWidget(
      _host(
        BeuiParticleMorph(
          shape: const BeuiParticleShape.icon(label: 'Bolt', path: _boltPath),
          onSettled: () => settled++,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(settled, 0);
    await tester.pumpAndSettle();
    expect(settled, 1);
  });

  testWidgets('newer shape wins over an older word still sampling', (
    tester,
  ) async {
    final key = GlobalKey();
    const dotColor = Color(0xff112233);

    // Start sampling a word, then immediately switch to Heart before awaiting.
    await tester.pumpWidget(
      _host(
        RepaintBoundary(
          key: key,
          child: const BeuiParticleMorph(
            shape: BeuiParticleShape.word('hello'),
            color: dotColor,
          ),
        ),
      ),
    );
    await tester.pumpWidget(
      _host(
        RepaintBoundary(
          key: key,
          child: const BeuiParticleMorph(
            shape: BeuiParticleShape.icon(label: 'Heart', path: _heartPath),
            color: dotColor,
          ),
        ),
      ),
    );
    await tester.pump();
    final heartSnap = await _snapshotRgba(tester, key);
    // Let the stale word sampling complete; it must not overwrite Heart.
    await _settleWordSampling(tester);
    final afterSnap = await _snapshotRgba(tester, key);
    expect(afterSnap, equals(heartSnap));
    expect(find.bySemanticsLabel('Heart'), findsOneWidget);
  });

  testWidgets('a word still being read does not count as settled', (
    tester,
  ) async {
    var settled = 0;
    Widget app(BeuiParticleShape shape) =>
        _host(BeuiParticleMorph(shape: shape, onSettled: () => settled++));
    await tester.pumpWidget(
      app(const BeuiParticleShape.icon(label: 'Heart', path: _heartPath)),
    );
    await tester.pump();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: const Offset(4, 4));
    await tester.pumpWidget(app(const BeuiParticleShape.word('hello')));
    // The pointer keeps the ticker going while the word is on its way.
    await mouse.moveTo(const Offset(8, 8));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(settled, 0);
    await _settleWordSampling(tester);
    await tester.pumpAndSettle();
    expect(settled, 1);
  });

  testWidgets('a word that arrives after motion is turned off still forms', (
    tester,
  ) async {
    const dotColor = Color(0xff112233);
    final key = GlobalKey();
    var settled = 0;
    Widget app(BeuiParticleShape shape, {bool reduce = false}) => _host(
      RepaintBoundary(
        key: key,
        child: BeuiParticleMorph(
          shape: shape,
          color: dotColor,
          onSettled: () => settled++,
        ),
      ),
      disableAnimations: reduce,
    );
    const heart = BeuiParticleShape.icon(label: 'Heart', path: _heartPath);
    const word = BeuiParticleShape.word('hello');
    await tester.pumpWidget(app(heart));
    await tester.pump();
    await tester.pumpWidget(app(word));
    await tester.pumpWidget(app(word, reduce: true));
    await _settleWordSampling(tester);
    await tester.pumpAndSettle();
    final late = await _snapshotRgba(tester, key);
    expect(settled, 1);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(app(word, reduce: true));
    await _settleWordSampling(tester);
    await tester.pumpAndSettle();
    expect(late, equals(await _snapshotRgba(tester, key)));
  });

  testWidgets('pointer hover pushes dots and press burst wakes the ticker', (
    tester,
  ) async {
    final key = GlobalKey();
    const dotColor = Color(0xff112233);

    await tester.pumpWidget(
      _host(
        RepaintBoundary(
          key: key,
          child: const BeuiParticleMorph(
            shape: BeuiParticleShape.icon(label: 'Heart', path: _heartPath),
            color: dotColor,
          ),
        ),
      ),
    );
    await tester.pump();
    final restSnap = await _snapshotRgba(tester, key);
    final center = tester.getCenter(find.byType(BeuiParticleMorph));

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(-10, -10));
    await mouse.moveTo(center);
    await tester.pump(const Duration(milliseconds: 120));
    final pushedSnap = await _snapshotRgba(tester, key);
    expect(pushedSnap, isNot(equals(restSnap)));

    // Press burst adds outward velocity.
    await mouse.down(center);
    await tester.pump(const Duration(milliseconds: 50));
    final burstSnap = await _snapshotRgba(tester, key);
    expect(burstSnap, isNot(equals(pushedSnap)));
    await mouse.up();
    await mouse.removePointer();
    await tester.pumpAndSettle();

    // After pointer leaves and dots return home, ticker stops and matches rest.
    final settledSnap = await _snapshotRgba(tester, key);
    expect(settledSnap, equals(restSnap));
  });

  testWidgets('scatterRadius 0 disables pointer push and burst', (
    tester,
  ) async {
    final key = GlobalKey();
    const dotColor = Color(0xff112233);

    await tester.pumpWidget(
      _host(
        RepaintBoundary(
          key: key,
          child: const BeuiParticleMorph(
            shape: BeuiParticleShape.icon(label: 'Heart', path: _heartPath),
            scatterRadius: 0,
            color: dotColor,
          ),
        ),
      ),
    );
    await tester.pump();
    final restSnap = await _snapshotRgba(tester, key);
    final center = tester.getCenter(find.byType(BeuiParticleMorph));

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: center);
    await mouse.down(center);
    await tester.pump(const Duration(milliseconds: 120));
    await mouse.up();
    await mouse.removePointer();
    final afterSnap = await _snapshotRgba(tester, key);
    expect(afterSnap, equals(restSnap));
  });

  testWidgets(
    'reduced motion cross-fades over 200ms and settles without flight',
    (tester) async {
      final key = GlobalKey();
      var settled = 0;
      const dotColor = Color(0xff112233);

      await tester.pumpWidget(
        _host(
          RepaintBoundary(
            key: key,
            child: BeuiParticleMorph(
              shape: const BeuiParticleShape.icon(
                label: 'Heart',
                path: _heartPath,
              ),
              onSettled: () => settled++,
              color: dotColor,
            ),
          ),
          disableAnimations: true,
        ),
      );
      await tester.pump();

      await tester.pumpWidget(
        _host(
          RepaintBoundary(
            key: key,
            child: BeuiParticleMorph(
              shape: const BeuiParticleShape.icon(
                label: 'Bolt',
                path: _boltPath,
              ),
              onSettled: () => settled++,
              color: dotColor,
            ),
          ),
          disableAnimations: true,
        ),
      );
      // Mid-fade: opacity is between 0 and 1, then settles to full opacity.
      await tester.pump();
      expect(settled, 1);
      await tester.pump(const Duration(milliseconds: 40));
      final midSnap = await _snapshotRgba(tester, key);
      await tester.pump(const Duration(milliseconds: 200));
      final endSnap = await _snapshotRgba(tester, key);
      final endFade = await _countPaintedPixels(tester, key, dotColor);
      expect(endFade, greaterThan(0));
      expect(midSnap, isNot(equals(endSnap)));
      expect(tester.binding.transientCallbackCount, 0);

      // Reduced motion also disables pointer scatter.
      final restSnap = await _snapshotRgba(tester, key);
      final center = tester.getCenter(find.byType(BeuiParticleMorph));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: center);
      await mouse.down(center);
      await tester.pump(const Duration(milliseconds: 100));
      await mouse.up();
      await mouse.removePointer();
      expect(await _snapshotRgba(tester, key), equals(restSnap));
    },
  );

  testWidgets('vertical drag on widget still scrolls a ListView', (
    tester,
  ) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _host(
        SizedBox(
          height: 300,
          child: ListView(
            controller: controller,
            children: const [
              BeuiParticleMorph(
                shape: BeuiParticleShape.icon(label: 'Heart', path: _heartPath),
                height: 200,
              ),
              SizedBox(height: 600),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.drag(find.byType(BeuiParticleMorph), const Offset(0, -150));
    await tester.pumpAndSettle();
    expect(controller.offset, greaterThan(80));
  });

  testWidgets('morph trajectory matches at 60Hz and 120Hz', (tester) async {
    Future<List<int>> sampleAtRate(Duration frameStep) async {
      final key = GlobalKey();
      await tester.pumpWidget(
        _host(
          RepaintBoundary(
            key: key,
            child: BeuiParticleMorph(
              key: ValueKey(frameStep),
              shape: const BeuiParticleShape.icon(
                label: 'Heart',
                path: _heartPath,
              ),
              color: const Color(0xff112233),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pumpWidget(
        _host(
          RepaintBoundary(
            key: key,
            child: BeuiParticleMorph(
              key: ValueKey(frameStep),
              shape: const BeuiParticleShape.icon(
                label: 'Bolt',
                path: _boltPath,
              ),
              color: const Color(0xff112233),
            ),
          ),
        ),
      );
      await tester.pump();
      for (
        var t = Duration.zero;
        t < const Duration(milliseconds: 240);
        t += frameStep
      ) {
        await tester.pump(frameStep);
      }
      final snap = await _snapshotRgba(tester, key);
      await tester.pumpAndSettle();
      return snap;
    }

    final snap60 = await sampleAtRate(const Duration(milliseconds: 16));
    final snap120 = await sampleAtRate(const Duration(milliseconds: 8));
    expect(snap60, equals(snap120));
  });

  testWidgets(
    'handles light/dark, 320px, RTL, text scaling, empty & disposal',
    (tester) async {
      for (final brightness in Brightness.values) {
        await tester.pumpWidget(
          _host(
            const SingleChildScrollView(
              child: Column(
                children: [
                  BeuiParticleMorph(
                    shape: BeuiParticleShape.icon(
                      label: 'Heart',
                      path: _heartPath,
                    ),
                    gap: 2,
                  ),
                  BeuiParticleMorph(shape: BeuiParticleShape.word('')),
                  BeuiParticleMorph(
                    shape: BeuiParticleShape.icon(label: 'Empty', path: ''),
                  ),
                ],
              ),
            ),
            brightness: brightness,
            width: 320,
            textDirection: TextDirection.rtl,
            textScale: 1.5,
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
      }

      // Remove mid-animation and mid-word-sampling without throwing.
      await tester.pumpWidget(
        _host(const BeuiParticleMorph(shape: BeuiParticleShape.word('hello'))),
      );
      await tester.pump();
      await tester.pumpWidget(_host(const SizedBox.shrink()));
      await _settleWordSampling(tester);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a word placed by a resize before it flew still settles', (
    tester,
  ) async {
    var settled = 0;
    Widget app(BeuiParticleShape shape, double height) => _host(
      BeuiParticleMorph(
        shape: shape,
        height: height,
        onSettled: () => settled++,
      ),
    );
    await tester.pumpWidget(
      app(const BeuiParticleShape.icon(label: 'Heart', path: _heartPath), 160),
    );
    await tester.pump();
    await tester.pumpWidget(app(const BeuiParticleShape.word('hello'), 200));
    await _settleWordSampling(tester);
    await tester.pumpAndSettle();
    expect(settled, 1);
  });

  testWidgets('a mouse dragged out of the box lets go of the dots', (
    tester,
  ) async {
    final key = GlobalKey();
    await tester.pumpWidget(
      _host(
        Padding(
          padding: const EdgeInsets.all(40),
          child: RepaintBoundary(
            key: key,
            child: const BeuiParticleMorph(
              shape: BeuiParticleShape.icon(
                label: 'Block',
                path: 'M0 0H24V24H0Z',
              ),
              scatterRadius: 80,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final rest = await _snapshotRgba(tester, key);
    final box = tester.getRect(find.byType(BeuiParticleMorph));
    final mouse = await tester.startGesture(
      box.center,
      kind: PointerDeviceKind.mouse,
    );
    addTearDown(mouse.removePointer);
    await tester.pump(const Duration(milliseconds: 16));
    await mouse.moveTo(box.bottomCenter + const Offset(0, 6));
    await tester.pump(const Duration(milliseconds: 16));
    await mouse.moveTo(box.bottomCenter + const Offset(0, 8));
    await mouse.up();
    await tester.pumpAndSettle();
    expect(await _snapshotRgba(tester, key), equals(rest));
  });

  testWidgets('dots thrown past the edge are cut off', (tester) async {
    await tester.pumpWidget(
      _host(
        const BeuiParticleMorph(
          shape: BeuiParticleShape.icon(label: 'Heart', path: _heartPath),
        ),
      ),
    );
    await tester.pump();
    expect(
      find.descendant(
        of: find.byType(BeuiParticleMorph),
        matching: find.byType(CustomPaint),
      ),
      paints..clipRect(rect: const Rect.fromLTWH(0, 0, 400, 160)),
    );
  });

  testWidgets('a theme that fades does not cut a flight short', (tester) async {
    var settled = 0;
    const heart = BeuiParticleShape.icon(label: 'Heart', path: _heartPath);
    const word = BeuiParticleShape.word('hello');
    Widget app(BeuiParticleShape shape, Color ink) => _host(
      DefaultTextStyle(
        style: TextStyle(color: ink),
        child: BeuiParticleMorph(shape: shape, onSettled: () => settled++),
      ),
    );
    await tester.pumpWidget(app(heart, const Color(0xff000000)));
    await tester.pump();
    await tester.pumpWidget(app(word, const Color(0xff000000)));
    await _settleWordSampling(tester);
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pumpWidget(app(word, const Color(0xff888888)));
    await _settleWordSampling(tester);
    await tester.pump(const Duration(milliseconds: 16));
    expect(settled, 0);
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpAndSettle();
    expect(settled, 1);
  });

  testWidgets('lays out in a row, and stays one image among its neighbours', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _host(
        Semantics(
          container: true,
          child: const Row(
            children: [
              BeuiParticleMorph(shape: BeuiParticleShape.word('hello')),
              Text('caption'),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      _host(
        Semantics(
          container: true,
          child: const Column(
            children: [
              BeuiParticleMorph(shape: BeuiParticleShape.word('hello')),
              Text('caption'),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    final image = find.semantics.byFlag(SemanticsFlag.isImage).evaluate();
    expect(image.single.label, 'hello');
    handle.dispose();
  });
}
