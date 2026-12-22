import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _panel = ValueKey<String>('beui_center_morph_modal_panel');

class _Host extends StatefulWidget {
  const _Host({
    this.dismissible = true,
    this.showCloseButton = true,
    this.disableAnimations = false,
    this.labels,
    this.bodyHeight = 40,
  });

  final bool dismissible;
  final bool showCloseButton;
  final bool disableAnimations;
  final BeuiMessages? labels;
  final double bodyHeight;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  bool open = false;
  final List<bool> changes = <bool>[];

  void show() => setState(() => open = true);
  void hide() => setState(() => open = false);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: BeuiTextTheme.trackingNormal(
        ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
      ),
      builder: (context, child) {
        if (!widget.disableAnimations) return child!;
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        );
      },
      home: Scaffold(
        body: BeuiCenterMorphModal(
          open: open,
          dismissible: widget.dismissible,
          showCloseButton: widget.showCloseButton,
          label: 'Demo modal',
          labels: widget.labels,
          onOpenChange: (v) {
            changes.add(v);
            setState(() => open = v);
          },
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: SizedBox(
              height: widget.bodyHeight,
              child: const Text('MODAL BODY'),
            ),
          ),
        ),
      ),
    );
  }
}

/// Settles at 1ms granularity and returns the fake-clock time it took.
///
/// `pumpAndSettle`'s default 100ms step quantises a 430ms envelope up to 700ms
/// and a 140ms one up to 400ms, which is too coarse to tell the two apart.
Future<int> _settleMs(WidgetTester tester) async {
  final start = tester.binding.clock.now();
  await tester.pumpAndSettle(const Duration(milliseconds: 1));
  return tester.binding.clock.now().difference(start).inMilliseconds;
}

void main() {
  _HostState host(WidgetTester t) => t.state<_HostState>(find.byType(_Host));

  testWidgets('a press beside the panel closes it, one on it does not', (
    tester,
  ) async {
    await tester.pumpWidget(const _Host());
    host(tester).show();
    await tester.pumpAndSettle();
    final panel = tester.getRect(find.byKey(_panel));
    await tester.tapAt(panel.bottomCenter - const Offset(0, 8));
    await tester.pumpAndSettle();
    expect(host(tester).changes, isEmpty);
    await tester.tapAt(panel.centerLeft - const Offset(40, 0));
    await tester.pumpAndSettle();
    expect(host(tester).changes, [false]);
  });

  testWidgets('open shows content', (tester) async {
    await tester.pumpWidget(const _Host());
    expect(find.text('MODAL BODY'), findsNothing);

    host(tester).show();
    await tester.pumpAndSettle();
    expect(find.text('MODAL BODY'), findsOneWidget);
    expect(find.byKey(_panel), findsOneWidget);
  });

  testWidgets('unfold runs the source 430ms envelope', (tester) async {
    // CENTER_UNFOLD_TRANSITION is `{ duration: 0.43 }`. A frame-sampled screen
    // capture cannot resolve this (Flutter web paints far fewer frames per
    // wall-clock second than the DOM reference), so pin it here instead.
    await tester.pumpWidget(const _Host());
    host(tester).show();
    final ms = await _settleMs(tester);

    expect(
      ms,
      inInclusiveRange(430, 450),
      reason: 'the unfold must run the full 430ms envelope, no more',
    );
    expect(find.byKey(_panel), findsOneWidget);
  });

  testWidgets('the fold back runs 300ms, faster than the unfold', (
    tester,
  ) async {
    // CENTER_FOLD_TRANSITION is `{ duration: 0.3 }`: folding back is quicker
    // than unfolding, because the user is done with it.
    await tester.pumpWidget(const _Host());
    host(tester).show();
    await tester.pumpAndSettle();

    host(tester).hide();
    final ms = await _settleMs(tester);
    expect(ms, inInclusiveRange(300, 320));
    expect(find.text('MODAL BODY'), findsNothing);
  });

  testWidgets('reduced motion shortens the envelope to 140ms', (tester) async {
    // The counterpart to the test above: the envelope is not merely *present*
    // under reduced motion, it collapses to the 140ms movement-free arrival.
    await tester.pumpWidget(const _Host(disableAnimations: true));
    host(tester).show();
    final ms = await _settleMs(tester);

    expect(ms, inInclusiveRange(140, 160));
    expect(find.byKey(_panel), findsOneWidget);
  });

  testWidgets('onOpenChange(false) on barrier dismiss', (tester) async {
    await tester.pumpWidget(const _Host());
    host(tester).show();
    await tester.pumpAndSettle();

    // Panel is centered; tap near the corner for the barrier.
    await tester.tapAt(const Offset(8, 8));
    await tester.pump();
    expect(host(tester).changes, contains(false));
    await tester.pumpAndSettle();
    expect(find.text('MODAL BODY'), findsNothing);
  });

  testWidgets('onOpenChange(false) on Esc', (tester) async {
    await tester.pumpWidget(const _Host());
    host(tester).show();
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(host(tester).changes.last, isFalse);
  });

  testWidgets('close button dismisses', (tester) async {
    await tester.pumpWidget(const _Host());
    host(tester).show();
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(LucideIcons.x));
    await tester.pump();
    expect(host(tester).changes.last, isFalse);
    await tester.pumpAndSettle();
    expect(find.text('MODAL BODY'), findsNothing);
  });

  testWidgets('non-dismissible ignores barrier taps', (tester) async {
    await tester.pumpWidget(const _Host(dismissible: false));
    host(tester).show();
    await tester.pumpAndSettle();

    await tester.tapAt(const Offset(8, 8));
    await tester.pump();
    expect(host(tester).changes, isEmpty);
    expect(find.text('MODAL BODY'), findsOneWidget);
  });

  testWidgets('reduced motion still opens and closes', (tester) async {
    await tester.pumpWidget(const _Host(disableAnimations: true));
    host(tester).show();
    await tester.pumpAndSettle();
    expect(find.text('MODAL BODY'), findsOneWidget);

    await tester.tapAt(const Offset(8, 8));
    await tester.pumpAndSettle();
    expect(find.text('MODAL BODY'), findsNothing);
    expect(host(tester).changes.last, isFalse);
  });

  testWidgets('hides close button when showCloseButton is false', (
    tester,
  ) async {
    await tester.pumpWidget(const _Host(showCloseButton: false));
    host(tester).show();
    await tester.pumpAndSettle();
    expect(find.byIcon(LucideIcons.x), findsNothing);
    expect(find.text('MODAL BODY'), findsOneWidget);
  });

  // --- Ported from upstream: backdrop and close labels, keyboard activation of
  // the close button, a tall panel that scrolls, and disposal mid animation.

  testWidgets('the backdrop and close button are named, and take labels', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(const _Host());
    host(tester).show();
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Dismiss modal'), findsOneWidget);
    expect(find.bySemanticsLabel('Close modal'), findsOneWidget);
    semantics.dispose();

    final custom = tester.ensureSemantics();
    await tester.pumpWidget(
      const _Host(labels: {'close': 'Schliessen', 'dismiss': 'Abbrechen'}),
    );
    host(tester).show();
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Abbrechen'), findsOneWidget);
    expect(find.bySemanticsLabel('Schliessen'), findsOneWidget);
    custom.dispose();
  });

  testWidgets('the close button closes from the keyboard alone', (
    tester,
  ) async {
    await tester.pumpWidget(const _Host());
    host(tester).show();
    await tester.pumpAndSettle();

    // Focus the close button the way Tab would, then press Enter.
    Focus.of(tester.element(find.byIcon(LucideIcons.x))).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(host(tester).changes.last, isFalse);
    await tester.pumpAndSettle();
    expect(find.text('MODAL BODY'), findsNothing);
  });

  testWidgets('a tall panel keeps its height inside a scroll view', (
    tester,
  ) async {
    // Upstream's `overflow-y-auto` sits on the layer around the panel, so the
    // panel keeps its natural height and the layer scrolls it at 360x640.
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(const _Host(bodyHeight: 1200));
    host(tester).show();
    await tester.pumpAndSettle();

    expect(tester.getSize(find.byKey(_panel)).height, greaterThan(1200));
    expect(tester.getSize(find.byKey(_panel)).width, closeTo(328, 1));
    expect(find.byType(SingleChildScrollView), findsOneWidget);

    // The bottom of the panel is reachable by scrolling the layer.
    final top = tester.getRect(find.byKey(_panel)).top;
    await tester.dragFrom(const Offset(180, 500), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byKey(_panel)).top, lessThan(top - 200));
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
