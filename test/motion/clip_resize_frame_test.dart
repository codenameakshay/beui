import 'package:beui/src/motion/_clip_resize_frame.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

/// A frame around content whose size the test drives, with a marker below it.
/// The marker shows where layout puts the page under the frame.
Widget _host(
  ValueNotifier<Size> size, {
  bool horizontal = false,
  bool fromTop = false,
  bool reduce = false,
}) {
  return beuiTestApp(
    Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // A horizontal frame is `w-fit`: it shrinks to its content, so its
        // parent must not stretch it. A chip sits in a loose parent like this.
        Align(
          alignment: horizontal ? Alignment.center : Alignment.topLeft,
          child: ValueListenableBuilder<Size>(
            valueListenable: size,
            builder: (context, s, _) => BeuiClipResizeFrame(
              horizontal: horizontal,
              fromTop: fromTop,
              child: SizedBox(
                key: const ValueKey('content'),
                width: s.width,
                height: s.height,
                child: const ColoredBox(color: Colors.red),
              ),
            ),
          ),
        ),
        const SizedBox(key: ValueKey('below'), height: 10),
      ],
    ),
    reduce: reduce,
    width: 300,
  );
}

/// Steps frames of [ms] each for [total] milliseconds, recording the frame's
/// height after each step.
Future<List<double>> _stepHeights(
  WidgetTester tester, {
  required int total,
  int ms = 16,
}) async {
  final heights = <double>[];
  for (var t = 0; t < total; t += ms) {
    await tester.pump(Duration(milliseconds: ms));
    heights.add(tester.getSize(find.byType(BeuiClipResizeFrame)).height);
  }
  return heights;
}

/// Where the page below sits, measured from the frame's top. The whole column
/// is centred on screen, so absolute positions would move with the layout.
double _belowOffset(WidgetTester tester) =>
    tester.getTopLeft(find.byKey(const ValueKey('below'))).dy -
    tester.getTopLeft(find.byType(BeuiClipResizeFrame)).dy;

void main() {
  group('BeuiClipResizeFrame', () {
    testWidgets('growing: the layout takes the new height at once', (
      tester,
    ) async {
      final size = ValueNotifier(const Size(200, 40));
      addTearDown(size.dispose);
      await tester.pumpWidget(_host(size));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(BeuiClipResizeFrame)).height, 42);

      size.value = const Size(200, 120);
      await tester.pump();
      // The page below moved on the very first frame: no held size while the
      // frame grows. The clip hides the rest and glides it open.
      expect(tester.getSize(find.byType(BeuiClipResizeFrame)).height, 122);
      expect(_belowOffset(tester), closeTo(122, 0.5));

      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(BeuiClipResizeFrame)).height, 122);
    });

    testWidgets('shrinking holds the old height, then releases it', (
      tester,
    ) async {
      final size = ValueNotifier(const Size(200, 120));
      addTearDown(size.dispose);
      await tester.pumpWidget(_host(size));
      await tester.pumpAndSettle();

      size.value = const Size(200, 40);
      await tester.pump();
      // While the edge glides in, the surface keeps the old size, so the page
      // below does not jump up yet.
      expect(tester.getSize(find.byType(BeuiClipResizeFrame)).height, 122);

      final heights = await _stepHeights(tester, total: 600);
      // Exactly one layout change in the whole glide: the release at the end.
      // Layout does not follow the glide frame by frame.
      final distinct = heights.toSet();
      expect(distinct, {122, 42});
      expect(heights.last, 42);
      expect(_belowOffset(tester), closeTo(42, 0.5));
    });

    testWidgets('reduced motion: the size changes at once, with no glide', (
      tester,
    ) async {
      final size = ValueNotifier(const Size(200, 120));
      addTearDown(size.dispose);
      await tester.pumpWidget(_host(size, reduce: true));
      await tester.pumpAndSettle();

      size.value = const Size(200, 40);
      await tester.pump();
      expect(tester.getSize(find.byType(BeuiClipResizeFrame)).height, 42);
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(BeuiClipResizeFrame)).height, 42);
    });

    testWidgets('a top edge keeps its content against the anchored bottom', (
      tester,
    ) async {
      final size = ValueNotifier(const Size(200, 120));
      addTearDown(size.dispose);
      await tester.pumpWidget(_host(size, fromTop: true));
      await tester.pumpAndSettle();

      size.value = const Size(200, 40);
      await tester.pump();
      // Held at 122 tall: the 40px content sits at the bottom of the held
      // surface, 80px down from the surface's top (1px inside the frame).
      final frameTop = tester.getTopLeft(find.byType(BeuiClipResizeFrame)).dy;
      final contentTop = tester.getTopLeft(
        find.byKey(const ValueKey('content')),
      );
      expect(contentTop.dy - frameTop, closeTo(81, 0.5));

      await tester.pumpAndSettle();
      // The column is centred, so the frame has moved: measure it again.
      final settledTop = tester.getTopLeft(find.byType(BeuiClipResizeFrame)).dy;
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('content'))).dy -
            settledTop,
        closeTo(1, 0.5),
      );
    });

    testWidgets(
      'a horizontal frame keeps its content centred while it glides',
      (tester) async {
        final size = ValueNotifier(const Size(200, 40));
        addTearDown(size.dispose);
        await tester.pumpWidget(_host(size, horizontal: true));
        await tester.pumpAndSettle();

        size.value = const Size(80, 40);
        await tester.pump();
        // Both ends close in on the content: it stays centred on the frame.
        final frame = tester.getRect(find.byType(BeuiClipResizeFrame));
        final content = tester.getRect(find.byKey(const ValueKey('content')));
        expect(content.center.dx, closeTo(frame.center.dx, 0.5));

        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 16));
          final f = tester.getRect(find.byType(BeuiClipResizeFrame));
          final c = tester.getRect(find.byKey(const ValueKey('content')));
          expect(c.center.dx, closeTo(f.center.dx, 0.5));
        }
        await tester.pumpAndSettle();
        expect(tester.getSize(find.byType(BeuiClipResizeFrame)).width, 82);
      },
    );

    testWidgets('a glide superseded by a new change lands on the newest size', (
      tester,
    ) async {
      final size = ValueNotifier(const Size(200, 120));
      addTearDown(size.dispose);
      await tester.pumpWidget(_host(size));
      await tester.pumpAndSettle();

      size.value = const Size(200, 40);
      await tester.pump(const Duration(milliseconds: 40));
      // Grow again mid-glide. The old glide must not release the new hold.
      size.value = const Size(200, 200);
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(BeuiClipResizeFrame)).height, 202);
      expect(_belowOffset(tester), closeTo(202, 0.5));
    });

    testWidgets('disposing mid-glide does not throw or leak the glide', (
      tester,
    ) async {
      final size = ValueNotifier(const Size(200, 120));
      addTearDown(size.dispose);
      await tester.pumpWidget(_host(size));
      await tester.pumpAndSettle();

      size.value = const Size(200, 40);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);
    });
  });
}
