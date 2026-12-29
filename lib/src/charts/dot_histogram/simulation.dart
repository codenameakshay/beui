/// Critically damped dot-stream simulation for [BeuiDotHistogram].
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'model.dart';

/// Stable per-dot noise in `[0, 1)` so rain and stream always match.
double dotNoise(double n) {
  final s = math.sin(n * 12.9898) * 43758.5453;
  return s - s.floorToDouble();
}

// Per-second rates tuned specifically for this chart's dot stream.
const double _pourOutX = 6.5;
const double _pourOutY = 10.0;
const double _pourBackX = 10.0;
const double _pourBackY = 7.0;
const double _restRate = 9.0;
const double _followRate = 18.0;
const double _colorRate = 14.0;
const double _boxRate = 26.0;
const double _hop = 260.0;

const double _outSpread = 0.65;
const double _backSpread = 0.35;
const double _rainSpread = 0.75;

/// Bounds of the brush selection box in plot layout pixels.
class BrushBox {
  /// Creates a selection box.
  const BrushBox({required this.left, required this.right, required this.top});

  /// Left edge in pixels.
  final double left;

  /// Right edge in pixels.
  final double right;

  /// Top edge in pixels.
  final double top;
}

/// Animated selection box state owned by [DotSimulation].
class SimBox {
  /// Left edge in pixels.
  double left = 0;

  /// Right edge in pixels.
  double right = 0;

  /// Top edge in pixels.
  double top = 0;

  /// Box opacity in `[0, 1]`.
  double alpha = 0;

  /// Copies edges from [other].
  void copyFrom(BrushBox other) {
    left = other.left;
    right = other.right;
    top = other.top;
  }
}

/// Per-frame target snapshot fed into [stepDotSimulation].
class DotScene {
  /// Creates a scene snapshot.
  const DotScene({
    required this.mask,
    required this.bins,
    required this.hover,
    required this.hasRange,
    required this.box,
    required this.height,
  });

  /// `1` for each selected dot.
  final Uint8List mask;

  /// Column index of each dot.
  final Uint16List bins;

  /// Hovered column index, or `-1`.
  final int hover;

  /// Whether a selection range exists.
  final bool hasRange;

  /// Visible selection box, or null while hidden.
  final BrushBox? box;

  /// Plot height in layout pixels.
  final double height;
}

/// Spring state for all dots, keeping position and velocity across redirects.
class DotSimulation {
  /// Allocates typed buffers for [count] dots.
  DotSimulation(this.count)
    : x = Float32List(count),
      y = Float32List(count),
      r = Float32List(count),
      vx = Float32List(count),
      vy = Float32List(count),
      gx = Float32List(count),
      gy = Float32List(count),
      gvx = Float32List(count),
      gvy = Float32List(count),
      px = Float32List(count),
      py = Float32List(count),
      pr = Float32List(count),
      wait = Float32List(count),
      rank = Float32List(count),
      stream = Uint8List(count),
      heat = Float32List(count),
      lit = Float32List(count),
      travel = Float32List(count),
      tone = Float32List(count) {
    for (var i = 0; i < count; i++) {
      // Precompute tone multiplier per dot to avoid repeated sin() on paint.
      tone[i] = dotNoise(i + 0.5) < 0.35 ? 0.58 : 1.0;
    }
  }

  /// Total dot count.
  final int count;

  /// Dot center X.
  final Float32List x;

  /// Dot center Y.
  final Float32List y;

  /// Dot radius.
  final Float32List r;

  /// Dot velocity X.
  final Float32List vx;

  /// Dot velocity Y.
  final Float32List vy;

  /// Guide center X.
  final Float32List gx;

  /// Guide center Y.
  final Float32List gy;

  /// Guide velocity X.
  final Float32List gvx;

  /// Guide velocity Y.
  final Float32List gvy;

  /// Active target layout.
  DotLayout? target;

  /// Previous target X while [wait] is positive.
  final Float32List px;

  /// Previous target Y while [wait] is positive.
  final Float32List py;

  /// Previous target radius while [wait] is positive.
  final Float32List pr;

  /// Delay remaining before leaving previous target, in seconds.
  final Float32List wait;

  /// Selection chronological rank in `[0, 1]`.
  final Float32List rank;

  /// `1` while a dot belongs to the timeline or is returning from it.
  final Uint8List stream;

  /// True when moving toward or resting in the timeline view.
  bool away = false;

  /// Eased selected amount in `[0, 1]`.
  final Float32List heat;

  /// Eased hover amount in `[0, 1]`.
  final Float32List lit;

  /// Eased remaining travel amount in `[0, 1]`.
  final Float32List travel;

  /// Precomputed per-dot loose tone flag (`1.0` or `0.58`).
  final Float32List tone;

  /// Eased dim amount when a range is active.
  double dim = 0;

  /// Eased timeline axis opacity.
  double axis = 0;

  /// Animated selection box state.
  final SimBox box = SimBox();

  /// Elapsed simulation time in seconds.
  double time = 0;

  /// Whether the first rain or settle has begun.
  bool started = false;
}

/// Puts every dot at [layout] with zero motion.
void settleDotSimulation(DotSimulation sim, DotLayout layout) {
  sim.target = layout;
  sim.x.setAll(0, layout.x);
  sim.y.setAll(0, layout.y);
  sim.r.setAll(0, layout.r);
  sim.gx.setAll(0, layout.x);
  sim.gy.setAll(0, layout.y);
  sim.vx.fillRange(0, sim.count, 0);
  sim.vy.fillRange(0, sim.count, 0);
  sim.gvx.fillRange(0, sim.count, 0);
  sim.gvy.fillRange(0, sim.count, 0);
  sim.wait.fillRange(0, sim.count, 0);
  sim.travel.fillRange(0, sim.count, 0);
}

/// Drops every dot in from above the plot, bottom rows first.
void rainDotSimulation(DotSimulation sim, DotLayout layout, double height) {
  settleDotSimulation(sim, layout);
  for (var i = 0; i < sim.count; i++) {
    final depth = 1 - layout.y[i] / (height > 0 ? height : 1);
    sim.x[i] += (dotNoise(i + 5) - 0.5) * 36;
    sim.y[i] = -12 - dotNoise(i + 7) * height * 0.35;
    sim.gx[i] = sim.x[i];
    sim.gy[i] = sim.y[i];
    sim.wait[i] = (depth * 0.6 + dotNoise(i + 11) * 0.4) * _rainSpread;
  }
  sim.px.setAll(0, sim.x);
  sim.py.setAll(0, sim.y);
  sim.pr.setAll(0, sim.r);
}

/// Sends dots toward [layout]; outbound leaves oldest first, return newest first.
void pourDotSimulation(
  DotSimulation sim,
  DotLayout layout,
  bool away,
  Uint8List mask,
  Float32List rank,
) {
  final current = sim.target ?? layout;
  for (var i = 0; i < sim.count; i++) {
    if (sim.wait[i] <= 0) {
      sim.px[i] = current.x[i];
      sim.py[i] = current.y[i];
      sim.pr[i] = current.r[i];
    }
    if (away && mask[i] == 1) {
      sim.stream[i] = 1;
      sim.rank[i] = rank[i];
      sim.wait[i] = rank[i] * _outSpread + dotNoise(i + 3) * 0.12;
    } else if (sim.stream[i] == 1) {
      sim.wait[i] = (1 - sim.rank[i]) * _backSpread + dotNoise(i + 3) * 0.08;
    } else {
      sim.wait[i] = 0;
    }
  }
  sim.target = layout;
  sim.away = away;
}

/// Advances [sim] by [dt] seconds. Returns false once everything rests.
bool stepDotSimulation(DotSimulation sim, DotScene scene, double dt) {
  final target = sim.target;
  if (target == null) return false;
  sim.time += dt;
  final time = sim.time;
  final follow = math.exp(-_followRate * dt);
  final rest = math.exp(-_restRate * dt);
  final rateX = sim.away ? _pourOutX : _pourBackX;
  final rateY = sim.away ? _pourOutY : _pourBackY;
  final decayX = math.exp(-rateX * dt);
  final decayY = math.exp(-rateY * dt);
  final color = 1 - math.exp(-_colorRate * dt);
  final swell = scene.height * 0.075;
  final travelScale = scene.height > 0 ? scene.height * 0.4 : 1.0;
  var active = false;

  for (var i = 0; i < sim.count; i++) {
    final heat = scene.mask[i].toDouble();
    if (heat != 0 && sim.heat[i] < 0.02 && !sim.away && sim.stream[i] == 0) {
      sim.vy[i] -= _hop * (0.35 + dotNoise(i + 13) * 0.65);
    }
    sim.heat[i] += (heat - sim.heat[i]) * color;
    if (heat != 0 && sim.heat[i] < 0.02) sim.heat[i] = 0.02;
    final lit = scene.bins[i] == scene.hover ? 1.0 : 0.0;
    sim.lit[i] += (lit - sim.lit[i]) * color;
    if ((heat - sim.heat[i]).abs() > 0.01 || (lit - sim.lit[i]).abs() > 0.01) {
      active = true;
    }

    final waiting = sim.wait[i] > 0;
    if (waiting) {
      sim.wait[i] -= dt;
      active = true;
    }
    final tx = waiting ? sim.px[i] : target.x[i];
    final ty = waiting ? sim.py[i] : target.y[i];
    final tr = waiting ? sim.pr[i] : target.r[i];
    final streaming = sim.stream[i] == 1;

    // Guide: exact critically damped step; differing axis rates bend the arc.
    final wx = streaming ? rateX : _restRate;
    final wy = streaming ? rateY : _restRate;
    final ex = streaming ? decayX : rest;
    final ey = streaming ? decayY : rest;
    var d = sim.gx[i] - tx;
    var k = (sim.gvx[i] + wx * d) * dt;
    sim.gx[i] = tx + (d + k) * ex;
    sim.gvx[i] = (sim.gvx[i] - wx * k) * ex;
    final left = sim.gx[i] - tx;
    d = sim.gy[i] - ty;
    k = (sim.gvy[i] + wy * d) * dt;
    sim.gy[i] = ty + (d + k) * ey;
    sim.gvy[i] = (sim.gvy[i] - wy * k) * ey;
    final above = sim.gy[i] - ty;

    // Shared current that drifts neighbors together and fades on arrival.
    var bx = sim.gx[i];
    var by = sim.gy[i];
    final travel = streaming
        ? math.min(1.0, math.sqrt(left * left + above * above) / travelScale)
        : 0.0;
    sim.travel[i] += (travel - sim.travel[i]) * color;
    if (streaming) {
      final reach = sim.travel[i] * swell;
      bx +=
          reach *
          (math.sin(by * 0.022 + time * 2.4) + (dotNoise(i + 9) - 0.5) * 1.1);
      by +=
          reach *
          (math.cos(bx * 0.016 - time * 2) -
              0.7 +
              (dotNoise(i + 17) - 0.5) * 1.5);
    }

    d = sim.x[i] - bx;
    k = (sim.vx[i] + _followRate * d) * dt;
    sim.x[i] = bx + (d + k) * follow;
    sim.vx[i] = (sim.vx[i] - _followRate * k) * follow;
    final offX = d;
    d = sim.y[i] - by;
    k = (sim.vy[i] + _followRate * d) * dt;
    sim.y[i] = by + (d + k) * follow;
    sim.vy[i] = (sim.vy[i] - _followRate * k) * follow;
    sim.r[i] += (tr - sim.r[i]) * (1 - rest);

    if (left.abs() + above.abs() + offX.abs() + d.abs() > 0.08 ||
        sim.vx[i].abs() + sim.vy[i].abs() > 1 ||
        sim.travel[i] > 0.004) {
      active = true;
    } else if (!waiting && !sim.away) {
      sim.stream[i] = 0;
    }
  }

  double ease(double value, double goal, double rate) {
    final next = goal + (value - goal) * math.exp(-rate * dt);
    if ((next - goal).abs() > 0.004) active = true;
    return next;
  }

  sim.dim = ease(sim.dim, scene.hasRange ? 1 : 0, 10);
  sim.axis = ease(sim.axis, sim.away ? 1 : 0, sim.away ? 5 : 12);
  final box = sim.box;
  if (scene.box != null) {
    if (box.alpha < 0.02) box.copyFrom(scene.box!);
    box.left = ease(box.left, scene.box!.left, _boxRate);
    box.right = ease(box.right, scene.box!.right, _boxRate);
    box.top = ease(box.top, scene.box!.top, _boxRate);
  }
  box.alpha = ease(box.alpha, scene.box != null ? 1 : 0, 22);
  return active;
}

/// Jumps [sim] straight to its end state for reduced motion and resizes.
void finishDotSimulation(DotSimulation sim, DotScene scene) {
  final target = sim.target;
  if (target != null) settleDotSimulation(sim, target);
  for (var i = 0; i < sim.count; i++) {
    sim.heat[i] = scene.mask[i].toDouble();
    sim.lit[i] = scene.bins[i] == scene.hover ? 1 : 0;
    if (!sim.away) sim.stream[i] = 0;
  }
  sim.dim = scene.hasRange ? 1 : 0;
  sim.axis = sim.away ? 1 : 0;
  if (scene.box != null) sim.box.copyFrom(scene.box!);
  sim.box.alpha = scene.box != null ? 1 : 0;
}
