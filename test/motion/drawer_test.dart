import 'package:beui/beui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _panel = ValueKey<String>('beui_drawer_panel');

/// Panel width at the default 800px test surface (w-80).
const double _w = 320;

class _Host extends StatefulWidget {
  const _Host({
    this.side = BeuiDrawerSide.right,
    this.dismissible = true,
    this.reduce = false,
    this.refuse = false,
    this.textScale = 1,
    this.child,
  });
  final BeuiDrawerSide side;
  final bool dismissible;
  final bool reduce;

  /// When true the owner ignores every close request.
  final bool refuse;
  final double textScale;
  final Widget? child;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  bool open = false;
  int changes = 0;
  final FocusNode opener = FocusNode(debugLabel: 'opener');

  void show() => setState(() => open = true);
  void hide() => setState(() => open = false);

  @override
  void dispose() {
    opener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: BeuiTextTheme.trackingNormal(
        ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
      ),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: widget.reduce,
          textScaler: TextScaler.linear(widget.textScale),
        ),
        child: child!,
      ),
      home: Scaffold(
        body: Stack(
          children: [
            Center(
              child: Focus(
                focusNode: opener,
                child: TextButton(onPressed: show, child: const Text('OPENER')),
              ),
            ),
            BeuiDrawer(
              open: open,
              side: widget.side,
              dismissible: widget.dismissible,
              label: 'Menu',
              onOpenChange: (v) {
                changes++;
                if (!widget.refuse) setState(() => open = v);
              },
              child: widget.child ?? const Center(child: Text('DRAWER')),
            ),
          ],
        ),
      ),
    );
  }
}

_HostState _host(WidgetTester t) => t.state<_HostState>(find.byType(_Host));

/// Advances the fake clock in 16ms frames, so the overlay and the panel's
/// own controllers step the way they do on a device.
Future<void> step(WidgetTester t, int ms) async {
  for (var i = 0; i < ms; i += 16) {
    await t.pump(const Duration(milliseconds: 16));
  }
}

/// The panel's left edge, measured from where it sits fully in place.
double panelLeft(WidgetTester t) => t.getTopLeft(find.byKey(_panel)).dx;

/// Distance the panel is pushed off its resting place toward the right edge.
double offsetRight(WidgetTester t) {
  final screen = t.view.physicalSize.width / t.view.devicePixelRatio;
  return panelLeft(t) - (screen - _w);
}

/// Whether the focused element sits inside the drawer's overlay.
bool focusInsideDrawer(WidgetTester t) {
  final ctx = FocusManager.instance.primaryFocus?.context;
  var inside = false;
  ctx?.visitAncestorElements((e) {
    if (e.widget is BeuiOverlay) inside = true;
    return !inside;
  });
  return inside;
}

void main() {
  testWidgets('Escape does not close a drawer that may not be dismissed', (
    tester,
  ) async {
    final asked = <bool>[];
    await tester.pumpWidget(
      MaterialApp(
        home: BeuiDrawer(
          open: true,
          dismissible: false,
          onOpenChange: asked.add,
          child: const Text('panel'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(asked, isEmpty);
  });

  testWidgets('opens and closes', (tester) async {
    await tester.pumpWidget(const _Host());
    expect(find.text('DRAWER'), findsNothing);

    _host(tester).show();
    await tester.pumpAndSettle();
    expect(find.text('DRAWER'), findsOneWidget);

    _host(tester).hide();
    await tester.pump();
    expect(find.text('DRAWER'), findsOneWidget); // still exiting
    await tester.pumpAndSettle();
    expect(find.text('DRAWER'), findsNothing);
  });

  testWidgets('backdrop tap closes', (tester) async {
    await tester.pumpWidget(const _Host());
    _host(tester).show();
    await tester.pumpAndSettle();

    // The right-side panel is on the right; tap the barrier on the left.
    await tester.tapAt(const Offset(20, 300));
    await tester.pump();
    expect(_host(tester).changes, 1);
    await tester.pumpAndSettle();
    expect(find.text('DRAWER'), findsNothing);
  });

  testWidgets('Esc closes', (tester) async {
    await tester.pumpWidget(const _Host());
    _host(tester).show();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(_host(tester).changes, 1);
  });

  testWidgets('non-dismissible ignores backdrop taps', (tester) async {
    await tester.pumpWidget(const _Host(dismissible: false));
    _host(tester).show();
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(20, 300));
    await tester.pump();
    expect(_host(tester).changes, 0);
    expect(find.text('DRAWER'), findsOneWidget);
  });

  testWidgets('right pins to the right edge', (tester) async {
    await tester.pumpWidget(const _Host(side: BeuiDrawerSide.right));
    _host(tester).show();
    await tester.pumpAndSettle();
    final screen = tester.getSize(find.byType(MaterialApp));
    expect(
      tester.getTopRight(find.byKey(_panel)).dx,
      closeTo(screen.width, 0.5),
    );
  });

  testWidgets('left pins to the left edge', (tester) async {
    await tester.pumpWidget(const _Host(side: BeuiDrawerSide.left));
    _host(tester).show();
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byKey(_panel)).dx, closeTo(0, 0.5));
  });

  // ---- Motion: the source's clocks and curve -----------------------------

  testWidgets('slides in on the 450ms EASE_DRAWER curve', (tester) async {
    await tester.pumpWidget(const _Host());
    _host(tester).show();
    await step(tester, 16); // the portal shows and the slide starts
    await step(tester, 224); // about half of 450ms

    // A linear slide would be half-way (160px off); EASE_DRAWER is already
    // most of the way there by the midpoint.
    // The panel's own clock starts one frame after the overlay's: 208ms of
    // slide by now.
    final expected = _w * (1 - beuiEaseDrawer.transform(208 / 450));
    expect(offsetRight(tester), closeTo(expected, 20));
    expect(offsetRight(tester), greaterThan(0));

    await step(tester, 240); // past 450ms
    expect(offsetRight(tester), closeTo(0, 0.5));
  });

  testWidgets('exits on the 300ms clock, not the 450ms entrance', (
    tester,
  ) async {
    await tester.pumpWidget(const _Host());
    _host(tester).show();
    await tester.pumpAndSettle();

    _host(tester).hide();
    await step(tester, 16);
    await step(tester, 128); // 144ms of 300ms, counting from the first frame
    expect(
      offsetRight(tester),
      closeTo(_w * beuiEaseDrawer.transform(144 / 300), 20),
    );

    await step(tester, 176); // past 300ms: gone
    await tester.pump();
    expect(find.byKey(_panel), findsNothing);
  });

  testWidgets('a close mid slide starts from where the panel is', (
    tester,
  ) async {
    await tester.pumpWidget(const _Host());
    _host(tester).show();
    await step(tester, 16);
    await step(tester, 160);
    final before = offsetRight(tester);
    expect(before, greaterThan(20));
    expect(before, lessThan(_w - 20));

    _host(tester).hide();
    await step(tester, 16);
    // No jump: the first frame of the exit is within a frame's travel.
    expect(offsetRight(tester), closeTo(before, 25));
  });

  testWidgets('reopening mid exit starts from where the panel is', (
    tester,
  ) async {
    await tester.pumpWidget(const _Host());
    _host(tester).show();
    await tester.pumpAndSettle();
    _host(tester).hide();
    await step(tester, 16);
    await step(tester, 128);
    final before = offsetRight(tester);
    expect(before, greaterThan(20));

    _host(tester).show();
    await step(tester, 16);
    expect(offsetRight(tester), closeTo(before, 25));
    await tester.pumpAndSettle();
    expect(offsetRight(tester), closeTo(0, 0.5));
  });

  testWidgets('reduced motion fades and does not move', (tester) async {
    await tester.pumpWidget(const _Host(reduce: true));
    _host(tester).show();
    await step(tester, 16);
    await step(tester, 64);
    expect(offsetRight(tester), closeTo(0, 0.5));

    final fade = tester.widget<Opacity>(
      find
          .ancestor(of: find.byKey(_panel), matching: find.byType(Opacity))
          .first,
    );
    expect(fade.opacity, inInclusiveRange(0.01, 0.99));

    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Opacity>(
            find
                .ancestor(
                  of: find.byKey(_panel),
                  matching: find.byType(Opacity),
                )
                .first,
          )
          .opacity,
      closeTo(1, 0.001),
    );
  });

  testWidgets('dispose mid animation is clean', (tester) async {
    await tester.pumpWidget(const _Host());
    _host(tester).show();
    await step(tester, 16);
    await step(tester, 96);
    _host(tester).hide();
    await step(tester, 48);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
  });

  // ---- Swipe to dismiss --------------------------------------------------

  /// Drags the panel from its centre by [steps] moves of [dx] each, [gap]
  /// apart, then releases.
  Future<void> swipe(
    WidgetTester t, {
    required double dx,
    int steps = 1,
    int gapMs = 16,
    PointerDeviceKind kind = PointerDeviceKind.touch,
  }) async {
    final start = t.getCenter(find.byKey(_panel));
    final gesture = await t.startGesture(start, kind: kind);
    // Explicit timestamps: velocity comes from them, and test gestures
    // otherwise carry none.
    var now = Duration.zero;
    for (var i = 0; i < steps; i++) {
      now += Duration(milliseconds: gapMs);
      await gesture.moveBy(Offset(dx, 0), timeStamp: now);
      await t.pump(Duration(milliseconds: gapMs));
    }
    await gesture.up(timeStamp: now);
    await t.pump();
  }

  testWidgets('a fast flick toward the edge closes, however short', (
    tester,
  ) async {
    await tester.pumpWidget(const _Host());
    _host(tester).show();
    await tester.pumpAndSettle();
    // Three 30px moves 16ms apart: about 1800px/s, past the 500px/s fling.
    await swipe(tester, dx: 30, steps: 3);
    expect(_host(tester).changes, 1);
  });

  testWidgets('a slow drag past 35% of the width closes', (tester) async {
    await tester.pumpWidget(const _Host());
    _host(tester).show();
    await tester.pumpAndSettle();
    // 5 x 30px, 200ms apart: 150px (over 35% of 320) at 150px/s (under 500).
    await swipe(tester, dx: 30, steps: 5, gapMs: 200);
    expect(_host(tester).changes, 1);
  });

  testWidgets('a short slow drag springs back and does not close', (
    tester,
  ) async {
    await tester.pumpWidget(const _Host());
    _host(tester).show();
    await tester.pumpAndSettle();
    await swipe(tester, dx: 20, steps: 3, gapMs: 200); // 60px, 300px/s
    expect(_host(tester).changes, 0);
    await tester.pumpAndSettle();
    expect(offsetRight(tester), closeTo(0, 0.5));
    expect(find.byKey(_panel), findsOneWidget);
  });

  testWidgets('a swipe toward the page meets resistance', (tester) async {
    await tester.pumpWidget(const _Host());
    _host(tester).show();
    await tester.pumpAndSettle();
    final start = tester.getCenter(find.byKey(_panel));
    final gesture = await tester.startGesture(start);
    for (var i = 0; i < 5; i++) {
      await gesture.moveBy(const Offset(-20, 0));
      await tester.pump(const Duration(milliseconds: 200));
    }
    // 100px toward the page draws about 4px of movement.
    expect(offsetRight(tester), closeTo(-4, 1));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(_host(tester).changes, 0);
  });

  testWidgets('a mouse drag never swipes the panel shut', (tester) async {
    await tester.pumpWidget(const _Host());
    _host(tester).show();
    await tester.pumpAndSettle();
    await swipe(
      tester,
      dx: 40,
      steps: 5,
      gapMs: 200,
      kind: PointerDeviceKind.mouse,
    );
    expect(_host(tester).changes, 0);
  });

  testWidgets('an owner that refuses the close keeps the drawer open', (
    tester,
  ) async {
    await tester.pumpWidget(const _Host(refuse: true));
    _host(tester).show();
    await tester.pumpAndSettle();
    await swipe(tester, dx: 30, steps: 3);
    expect(_host(tester).changes, 1);
    await tester.pumpAndSettle();
    expect(find.byKey(_panel), findsOneWidget);
    expect(offsetRight(tester), closeTo(0, 0.5));
  });

  testWidgets('a non-dismissible drawer ignores swipes', (tester) async {
    await tester.pumpWidget(const _Host(dismissible: false));
    _host(tester).show();
    await tester.pumpAndSettle();
    await swipe(tester, dx: 40);
    expect(_host(tester).changes, 0);
  });

  // ---- Layers, focus and keyboard ----------------------------------------

  testWidgets('Esc closes only the innermost layer', (tester) async {
    await tester.pumpWidget(_nestedHost());
    _host(tester).show();
    await tester.pumpAndSettle();

    await tester.tap(find.text('NEST'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('nested-layer')), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('nested-layer')), findsNothing);
    expect(_host(tester).changes, 0);
    expect(find.text('DRAWER'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(_host(tester).changes, 1);
  });

  testWidgets('a tap on the backdrop closes only the innermost layer', (
    tester,
  ) async {
    await tester.pumpWidget(_nestedHost());
    _host(tester).show();
    await tester.pumpAndSettle();
    await tester.tap(find.text('NEST'));
    await tester.pumpAndSettle();

    // The inner layer's barrier covers the drawer, so a tap on the left
    // edge closes only the inner layer.
    await tester.tapAt(const Offset(20, 300));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('nested-layer')), findsNothing);
    expect(_host(tester).changes, 0);
    expect(find.text('DRAWER'), findsOneWidget);
  });

  testWidgets('focus moves in on open and Tab stays inside', (tester) async {
    await tester.pumpWidget(
      _Host(
        child: const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextButton(onPressed: null, child: Text('ONE')),
            TextButton(onPressed: null, child: Text('TWO')),
          ],
        ),
      ),
    );
    _host(tester).show();
    await tester.pumpAndSettle();
    expect(focusInsideDrawer(tester), isTrue);

    for (var i = 0; i < 6; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(
        focusInsideDrawer(tester),
        isTrue,
        reason: 'tab $i left the drawer',
      );
    }
  });

  testWidgets('focus returns to the opener on close', (tester) async {
    await tester.pumpWidget(const _Host());
    _host(tester).opener.requestFocus();
    await tester.pump();
    _host(tester).show();
    await tester.pumpAndSettle();
    expect(focusInsideDrawer(tester), isTrue);

    _host(tester).hide();
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus, _host(tester).opener);
  });

  testWidgets('the panel rises above the on-screen keyboard', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(viewInsets: const EdgeInsets.only(bottom: 300)),
          child: child!,
        ),
        home: Scaffold(
          body: BeuiDrawer(
            open: true,
            onOpenChange: (_) {},
            label: 'Menu',
            child: const Center(child: Text('DRAWER')),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(find.byKey(_panel)).dy, closeTo(300, 0.5));
  });

  testWidgets('lays out at 360x640 with text scale 2 and no overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _Host(
        textScale: 2,
        child: ListView(
          children: [
            for (var i = 0; i < 12; i++)
              const Text('A long menu entry that wraps at large text scales'),
          ],
        ),
      ),
    );
    _host(tester).show();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // 85% of 360px is narrower than the 320px panel.
    expect(tester.getSize(find.byKey(_panel)).width, closeTo(306, 0.5));
  });

  testWidgets('pins to the right edge under right-to-left text', (
    tester,
  ) async {
    await tester.pumpWidget(
      Directionality(textDirection: TextDirection.rtl, child: const _Host()),
    );
    _host(tester).show();
    await tester.pumpAndSettle();
    expect(tester.getTopRight(find.byKey(_panel)).dx, closeTo(800, 0.5));
  });
}

/// A drawer whose content holds a nested layer, with its own 'DRAWER' text.
_Host _nestedHost() => const _Host(
  child: Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text('DRAWER'),
      _Nested(key: ValueKey('nested-host')),
    ],
  ),
);

/// A layer opened from inside the drawer, to test which one Esc closes.
class _Nested extends StatefulWidget {
  const _Nested({super.key});

  @override
  State<_Nested> createState() => _NestedState();
}

class _NestedState extends State<_Nested> {
  bool inner = false;

  @override
  Widget build(BuildContext context) {
    return BeuiOverlay(
      open: inner,
      barrier: true,
      onDismiss: () => setState(() => inner = false),
      overlayBuilder: (context, animation, link) =>
          const Center(key: ValueKey('nested-layer'), child: Text('LAYER')),
      child: TextButton(
        onPressed: () => setState(() => inner = true),
        child: const Text('NEST'),
      ),
    );
  }
}
