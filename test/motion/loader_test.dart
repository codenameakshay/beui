import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

/// Wraps a [BeuiLoader] in a themed app. [reduce] forces reduced motion.
Widget _app(BeuiLoaderVariant variant, {bool reduce = false}) =>
    beuiTestApp(BeuiLoader(variant: variant, size: 40), reduce: reduce);

void main() {
  // Loaders loop forever — never pumpAndSettle (it would time out); pump a
  // fixed number of frames instead.
  group('BeuiLoader reduced motion', () {
    testWidgets('spinner drops rotation, keeps an opacity pulse', (
      tester,
    ) async {
      await tester.pumpWidget(_app(BeuiLoaderVariant.spinner, reduce: true));
      await tester.pump();
      // The reduced-motion pulse wraps the static frame in an Opacity.
      expect(
        find.descendant(
          of: find.byType(BeuiLoader),
          matching: find.byType(Opacity),
        ),
        findsWidgets,
      );
    });

    testWidgets('scramble settles to LOADING under reduced motion', (
      tester,
    ) async {
      await tester.pumpWidget(_app(BeuiLoaderVariant.scramble, reduce: true));
      await tester.pump();
      expect(find.text('LOADING'), findsOneWidget);
    });
  });

  group('BeuiLoader API', () {
    testWidgets('applies the given color to a drawn variant', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: BeuiTextTheme.trackingNormal(
            ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
          ),
          home: const Scaffold(
            body: Center(
              child: BeuiLoader(
                variant: BeuiLoaderVariant.spinner,
                color: Color(0xFF00FF00),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final painter = tester
          .widget<CustomPaint>(
            find.descendant(
              of: find.byType(BeuiLoader),
              matching: find.byType(CustomPaint),
            ),
          )
          .painter;
      // Private painter type — read the color field dynamically.
      expect((painter as dynamic).color, const Color(0xFF00FF00));
    });

    testWidgets('exposes an accessible label', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_app(BeuiLoaderVariant.dots));
      await tester.pump();
      expect(find.bySemanticsLabel('Loading'), findsOneWidget);
      handle.dispose();
    });
  });

  testWidgets('grid golden (all variants at first frame)', (tester) async {
    await tester.binding.setSurfaceSize(const Size(520, 360));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: BeuiTextTheme.trackingNormal(
          ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
        ),
        home: const Scaffold(
          body: Center(child: RepaintBoundary(child: _Grid())),
        ),
      ),
    );
    await tester.pump(); // deterministic first frame (controller value 0)
    await expectLater(
      find.byType(_Grid),
      matchesGoldenFile('goldens/beui_loader.png'),
    );
  });

  group('BeuiLoader loops on mount inside AnimatedSwitcher', () {
    for (final variant in BeuiLoaderVariant.values) {
      testWidgets('$variant animates when mounted already active', (
        tester,
      ) async {
        await tester.pumpWidget(
          beuiTestApp(
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: BeuiLoader(
                key: ValueKey(variant),
                variant: variant,
                size: 40,
              ),
            ),
          ),
        );
        await tester.pump();
        final builder = tester.widget<AnimatedBuilder>(
          find
              .descendant(
                of: find.byType(BeuiLoader),
                matching: find.byType(AnimatedBuilder),
              )
              .first,
        );
        final ctrl = builder.listenable as AnimationController;
        expect(ctrl.isAnimating, isTrue, reason: '$variant must loop on mount');
        final t0 = ctrl.value;
        await tester.pump(const Duration(milliseconds: 200));
        expect(ctrl.value, isNot(closeTo(t0, 0.001)));
      });
    }

    testWidgets('spinner stays still under reduced motion and toggles live', (
      tester,
    ) async {
      double spinnerTurns() {
        final paint = tester.widget<CustomPaint>(
          find.descendant(
            of: find.byType(BeuiLoader),
            matching: find.byType(CustomPaint),
          ),
        );
        return (paint.painter as dynamic).turns as double;
      }

      Widget app(bool reduce) => MaterialApp(
        theme: BeuiTextTheme.trackingNormal(
          ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
              child: const BeuiLoader(
                variant: BeuiLoaderVariant.spinner,
                size: 40,
              ),
            ),
          ),
        ),
      );

      await tester.pumpWidget(app(true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(spinnerTurns(), 0.0);

      // Turn reduced motion off while mounted: spinner starts turning.
      await tester.pumpWidget(app(false));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(spinnerTurns(), greaterThan(0.05));

      // Turn reduced motion back on while mounted: spinner stops at 0.
      await tester.pumpWidget(app(true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(spinnerTurns(), 0.0);
    });
  });
}

/// A compact grid of every variant at rest, for the golden.
class _Grid extends StatelessWidget {
  const _Grid();

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 20,
      runSpacing: 20,
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final v in BeuiLoaderVariant.values)
          Padding(
            padding: const EdgeInsets.all(4),
            child: BeuiLoader(variant: v, size: 30),
          ),
      ],
    );
  }
}
