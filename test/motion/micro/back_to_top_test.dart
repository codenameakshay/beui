import 'package:beui/src/motion/micro/back_to_top.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support.dart';

Widget _list(ScrollController controller, {int rows = 60}) => SizedBox(
  height: 200,
  child: Stack(
    children: [
      ListView.builder(
        controller: controller,
        itemCount: rows,
        itemBuilder: (context, row) =>
            SizedBox(height: 40, child: Text('row $row')),
      ),
      Positioned(
        right: 8,
        bottom: 8,
        child: BeuiBackToTop(controller: controller, threshold: 120),
      ),
    ],
  ),
);

final _button = find.bySemanticsLabel('Back to top');

void main() {
  testWidgets('hidden at the top, shown once scrolled past the threshold', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(beuiTestApp(_list(controller)));
    await tester.pumpAndSettle();
    expect(_button, findsNothing);
    controller.jumpTo(400);
    await tester.pumpAndSettle();
    expect(_button, findsOneWidget);
    handle.dispose();
  });

  testWidgets('a press scrolls smoothly back to the top', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(beuiTestApp(_list(controller)));
    controller.jumpTo(600);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BeuiBackToTop));
    await tester.pumpAndSettle();
    expect(controller.offset, 0);
  });

  testWidgets('reduced motion jumps to the top', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(beuiTestApp(reduce: true, _list(controller)));
    controller.jumpTo(600);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BeuiBackToTop));
    await tester.pump();
    expect(controller.offset, 0);
  });

  testWidgets('a controller with no clients and a short list never show', (
    tester,
  ) async {
    final detached = ScrollController();
    addTearDown(detached.dispose);
    await tester.pumpWidget(
      beuiTestApp(BeuiBackToTop(controller: detached, threshold: 0)),
    );
    await tester.pumpAndSettle();
    expect(_button, findsNothing);
    expect(tester.takeException(), isNull);

    final short = ScrollController();
    addTearDown(short.dispose);
    await tester.pumpWidget(beuiTestApp(_list(short, rows: 2)));
    await tester.pumpAndSettle();
    expect(_button, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('disposing mid press does not throw', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(beuiTestApp(_list(controller)));
    controller.jumpTo(600);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BeuiBackToTop));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
