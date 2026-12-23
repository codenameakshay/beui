// Regressions found in the review of the micro interactions.
import 'package:beui/beui.dart';
import 'package:beui/src/motion/micro/_micro_button.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Widget child, {bool reduce = false, double textScale = 1}) =>
    MaterialApp(
      theme: ThemeData(extensions: [BeuiColors.light()]),
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: reduce,
            textScaler: TextScaler.linear(textScale),
          ),
          child: Scaffold(body: Center(child: child)),
        ),
      ),
    );

Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

double _opacityOf(WidgetTester tester, Finder finder) => tester
    .widgetList<Opacity>(
      find.ancestor(of: finder, matching: find.byType(Opacity)),
    )
    .fold(1.0, (product, layer) => product * layer.opacity);

Finder _painter(String name) => find.byWidgetPredicate(
  (widget) =>
      widget is CustomPaint && widget.painter.runtimeType.toString() == name,
);

void main() {
  testWidgets('switch: a leaving face keeps its state and takes no taps', (
    tester,
  ) async {
    var mounts = 0;
    var taps = 0;
    var id = 'a';
    late StateSetter rebuild;
    await tester.pumpWidget(
      _host(
        StatefulBuilder(
          builder: (context, setState) {
            rebuild = setState;
            final shown = id;
            return MicroSwitch(
              id: shown,
              face: (progress) => shown == 'a'
                  ? GestureDetector(
                      onTap: () => taps++,
                      behavior: HitTestBehavior.opaque,
                      child: _Mounted(
                        onMount: () => mounts++,
                        child: const SizedBox(width: 90, height: 40),
                      ),
                    )
                  : const SizedBox(width: 20, height: 20),
            );
          },
        ),
      ),
    );
    final corner = tester.getTopLeft(find.byType(_Mounted));
    await tester.tapAt(corner + const Offset(4, 20));
    expect(taps, 1);
    rebuild(() => id = 'b');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.byType(_Mounted), findsOneWidget);
    expect(mounts, 1);
    await tester.tapAt(corner + const Offset(4, 20));
    expect(taps, 1);
  });

  testWidgets('delete: a double tap on the tick deletes once', (tester) async {
    var deletes = 0;
    await tester.pumpWidget(
      _host(BeuiDeleteButton(onDelete: () async => deletes++)),
    );
    await tester.tap(find.byType(BeuiDeleteButton));
    await _run(tester, 400);
    final tick = tester.getCenter(find.bySemanticsLabel('Confirm delete'));
    await tester.tapAt(tick);
    await tester.pump(const Duration(milliseconds: 16));
    await tester.tapAt(tick);
    await _run(tester, 400);
    expect(deletes, 1);
    await _run(tester, 3000);
  });

  testWidgets('delete: a press anywhere else cancels', (tester) async {
    await tester.pumpWidget(_host(const BeuiDeleteButton()));
    await tester.tap(find.byType(BeuiDeleteButton));
    await _run(tester, 400);
    expect(find.bySemanticsLabel('Confirm delete'), findsOneWidget);
    await tester.tapAt(const Offset(4, 4));
    await _run(tester, 400);
    expect(find.bySemanticsLabel('Confirm delete'), findsNothing);
  });

  testWidgets('disabled pills are dimmed once, not twice', (tester) async {
    await tester.pumpWidget(_host(const BeuiAddToCart(disabled: true)));
    expect(_opacityOf(tester, find.text('Add to cart')), 0.5);
    await tester.pumpWidget(_host(const BeuiDeleteButton(disabled: true)));
    expect(_opacityOf(tester, find.byIcon(LucideIcons.trash)), 0.5);
    await tester.pumpWidget(_host(const BeuiPasswordReveal(disabled: true)));
    expect(_opacityOf(tester, _painter('_EyePainter')), 0.5);
  });

  testWidgets('confetti: a second burst starts at once', (tester) async {
    late BuildContext inside;
    await tester.pumpWidget(
      _host(
        BeuiConfetti(
          seed: 1,
          child: Builder(
            builder: (context) {
              inside = context;
              return const SizedBox(width: 300, height: 300);
            },
          ),
        ),
      ),
    );
    for (var burst = 0; burst < 2; burst++) {
      final done = BeuiConfetti.burst(inside, count: 20);
      await _run(tester, 160);
      expect(
        tester.renderObject(_painter('_ConfettiPainter')),
        paints..rect(),
        reason: 'burst $burst',
      );
      await _run(tester, 4500);
      await done;
    }
  });

  testWidgets('back to top: the arrow is there the next time', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _host(
        Stack(
          children: [
            ListView.builder(
              controller: controller,
              itemCount: 60,
              itemBuilder: (_, i) => SizedBox(height: 50, child: Text('$i')),
            ),
            Center(child: BeuiBackToTop(controller: controller)),
          ],
        ),
      ),
    );
    // Just past the threshold, so the button hides while its arrow launches.
    controller.jumpTo(320);
    await _run(tester, 600);
    final arrow = find.descendant(
      of: find.byType(BeuiBackToTop),
      matching: find.byType(MicroGlyph),
    );
    await tester.tap(arrow);
    await _run(tester, 900);
    expect(controller.offset, 0);
    controller.jumpTo(320);
    await _run(tester, 900);
    expect(_opacityOf(tester, arrow), closeTo(1, 0.01));
  });

  group('clap', () {
    testWidgets('scrolling the page by the button does not clap', (
      tester,
    ) async {
      var claps = 0;
      await tester.pumpWidget(
        _host(
          ListView(
            children: [
              const SizedBox(height: 300),
              Center(child: BeuiClapButton(onClapsChange: (n) => claps = n)),
              const SizedBox(height: 1200),
            ],
          ),
        ),
      );
      final drag = await tester.startGesture(
        tester.getCenter(find.byType(BeuiClapButton)),
      );
      await tester.pump(const Duration(milliseconds: 50));
      await drag.moveBy(const Offset(0, -40));
      await _run(tester, 1000);
      await drag.up();
      await _run(tester, 1500);
      expect(claps, 0);
    });

    testWidgets('an owner that refuses keeps its count on show', (
      tester,
    ) async {
      await tester.pumpWidget(_host(const BeuiClapButton(count: 7, claps: 0)));
      await tester.tap(find.byType(BeuiClapButton));
      await _run(tester, 1600);
      expect(find.bySemanticsLabel('Clap, 7 claps'), findsOneWidget);
    });

    testWidgets('reduced motion fades the bubble where it rests', (
      tester,
    ) async {
      await tester.pumpWidget(_host(const BeuiClapButton(), reduce: true));
      await tester.tap(find.byType(BeuiClapButton));
      await _run(tester, 32);
      final bubble = find.text('+');
      expect(bubble, findsOneWidget);
      final early = tester.getCenter(bubble);
      await _run(tester, 400);
      expect(tester.getCenter(bubble), early);
      await _run(tester, 1600);
    });
  });

  testWidgets('download: a late or broken report does no harm', (tester) async {
    late ValueChanged<double> report;
    await tester.pumpWidget(
      _host(
        BeuiDownloadButton(
          onDownload: (send) async {
            report = send;
            // Nothing to divide by yet.
            send(0 / 0);
            send(0.4);
          },
        ),
      ),
    );
    await tester.tap(find.byType(BeuiDownloadButton));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.bySemanticsLabel('Downloaded'), findsWidgets);
    report(0.1);
    await tester.pump();
    expect(find.bySemanticsLabel('Downloaded'), findsWidgets);
    await _run(tester, 2500);
  });

  testWidgets('resend: the cooldown charges across the whole pill', (
    tester,
  ) async {
    await tester.pumpWidget(_host(const BeuiResendButton(seconds: 4)));
    await _run(tester, 2000);
    final charge = find.descendant(
      of: find.byType(BeuiResendButton),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is ClipRect &&
            widget.clipper.runtimeType.toString() == '_ChargeClipper',
      ),
    );
    final box = tester.renderObject<RenderBox>(charge);
    expect(box.size, tester.getSize(find.byType(BeuiResendButton)));
    final clip = tester.widget<ClipRect>(charge).clipper!.getClip(box.size);
    expect(clip.width / box.size.width, closeTo(0.5, 0.05));
  });

  testWidgets('pin and clap hug their content in a wide parent', (
    tester,
  ) async {
    await tester.pumpWidget(_host(const BeuiPinButton()));
    expect(tester.getSize(find.byType(BeuiPinButton)).width, lessThan(120));
    await tester.pumpWidget(_host(const BeuiClapButton()));
    await tester.tap(find.byType(BeuiClapButton));
    await _run(tester, 400);
    final chip = find
        .ancestor(of: find.text('+'), matching: find.byType(Container))
        .first;
    expect(tester.getSize(chip).height, 28);
    expect(tester.getSize(chip).width, lessThan(48));
    await _run(tester, 1500);
  });

  group('password', () {
    testWidgets('an owner can take its controller and focus node back', (
      tester,
    ) async {
      final text = TextEditingController(text: 'hunter2');
      final focus = FocusNode();
      addTearDown(text.dispose);
      addTearDown(focus.dispose);
      await tester.pumpWidget(
        _host(BeuiPasswordReveal(controller: text, focusNode: focus)),
      );
      await tester.pumpWidget(_host(const BeuiPasswordReveal()));
      expect(tester.takeException(), isNull);
      expect(find.text('hunter2'), findsOneWidget);
    });

    testWidgets('the letters line up with the field at large text', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          BeuiPasswordReveal(controller: TextEditingController(text: 'WWW')),
          textScale: 2,
        ),
      );
      await tester.tap(find.bySemanticsLabel('Show password'));
      await tester.pump();
      final cell = find.byWidgetPredicate(
        (widget) => widget.runtimeType.toString() == '_RunCell',
      );
      // The test font is as wide as its size: 14px at twice the scale.
      expect(tester.getSize(cell.first).width, 28);
      await _run(tester, 1500);
    });
  });

  group('reactions', () {
    final many = [
      for (var i = 0; i < 7; i++)
        BeuiReaction(
          id: '$i',
          label: 'Reaction $i',
          icon: const Icon(LucideIcons.star, size: 20),
          color: const Color(0xFF0EA5E9),
        ),
    ];

    testWidgets('a tray of seven shows and takes the seventh', (tester) async {
      String? picked;
      await tester.pumpWidget(
        _host(
          BeuiReactionPicker(
            reactions: many,
            onValueChange: (value) => picked = value,
          ),
        ),
      );
      await tester.tap(find.byType(BeuiReactionPicker));
      await _run(tester, 900);
      await tester.tap(find.bySemanticsLabel('Reaction 6'));
      await _run(tester, 1200);
      expect(picked, '6');
    });

    testWidgets('the hover blob glides from one option to the next', (
      tester,
    ) async {
      await tester.pumpWidget(_host(const BeuiReactionPicker()));
      await tester.tap(find.byType(BeuiReactionPicker));
      await _run(tester, 900);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(find.bySemanticsLabel('Like')));
      await _run(tester, 300);
      final blob = find.byWidgetPredicate(
        (widget) => widget.runtimeType.toString() == '_Blob',
      );
      double left() => tester
          .widget<Positioned>(
            find.descendant(of: blob, matching: find.byType(Positioned)),
          )
          .left!;
      final start = left();
      await mouse.moveTo(tester.getCenter(find.bySemanticsLabel('Love')));
      await _run(tester, 32);
      expect(left(), greaterThan(start));
      expect(left(), lessThan(start + 36));
      await _run(tester, 400);
      expect(left(), closeTo(start + 38, 0.5));
    });

    testWidgets('a press while the tray closes opens it again', (tester) async {
      await tester.pumpWidget(_host(const BeuiReactionPicker()));
      await tester.tap(find.byType(BeuiReactionPicker));
      await _run(tester, 900);
      await tester.tap(find.byType(BeuiReactionPicker));
      await _run(tester, 48);
      await tester.tap(find.byType(BeuiReactionPicker));
      await _run(tester, 900);
      expect(find.bySemanticsLabel('Love'), findsOneWidget);
    });
  });

  testWidgets('task: scrolling a list by its row does not check it', (
    tester,
  ) async {
    final changes = <bool>[];
    await tester.pumpWidget(
      _host(
        ListView(
          children: [
            const SizedBox(height: 300),
            BeuiTaskCheck(
              onCheckedChange: changes.add,
              child: const Text('Water the plants'),
            ),
            const SizedBox(height: 1200),
          ],
        ),
      ),
    );
    final row = find.text('Water the plants');
    await tester.drag(row, const Offset(0, -60));
    await tester.pumpAndSettle();
    expect(changes, isEmpty);
    await tester.tap(row);
    await _run(tester, 1200);
    expect(changes, [true]);
  });

  testWidgets('star: a hop peaks halfway through each star\'s turn', (
    tester,
  ) async {
    await tester.pumpWidget(_host(const BeuiStarRating()));
    await tester.tap(find.bySemanticsLabel('3 of 5 stars'));
    var lowest = 0.0;
    var at = 0;
    for (var t = 0; t < 420; t += 14) {
      await tester.pump(const Duration(milliseconds: 14));
      final face = find
          .descendant(
            of: find.bySemanticsLabel('1 of 5 stars'),
            matching: find.byType(Transform),
          )
          .at(1);
      final dy = tester.widget<Transform>(face).transform.getTranslation().y;
      if (dy < lowest) {
        lowest = dy;
        at = t;
      }
    }
    expect(lowest, lessThan(-5));
    expect(at, inInclusiveRange(150, 230));
    await _run(tester, 600);
  });
}

class _Mounted extends StatefulWidget {
  const _Mounted({required this.onMount, required this.child});

  final VoidCallback onMount;
  final Widget child;

  @override
  State<_Mounted> createState() => _MountedState();
}

class _MountedState extends State<_Mounted> {
  @override
  void initState() {
    super.initState();
    widget.onMount();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
