import 'package:beui/src/motion/_solved_spring.dart';
import 'package:flutter_test/flutter_test.dart';

/// Steps [spring] through [seconds] in frames of [dt].
void _run(BeuiSolvedSpring spring, double seconds, double dt) {
  for (var i = 0; i < (seconds / dt).round(); i++) {
    spring.step(dt);
  }
}

void main() {
  for (final damp in [1.0, 0.6]) {
    test('lands in the same place at any frame rate (damp $damp)', () {
      final fast = BeuiSolvedSpring(0)..to(1, damp: damp);
      final slow = BeuiSolvedSpring(0)..to(1, damp: damp);
      _run(fast, 0.1, 1 / 1000);
      _run(slow, 0.1, 1 / 50);
      expect(fast.x, closeTo(slow.x, 1e-9));
      expect(fast.v, closeTo(slow.v, 1e-7));
      expect(fast.x, inExclusiveRange(0, 1.2));
    });
  }

  test('keeps its speed when it is sent somewhere new', () {
    final spring = BeuiSolvedSpring(0)..to(1);
    _run(spring, 0.05, 0.01);
    final speed = spring.v;
    spring.to(0);
    expect(spring.v, speed);
    spring.step(0.001);
    expect(spring.x, greaterThan(0));
    expect(spring.v, lessThan(speed));
  });

  test('waits, then settles exactly on its goal', () {
    final spring = BeuiSolvedSpring(0)..to(1, wait: 0.05);
    expect(spring.step(0.03), isTrue);
    expect(spring.x, 0);
    _run(spring, 2, 0.01);
    expect(spring.step(0.01), isFalse);
    expect(spring.x, 1);
    expect(spring.v, 0);
  });

  test('snap goes straight there', () {
    final spring = BeuiSolvedSpring(0)..to(5, wait: 1);
    expect(spring.step(0.016, snap: true), isFalse);
    expect(spring.x, 5);
  });
}
