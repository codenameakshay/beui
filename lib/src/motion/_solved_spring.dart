/// One spring, solved exactly for whatever time has gone by, so it can be sent
/// somewhere new at any moment.
///
/// Package-internal. Not exported from `lib/beui.dart`.
///
/// Port of the source's `lib/spring.ts`, which Arc Dock and Volvelle use in
/// place of Framer Motion: each keeps many of these and steps them all from one
/// ticker. Everything else springs through `_engine.dart`.
library;

import 'dart:math' as math;

/// A value that springs toward [goal], stepped by its owner once a frame.
class BeuiSolvedSpring {
  /// Creates a spring at rest at [x].
  BeuiSolvedSpring(this.x) : goal = x;

  /// Where the spring is.
  double x;

  /// How fast it moves, in units a second.
  double v = 0;

  /// Where it is going.
  double goal;

  double _w = 20;
  double _z = 1;
  double _wait = 0;

  /// Sends the spring to [goal] in about [time] seconds, after [wait] seconds.
  /// A [damp] below 1 overshoots.
  void to(double goal, {double time = 0.3, double damp = 1, double wait = 0}) {
    this.goal = goal;
    _w = 5.2 / time;
    _z = damp;
    _wait = wait;
  }

  /// Puts the spring at [x], at rest.
  void set(double x) {
    this.x = goal = x;
    v = _wait = 0;
  }

  /// Moves on by [dt] seconds, or straight to the goal with [snap]. Returns
  /// whether the spring is still moving.
  bool step(double dt, {bool snap = false}) {
    final w = _w;
    final z = _z;
    final d = x - goal;
    if (snap || (d.abs() < 4e-4 && v.abs() < 4e-3)) {
      set(goal);
      return false;
    }
    if (_wait > 0) {
      _wait -= dt;
      return true;
    }
    final e = math.exp(-z * w * dt);
    if (z >= 1) {
      final c = v + w * d;
      x = goal + (d + c * dt) * e;
      v = (v - c * w * dt) * e;
    } else {
      final q = w * math.sqrt(1 - z * z);
      final c = (v + z * w * d) / q;
      final cos = math.cos(q * dt);
      final sin = math.sin(q * dt);
      x = goal + e * (d * cos + c * sin);
      v = e * ((c * q - z * w * d) * cos - (d * q + z * w * c) * sin);
    }
    return true;
  }
}
