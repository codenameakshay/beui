import 'package:beui/src/motion/micro/copy_button.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support.dart';

void _mockClipboard({required bool fail}) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData' && fail) {
          throw PlatformException(code: 'denied');
        }
        return null;
      });
}

Widget _app({
  Object? value,
  ValueChanged<String>? onCopy,
  bool showLabel = false,
  bool reduce = false,
  bool disabled = false,
}) => beuiTestApp(
  BeuiCopyButton(
    value: value ?? 'npx shadcn@latest add @beui/copy-button',
    onCopy: onCopy,
    showLabel: showLabel,
    disabled: disabled,
    timeout: const Duration(milliseconds: 1600),
  ),
  reduce: reduce,
);

void main() {
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  testWidgets(
    'copies the text and confirms only after the clipboard accepts it',
    (tester) async {
      _mockClipboard(fail: false);
      String? copied;
      await tester.pumpWidget(_app(onCopy: (text) => copied = text));
      await tester.tap(find.byType(BeuiCopyButton));
      await tester.pumpAndSettle();
      expect(copied, 'npx shadcn@latest add @beui/copy-button');
      expect(find.bySemanticsLabel('Copied'), findsOneWidget);
    },
  );

  testWidgets('a failed clipboard write shows no success', (tester) async {
    _mockClipboard(fail: true);
    var calls = 0;
    await tester.pumpWidget(_app(onCopy: (_) => calls++));
    await tester.tap(find.byType(BeuiCopyButton));
    await tester.pumpAndSettle();
    expect(calls, 0);
    expect(find.bySemanticsLabel('Copy'), findsOneWidget);
  });

  testWidgets('the copied state settles back after the timeout', (
    tester,
  ) async {
    _mockClipboard(fail: false);
    await tester.pumpWidget(_app());
    await tester.tap(find.byType(BeuiCopyButton));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Copied'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1700));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Copy'), findsOneWidget);
  });

  testWidgets('a function value is read at click time', (tester) async {
    _mockClipboard(fail: false);
    var text = 'first';
    String? copied;
    await tester.pumpWidget(
      _app(value: () => text, onCopy: (value) => copied = value),
    );
    text = 'second';
    await tester.tap(find.byType(BeuiCopyButton));
    await tester.pumpAndSettle();
    expect(copied, 'second');
  });

  testWidgets('disabled ignores taps', (tester) async {
    _mockClipboard(fail: false);
    var calls = 0;
    await tester.pumpWidget(_app(disabled: true, onCopy: (_) => calls++));
    await tester.tap(find.byType(BeuiCopyButton), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(calls, 0);
  });

  testWidgets('Enter copies when focused', (tester) async {
    _mockClipboard(fail: false);
    var calls = 0;
    await tester.pumpWidget(_app(onCopy: (_) => calls++));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(calls, 1);
  });

  testWidgets('reduced motion confirms in a single frame', (tester) async {
    _mockClipboard(fail: false);
    await tester.pumpWidget(_app(reduce: true, showLabel: true));
    await tester.tap(find.byType(BeuiCopyButton));
    await tester.pump();
    await tester.pump();
    // With a label, the visible word is the name and the live region repeats it.
    expect(find.bySemanticsLabel('Copied'), findsWidgets);
  });

  testWidgets('disposing mid animation cancels the reset timer', (
    tester,
  ) async {
    _mockClipboard(fail: false);
    await tester.pumpWidget(_app());
    await tester.tap(find.byType(BeuiCopyButton));
    await tester.pump(const Duration(milliseconds: 80));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
    expect(tester.takeException(), isNull);
  });
}
