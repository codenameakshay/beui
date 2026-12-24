import 'package:beui/src/motion/micro/bookmark_button.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support.dart';

Widget _app({
  bool? saved,
  String? name,
  bool showLabel = true,
  bool reduce = false,
  bool disabled = false,
  ValueChanged<bool>? onChanged,
}) => beuiTestApp(
  BeuiBookmarkButton(
    saved: saved,
    name: name,
    showLabel: showLabel,
    disabled: disabled,
    onSavedChange: onChanged,
  ),
  reduce: reduce,
);

void main() {
  testWidgets('tap saves; the name reads as Save {name}', (tester) async {
    final handle = tester.ensureSemantics();
    bool? reported;
    await tester.pumpWidget(
      _app(name: 'Report', onChanged: (value) => reported = value),
    );
    expect(find.bySemanticsLabel('Save Report'), findsOneWidget);
    await tester.tap(find.byType(BeuiBookmarkButton));
    await tester.pumpAndSettle();
    expect(reported, isTrue);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Save Report')),
      isSemantics(isButton: true, hasToggledState: true, isToggled: true),
    );
    handle.dispose();
  });

  testWidgets('disabled ignores taps', (tester) async {
    var calls = 0;
    await tester.pumpWidget(_app(disabled: true, onChanged: (_) => calls++));
    await tester.tap(find.byType(BeuiBookmarkButton), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(calls, 0);
  });

  testWidgets('Space toggles when focused', (tester) async {
    var calls = 0;
    await tester.pumpWidget(_app(onChanged: (_) => calls++));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(calls, 1);
  });

  testWidgets('icon-only mode still names the button', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(showLabel: false));
    expect(find.bySemanticsLabel('Save'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('reduced motion shows the saved state at once', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(reduce: true, saved: true));
    await tester.pump();
    expect(
      tester.getSemantics(find.bySemanticsLabel('Save')),
      isSemantics(hasToggledState: true, isToggled: true),
    );
    handle.dispose();
  });

  testWidgets('disposing mid animation does not throw', (tester) async {
    await tester.pumpWidget(_app());
    await tester.tap(find.byType(BeuiBookmarkButton));
    await tester.pump(const Duration(milliseconds: 80));
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
