import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _panel = ValueKey<String>('beui_bottom_sheet_panel');
const _handle = ValueKey<String>('beui_bottom_sheet_handle');

/// The framer-motion drag return spring (stiffness 200, damping 40, from rest).
const _snapBack = SpringDescription(mass: 1, stiffness: 200, damping: 40);

class _Host extends StatefulWidget {
  const _Host({
    this.reduce = false,
    this.snapPoints = const [0.5, 0.92],
    this.bodyHeight = 600,
    this.refuse = false,
    this.labels,
    this.keyboard = 0,
    this.title = 'Sheet',
  });

  final bool reduce;
  final List<double> snapPoints;
  final double bodyHeight;
  final bool refuse;
  final BeuiMessages? labels;
  final double keyboard;
  final String? title;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  bool open = false;
  int changes = 0;

  void show() => setState(() => open = true);
  void hide() => setState(() => open = false);

  @override
  Widget build(BuildContext context) {
    final sheet = BeuiBottomSheet(
      open: open,
      onOpenChange: (v) {
        changes++;
        if (widget.refuse) return; // an owner that keeps the sheet open
        setState(() => open = v);
      },
      snapPoints: widget.snapPoints,
      title: widget.title,
      description: 'A draggable sheet.',
      labels: widget.labels,
      child: SizedBox(
        height: widget.bodyHeight,
        child: const Center(child: Text('BODY')),
      ),
    );
    // The keyboard inset sits above MaterialApp: the sheet's overlay mounts in
    // the root Overlay, which a MediaQuery inside the Scaffold does not reach.
    final view = WidgetsBinding.instance.platformDispatcher.views.first;
    return MediaQuery(
      data: MediaQueryData.fromView(
        view,
      ).copyWith(viewInsets: EdgeInsets.only(bottom: widget.keyboard)),
      child: MaterialApp(
        theme: BeuiTextTheme.trackingNormal(
          ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
        ),
        home: Scaffold(
          // Toggle reduced motion while keeping the ambient MediaQuery (size etc.).
          body: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(disableAnimations: widget.reduce),
              child: sheet,
            ),
          ),
        ),
      ),
    );
  }
}

void main() {
  _HostState host(WidgetTester t) => t.state<_HostState>(find.byType(_Host));
  double sheetHeight(WidgetTester t) => t.getSize(find.byKey(_panel)).height;
  double sheetTop(WidgetTester t) => t.getTopLeft(find.byKey(_panel)).dy;

  testWidgets('opens and closes', (tester) async {
    await tester.pumpWidget(const _Host());
    expect(find.text('BODY'), findsNothing);

    host(tester).show();
    await tester.pumpAndSettle();
    expect(find.text('BODY'), findsOneWidget);
    expect(find.text('Sheet'), findsOneWidget); // title in the drag area

    host(tester).hide();
    await tester.pump();
    expect(find.text('BODY'), findsOneWidget); // still exiting
    await tester.pumpAndSettle();
    expect(find.text('BODY'), findsNothing);
  });

  testWidgets('opens at the default snap (half the viewport)', (tester) async {
    await tester.pumpWidget(const _Host());
    host(tester).show();
    await tester.pumpAndSettle();

    final screenH = tester.getSize(find.byType(MaterialApp)).height;
    expect(sheetHeight(tester), closeTo(screenH * 0.5, 1)); // snapPoints[0]
  });

  testWidgets('backdrop tap dismisses', (tester) async {
    await tester.pumpWidget(const _Host());
    host(tester).show();
    await tester.pumpAndSettle();

    await tester.tapAt(const Offset(20, 40)); // scrim, well above the sheet
    await tester.pump();
    expect(host(tester).changes, 1);
    await tester.pumpAndSettle();
    expect(find.text('BODY'), findsNothing);
  });

  testWidgets('Esc dismisses', (tester) async {
    await tester.pumpWidget(const _Host());
    host(tester).show();
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(host(tester).changes, 1);
  });

  testWidgets('flinging the handle up snaps to the taller point', (
    tester,
  ) async {
    await tester.pumpWidget(const _Host());
    host(tester).show();
    await tester.pumpAndSettle();

    final screenH = tester.getSize(find.byType(MaterialApp)).height;
    expect(sheetHeight(tester), closeTo(screenH * 0.5, 1));

    // Fling the drag handle upward → next snap (0.92).
    await tester.fling(find.byKey(_handle), const Offset(0, -240), 1200);
    await tester.pumpAndSettle();

    expect(sheetHeight(tester), closeTo(screenH * 0.92, 1));
    expect(host(tester).changes, 0); // snapped, not dismissed
  });

  testWidgets('flinging the handle down from the lowest snap dismisses', (
    tester,
  ) async {
    await tester.pumpWidget(const _Host());
    host(tester).show();
    await tester.pumpAndSettle();

    // At snap 0 (the lowest), a strong downward fling closes the sheet.
    await tester.fling(find.byKey(_handle), const Offset(0, 300), 1500);
    await tester.pump();
    expect(host(tester).changes, 1);
    await tester.pumpAndSettle();
    expect(find.text('BODY'), findsNothing);
  });

  testWidgets('reduced motion opens instantly (opacity, no slide)', (
    tester,
  ) async {
    await tester.pumpWidget(const _Host(reduce: true));
    host(tester).show();
    await tester.pump(); // one frame — no long slide to settle
    await tester.pump(const Duration(milliseconds: 20));

    expect(find.text('BODY'), findsOneWidget);
    final screenH = tester.getSize(find.byType(MaterialApp)).height;
    expect(sheetHeight(tester), closeTo(screenH * 0.5, 1));
  });

  // --- Ported from upstream: exit on the drawer curve, pill-only drag, spring
  // return, auto height, keyboard lift, labels, refused close, disposal.

  testWidgets('the exit plays the drawer curve forward from rest', (
    tester,
  ) async {
    await tester.pumpWidget(const _Host());
    host(tester).show();
    await tester.pumpAndSettle();
    final restTop = sheetTop(tester);
    final h = sheetHeight(tester);

    host(tester).hide();
    await tester.pump(); // the exit starts on this frame
    await tester.pump(const Duration(milliseconds: 125)); // a quarter through

    // Upstream: exit `{y: "100%"}` on DRAWER (0.5s, EASE_DRAWER), forward.
    final expected = h * beuiEaseDrawer.transform(0.25);
    expect(sheetTop(tester) - restTop, closeTo(expected, 1));
  });

  testWidgets('only the handle drags, not the title', (tester) async {
    await tester.pumpWidget(const _Host());
    host(tester).show();
    await tester.pumpAndSettle();
    final restTop = sheetTop(tester);

    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Sheet')),
    );
    await gesture.moveBy(const Offset(0, 60));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(sheetTop(tester), closeTo(restTop, 0.5));
  });

  testWidgets('a released drag returns on the drag spring, not a tween', (
    tester,
  ) async {
    await tester.pumpWidget(const _Host());
    host(tester).show();
    await tester.pumpAndSettle();
    final restTop = sheetTop(tester);

    // 40px of finger travel is followed at 0.4 (upstream dragElastic).
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(_handle)),
    );
    await gesture.moveBy(const Offset(0, 40));
    await tester.pump();
    expect(sheetTop(tester) - restTop, closeTo(16, 0.5));

    // Released from rest (no velocity): stiffness 200, damping 40.
    await gesture.up();
    await tester.pump(Duration.zero); // the spring starts on this frame
    await tester.pump(const Duration(milliseconds: 50));
    final expected = SpringSimulation(_snapBack, 16, 0, 0).x(0.05);
    expect(sheetTop(tester) - restTop, closeTo(expected, 0.3));

    await tester.pumpAndSettle();
    expect(sheetTop(tester), closeTo(restTop, 0.5));
  });

  testWidgets('reduced motion never moves the sheet with a drag', (
    tester,
  ) async {
    await tester.pumpWidget(const _Host(reduce: true));
    host(tester).show();
    await tester.pumpAndSettle();
    final restTop = sheetTop(tester);

    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(_handle)),
    );
    await gesture.moveBy(const Offset(0, 40));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(sheetTop(tester), closeTo(restTop, 0.5));
    expect(host(tester).changes, 0);
  });

  testWidgets('an auto snap is as tall as its content, capped at 92vh', (
    tester,
  ) async {
    await tester.pumpWidget(
      const _Host(snapPoints: [BeuiBottomSheet.auto], bodyHeight: 120),
    );
    host(tester).show();
    await tester.pumpAndSettle();
    final screenH = tester.getSize(find.byType(MaterialApp)).height;
    final short = sheetHeight(tester);
    expect(short, lessThan(screenH * 0.5));
    expect(short, greaterThan(120)); // the body plus the header

    await tester.pumpWidget(
      const _Host(snapPoints: [BeuiBottomSheet.auto], bodyHeight: 2000),
    );
    await tester.pumpAndSettle();
    expect(sheetHeight(tester), closeTo(screenH * 0.92, 1));
  });

  testWidgets('the sheet lifts above the on-screen keyboard at once', (
    tester,
  ) async {
    await tester.pumpWidget(const _Host(keyboard: 300));
    host(tester).show();
    await tester.pumpAndSettle();

    final screenH = tester.getSize(find.byType(MaterialApp)).height;
    final bottom = tester.getBottomLeft(find.byKey(_panel)).dy;
    expect(bottom, closeTo(screenH - 300, 1));
    expect(sheetHeight(tester), lessThanOrEqualTo(screenH - 300));
  });

  testWidgets('labels override the barrier and the dialog name', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      const _Host(
        labels: {'close': 'Schliessen', 'label': 'Blatt'},
        title: null,
      ),
    );
    host(tester).show();
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Schliessen'), findsOneWidget);
    expect(find.bySemanticsLabel('Blatt'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a refused close keeps the sheet open and springs back', (
    tester,
  ) async {
    await tester.pumpWidget(const _Host(refuse: true));
    host(tester).show();
    await tester.pumpAndSettle();
    final restTop = sheetTop(tester);

    await tester.fling(find.byKey(_handle), const Offset(0, 300), 1500);
    await tester.pumpAndSettle();

    expect(host(tester).changes, 1);
    expect(find.text('BODY'), findsOneWidget); // the owner refused
    expect(sheetTop(tester), closeTo(restTop, 0.5)); // back at rest
  });

  testWidgets('disposing mid animation is clean', (tester) async {
    await tester.pumpWidget(const _Host());
    host(tester).show();
    await tester.pump(const Duration(milliseconds: 120));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
