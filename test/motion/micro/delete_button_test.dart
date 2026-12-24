import 'package:beui/src/motion/micro/delete_button.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support.dart';

Widget _app({
  Future<void> Function()? onDelete,
  bool disabled = false,
  bool reduce = false,
}) => beuiTestApp(
  BeuiDeleteButton(onDelete: onDelete, disabled: disabled),
  reduce: reduce,
);

/// Steps 16ms frames. A face that has just changed starts its entrance on the
/// first frame, so one long pump would show it at its starting opacity.
Future<void> _frames(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  testWidgets('bin asks, then confirm deletes and shows Deleted', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    var deleted = 0;
    await tester.pumpWidget(_app(onDelete: () async => deleted++));
    await tester.tap(find.bySemanticsLabel('Delete'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Confirm delete'), findsOneWidget);
    expect(find.bySemanticsLabel('Cancel'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Confirm delete'));
    // The spinner keeps running, so step frames rather than settle.
    await _frames(tester, 300);
    expect(deleted, 1);
    expect(find.bySemanticsLabel('Deleting'), findsOneWidget);
    // The delete finishes at about 900ms; Deleted then holds for 1.5s.
    await _frames(tester, 900);
    expect(find.bySemanticsLabel('Deleted'), findsOneWidget);
    await _frames(tester, 1600);
    await _frames(tester, 300);
    expect(find.bySemanticsLabel('Delete'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('cross cancels the confirm', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(onDelete: () async {}));
    await tester.tap(find.bySemanticsLabel('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Cancel'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Confirm delete'), findsNothing);
    handle.dispose();
  });

  testWidgets('Escape cancels the confirm from the keyboard', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(onDelete: () async {}));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Confirm delete'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Confirm delete'), findsNothing);
    handle.dispose();
  });

  testWidgets('a failed delete returns to the bin', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _app(onDelete: () async => throw StateError('nope')),
    );
    await tester.tap(find.bySemanticsLabel('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Confirm delete'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Delete'), findsOneWidget);
    expect(find.bySemanticsLabel('Deleted'), findsNothing);
    handle.dispose();
  });

  testWidgets('disabled ignores taps', (tester) async {
    final handle = tester.ensureSemantics();
    var calls = 0;
    await tester.pumpWidget(
      _app(disabled: true, onDelete: () async => calls++),
    );
    await tester.tap(find.bySemanticsLabel('Delete'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Confirm delete'), findsNothing);
    expect(calls, 0);
    handle.dispose();
  });

  testWidgets('reduced motion still shows the spinner state', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(reduce: true, onDelete: () async {}));
    await tester.tap(find.bySemanticsLabel('Delete'));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Confirm delete'));
    await _frames(tester, 300);
    expect(find.bySemanticsLabel('Deleting'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('disposing mid delete does not throw', (tester) async {
    await tester.pumpWidget(_app(onDelete: () async {}));
    await tester.tap(find.bySemanticsLabel('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Confirm delete'));
    await _frames(tester, 100);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
  });
}
