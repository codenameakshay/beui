// A rebuild with a new target, or a new face, mid-motion continues from the
// value on screen rather than restarting.
import 'package:beui/src/motion/micro/_micro_button.dart';
import 'package:beui/src/tokens/motion.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _frames(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  testWidgets('a new target mid-move continues from the current value', (
    tester,
  ) async {
    var value = -1.0;
    Widget tween(double target) => MicroTween(
      target: target,
      motion: beuiSpringPress,
      builder: (context, v) {
        value = v;
        return const SizedBox();
      },
    );

    await tester.pumpWidget(tween(0));
    expect(value, 0);
    await tester.pumpWidget(tween(1));
    await _frames(tester, 100);
    final before = value;
    expect(before, greaterThan(0.2));
    expect(before, lessThan(0.95), reason: 'still moving when retargeted');

    await tester.pumpWidget(tween(0.5));
    await tester.pump(const Duration(milliseconds: 16));
    // A restart from zero would show about 0 here; continuing shows about
    // the value it had.
    expect(value, closeTo(before, 0.2));
    expect(value, greaterThan(0.1));
  });

  testWidgets('a rebuild with the same face keeps its progress', (
    tester,
  ) async {
    var progress = -1.0;
    Widget switcher(Object id) => MicroSwitch(
      id: id,
      face: (p) {
        progress = p;
        return const SizedBox();
      },
    );

    await tester.pumpWidget(switcher('a'));
    await tester.pumpWidget(switcher('b'));
    await _frames(tester, 100);
    final before = progress;
    expect(before, greaterThan(0));
    expect(before, lessThan(1));

    // A parent rebuilds with the same face, passing a new closure.
    await tester.pumpWidget(switcher('b'));
    await tester.pump(const Duration(milliseconds: 16));
    expect(progress, closeTo(before, 0.2));
  });
}
