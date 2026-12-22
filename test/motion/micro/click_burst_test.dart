import 'package:beui/src/motion/micro/click_burst.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support.dart';

Widget _app({
  bool enabled = true,
  bool reduce = false,
  required VoidCallback onTap,
}) => beuiTestApp(
  reduce: reduce,
  BeuiClickBurst(
    enabled: enabled,
    seed: 3,
    child: GestureDetector(
      onTap: onTap,
      child: const SizedBox(width: 80, height: 48, child: Text('Tick')),
    ),
  ),
);

void main() {
  testWidgets('the child keeps its own taps and a burst starts', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(_app(onTap: () => taps++));
    await tester.tap(find.text('Tick'));
    await tester.pump();
    expect(taps, 1);
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.pumpAndSettle();
  });

  testWidgets('disabled taps reach the child but do not burst', (tester) async {
    var taps = 0;
    await tester.pumpWidget(_app(enabled: false, onTap: () => taps++));
    await tester.tap(find.text('Tick'));
    await tester.pump();
    expect(taps, 1);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('reduced motion draws no burst', (tester) async {
    await tester.pumpWidget(_app(reduce: true, onTap: () {}));
    await tester.tap(find.text('Tick'));
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('a keyboard activation inside bursts from the centre', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      beuiTestApp(
        BeuiClickBurst(
          seed: 3,
          child: ElevatedButtonLike(onPressed: () => taps++),
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(taps, 1);
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.pumpAndSettle();
  });

  testWidgets('disposing mid burst does not throw', (tester) async {
    await tester.pumpWidget(_app(onTap: () {}));
    await tester.tap(find.text('Tick'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });
}

/// A focusable child that activates on Enter, for the keyboard path. The focus
/// node is the child, so the key is handled where focus is.
class ElevatedButtonLike extends StatelessWidget {
  const ElevatedButtonLike({required this.onPressed, super.key});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Focus(
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.enter) {
          onPressed();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: const SizedBox(width: 80, height: 48, child: Text('Key')),
    );
  }
}
