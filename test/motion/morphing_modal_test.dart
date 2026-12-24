import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _panel = ValueKey<String>('beui_modal_panel');

class _Host extends StatefulWidget {
  const _Host({
    this.placement = BeuiModalPlacement.bottom,
    this.refuse = false,
    this.tallB = false,
    this.keyboard = 0,
    this.labels,
  });

  final BeuiModalPlacement placement;
  final bool refuse;
  final bool tallB;
  final double keyboard;
  final BeuiMessages? labels;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  String? viewId;
  int closes = 0;
  bool popover = false;
  final FocusNode actionA = FocusNode(debugLabel: 'action a');
  final FocusNode actionB = FocusNode(debugLabel: 'action b');

  void open(String id) => setState(() => viewId = id);
  void close() => setState(() => viewId = null);

  @override
  void dispose() {
    actionA.dispose();
    actionB.dispose();
    super.dispose();
  }

  Widget _view() => switch (viewId) {
    'a' => SizedBox(
      height: 80,
      child: Center(
        child: TextButton(
          focusNode: actionA,
          onPressed: () {},
          child: const Text('VIEW A'),
        ),
      ),
    ),
    'b' => SizedBox(
      height: widget.tallB ? 2000 : 240,
      child: Center(
        // A popover opened inside the modal's own content: an overlay on top of
        // the modal's, so Escape must close only this one.
        child: BeuiOverlay(
          open: popover,
          onDismiss: () => setState(() => popover = false),
          barrier: false,
          overlayBuilder: (context, animation, link) => const Align(
            alignment: Alignment.topLeft,
            child: Padding(
              padding: EdgeInsets.all(8),
              child: ColoredBox(
                color: Color(0xFFFFFFFF),
                child: SizedBox(
                  width: 120,
                  height: 40,
                  child: Center(child: Text('POPOVER')),
                ),
              ),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('VIEW B'),
              TextButton(
                focusNode: actionB,
                onPressed: () => setState(() => popover = true),
                child: const Text('OPEN POPOVER'),
              ),
            ],
          ),
        ),
      ),
    ),
    _ => const SizedBox.shrink(),
  };

  @override
  Widget build(BuildContext context) {
    // The keyboard inset sits above MaterialApp: the modal's overlay mounts in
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
          body: Stack(
            children: [
              BeuiMorphingModal(
                viewId: viewId,
                placement: widget.placement,
                labels: widget.labels,
                onClose: () {
                  closes++;
                  if (!widget.refuse) setState(() => viewId = null);
                },
                child: _view(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

void main() {
  testWidgets('the outgoing view is inert, and going back at once is safe', (
    tester,
  ) async {
    var view = 'a';
    final taps = <String>[];
    late StateSetter set;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              set = setState;
              final shown = view;
              return BeuiMorphingModal(
                viewId: shown,
                label: 'Wallet',
                onClose: () {},
                child: SizedBox(
                  height: 80,
                  child: Center(
                    child: TextButton(
                      onPressed: () => taps.add(shown),
                      child: Text('GO $shown'),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    set(() => view = 'b');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.text('GO a'), findsOneWidget, reason: 'still fading out');
    await tester.tap(find.text('GO b'));
    expect(taps, ['b']);
    set(() => view = 'a');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();
    expect(find.text('GO a'), findsOneWidget);
    expect(find.text('GO b'), findsNothing);
    expect(find.bySemanticsLabel('Wallet'), findsOneWidget);
  });

  _HostState host(WidgetTester t) => t.state<_HostState>(find.byType(_Host));
  double panelHeight(WidgetTester t) => t.getSize(find.byKey(_panel)).height;

  testWidgets('opens and closes', (tester) async {
    await tester.pumpWidget(const _Host());
    expect(find.text('VIEW A'), findsNothing);

    host(tester).open('a');
    await tester.pumpAndSettle();
    expect(find.text('VIEW A'), findsOneWidget);

    host(tester).close();
    await tester.pumpAndSettle();
    expect(find.text('VIEW A'), findsNothing);
  });

  testWidgets('backdrop tap and Esc close', (tester) async {
    await tester.pumpWidget(const _Host());
    host(tester).open('a');
    await tester.pumpAndSettle();

    await tester.tapAt(
      const Offset(10, 10),
    ); // backdrop (panel is bottom-center)
    await tester.pump();
    expect(host(tester).closes, 1);
    await tester.pumpAndSettle();

    host(tester).open('a');
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(host(tester).closes, 2);
  });

  testWidgets('morphs height + swaps content between views', (tester) async {
    await tester.pumpWidget(const _Host());
    host(tester).open('a');
    await tester.pumpAndSettle();
    final hA = panelHeight(tester);
    expect(find.text('VIEW A'), findsOneWidget);

    host(tester).open('b'); // taller view
    await tester.pump(); // view swaps; new height measured post-frame
    await tester.pump(); // SPRING_PANEL retargets to the measured height
    await tester.pump(const Duration(milliseconds: 80)); // mid-spring
    final hMid = panelHeight(tester);
    await tester.pumpAndSettle();
    final hB = panelHeight(tester);

    expect(find.text('VIEW B'), findsOneWidget);
    expect(find.text('VIEW A'), findsNothing);
    expect(hB, greaterThan(hA)); // morphed taller
    expect(hMid, greaterThan(hA));
    expect(hMid, lessThan(hB)); // mid-morph, i.e. animating not snapping
  });

  testWidgets('bottom placement sits near the bottom', (tester) async {
    await tester.pumpWidget(const _Host(placement: BeuiModalPlacement.bottom));
    host(tester).open('a');
    await tester.pumpAndSettle();
    final screen = tester.getSize(find.byType(MaterialApp));
    expect(
      tester.getBottomLeft(find.byKey(_panel)).dy,
      greaterThan(screen.height * 0.6),
    );
    // inset-4 with pb-4: 32px above the bottom edge.
    expect(
      tester.getBottomLeft(find.byKey(_panel)).dy,
      closeTo(screen.height - 32, 1),
    );
  });

  testWidgets('Esc closes only the popover opened inside the modal', (
    tester,
  ) async {
    await tester.pumpWidget(const _Host());
    host(tester).open('b');
    await tester.pumpAndSettle();

    await tester.tap(find.text('OPEN POPOVER'));
    await tester.pumpAndSettle();
    expect(find.text('POPOVER'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('POPOVER'), findsNothing); // the innermost layer
    expect(host(tester).closes, 0); // the modal stays open
    expect(find.text('VIEW B'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(host(tester).closes, 1); // now the modal closes
  });

  testWidgets('a refused close keeps the modal open', (tester) async {
    await tester.pumpWidget(const _Host(refuse: true));
    host(tester).open('a');
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(host(tester).closes, 1);
    expect(find.text('VIEW A'), findsOneWidget);
  });

  testWidgets('a view change hands focus to the new view', (tester) async {
    await tester.pumpWidget(const _Host());
    host(tester).open('a');
    await tester.pumpAndSettle();
    host(tester).actionA.requestFocus();
    await tester.pump();
    expect(host(tester).actionA.hasFocus, isTrue);

    host(tester).open('b');
    await tester.pumpAndSettle();
    expect(host(tester).actionB.hasFocus, isTrue);
  });

  testWidgets('the backdrop is labelled Close modal and takes labels', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(const _Host());
    host(tester).open('a');
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Close modal'), findsOneWidget);
    semantics.dispose();

    final custom = tester.ensureSemantics();
    await tester.pumpWidget(const _Host(labels: {'close': 'Schliessen'}));
    host(tester).open('a');
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Schliessen'), findsOneWidget);
    custom.dispose();
  });

  testWidgets('the panel stays above the keyboard and within the screen', (
    tester,
  ) async {
    await tester.pumpWidget(const _Host(keyboard: 300, tallB: true));
    host(tester).open('b');
    await tester.pumpAndSettle();

    final screen = tester.getSize(find.byType(MaterialApp));
    expect(
      tester.getBottomLeft(find.byKey(_panel)).dy,
      closeTo(screen.height - 300 - 32, 1),
    );
    expect(panelHeight(tester), lessThanOrEqualTo(screen.height - 300 - 48));
  });

  testWidgets('a tall view is capped and scrolls at 360x640', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(const _Host(tallB: true));
    host(tester).open('b');
    await tester.pumpAndSettle();

    expect(panelHeight(tester), lessThanOrEqualTo(640 - 48));
    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(tester.getSize(find.byKey(_panel)).width, closeTo(328, 1));
  });

  testWidgets('disposing mid animation is clean', (tester) async {
    await tester.pumpWidget(const _Host());
    host(tester).open('a');
    await tester.pump(const Duration(milliseconds: 120));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
