/// A QR code that builds itself piece by piece, one clock running both ways.
///
/// Port of `components/motion/qr-code.tsx`.
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../locale/beui_locale.dart';
import '../theme/beui_colors.dart';
import '_qr_encoder.dart';

/// How the code arrives.
enum BeuiQrCodeVariant {
  /// Every piece flies in from [BeuiQrCode.origin] on a curved path.
  swarm,

  /// Every piece pops in place behind a ring spreading from the origin.
  ripple,

  /// Every piece drops into place behind a bar sweeping down.
  scan,

  /// Pieces rise as smoke and condense from the bottom row up.
  smoke,
}

/// English defaults for [BeuiQrCode]. Override per instance with `labels`.
const Map<String, String> beuiQrCodeMessages = {'label': 'QR code for {value}'};

/// Empty modules kept around the code on every side.
const int _quiet = 2;

/// Gap between the first and the last piece starting, in ms.
const double _spread = 600;

/// One piece's own arrival, in ms.
const double _pieceIn = 500;
const double _total = _spread + _pieceIn;

/// Taking the code down runs this much faster than building it.
const double _exitRate = 1.6;

/// Time constant for the clock turning around after a press mid-run, in ms.
const double _turnMs = 90;

/// Reduced motion keeps only an opacity fade of this length, in ms.
const double _reducedMs = 200;

/// Random offset added to each swarm piece's start, in ms.
const double _jitter = 70;

/// How far a swarm path bows outward, as a share of its length.
const double _bend = 0.14;
const double _bendSpread = 0.12;

/// Extra length of a piece at top speed, as a share of its size.
const double _stretch = 1.3;

/// Share of that stretch an eye takes.
const double _eyeStretch = 0.2;

/// How far a scan piece drops into place, in modules.
const double _drop = 1.6;

/// Height of the soft trail behind the scan bar, in px.
const double _scanTrail = 28;

/// Soft puffs in the smoke plume, their life, and when they are released.
const int _puffs = 90;
const double _puffLife = 560;
const double _smokeEmit = _spread * 0.9;

/// Width of the band puffs rise from, as a share of the canvas.
const double _smokeBand = 0.75;

/// A puff's radius at birth and at the end of its life, in modules.
const double _puffStart = 1.4;
const double _puffEnd = 3.6;

/// Peak opacity of one puff. Overlap builds the density.
const double _puffAlpha = 0.22;

/// How far a condensing piece drifts up into place, in modules.
const double _smokeDrift = 1;

const double _tau = math.pi * 2;

/// The critically damped settle the pieces follow (the source's spring).
const double _omega = 7;
final double _settleEnd = 1 - (1 + _omega) * math.exp(-_omega);
double _settle(double t) =>
    (1 - (1 + _omega * t) * math.exp(-_omega * t)) / _settleEnd;

/// Speed of [_settle] at t, peaking at t = 1 / omega.
double _speedAt(double t) => _omega * t * math.exp(1 - _omega * t);

double _clamp01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);

/// 32-bit multiply, as `Math.imul`, so the hash is the same on every platform.
int _imul(int a, int b) {
  final lo = (a & 0xFFFF) * b;
  final hi = (((a >>> 16) & 0xFFFF) * b & 0xFFFF) << 16;
  return (lo + hi) & 0xFFFFFFFF;
}

/// A stable pseudo-random number between 0 and 1 for a seed.
double _hash(int n) {
  var t = _imul(n ^ 0x9e3779b9, 0x85ebca6b);
  t = _imul(t ^ (t >>> 13), 0xc2b2ae35);
  return ((t ^ (t >>> 16)) & 0xFFFFFFFF) / 4294967296;
}

double _pow(double base, double exponent) =>
    math.pow(base, exponent).toDouble();

/// One thing that arrives: a data dot, or a whole finder eye.
class _Piece {
  _Piece({
    required this.eye,
    required this.x,
    required this.y,
    required this.side,
    required this.r,
  });

  final bool eye;

  /// Top-left corner, in px.
  final double x;
  final double y;

  /// Side, in px.
  final double side;

  /// Distance of its centre from the origin, 0 to 1.
  double d = 0;

  /// A small per-piece random value, 0 to 1.
  final double r;
}

class _Layout {
  _Layout({
    required this.cell,
    required this.dot,
    required this.radius,
    required this.pieces,
    required this.reach,
    required this.ox,
    required this.oy,
    required this.size,
  });

  final double cell;
  final double dot;
  final double radius;
  final List<_Piece> pieces;
  final double reach;
  final double ox;
  final double oy;
  final double size;
}

bool _isEye(int x, int y, int n) =>
    (x < 7 && y < 7) || (x >= n - 7 && y < 7) || (x < 7 && y >= n - 7);

_Layout _buildLayout(String value, double size, Offset origin) {
  final symbol = encodeQrBytes(value.isEmpty ? ' ' : value);
  final n = symbol.size;
  final cell = math.max(2.0, (size / (n + _quiet * 2)).floorToDouble());
  final gap = math.max(1.0, (cell * 0.12).roundToDouble());
  final dot = cell - gap;
  final start = ((size - n * cell) / 2).roundToDouble();
  final ox = origin.dx * size;
  final oy = origin.dy * size;
  final pieces = <_Piece>[];
  final eyeSide = cell * 7 - gap;
  final far = start + (n - 7) * cell;
  pieces
    ..add(_Piece(eye: true, x: start, y: start, side: eyeSide, r: _hash(-1)))
    ..add(_Piece(eye: true, x: far, y: start, side: eyeSide, r: _hash(-2)))
    ..add(_Piece(eye: true, x: start, y: far, side: eyeSide, r: _hash(-3)));
  for (var y = 0; y < n; y++) {
    for (var x = 0; x < n; x++) {
      if (symbol.isDark(x, y) && !_isEye(x, y, n)) {
        pieces.add(
          _Piece(
            eye: false,
            x: start + x * cell,
            y: start + y * cell,
            side: dot,
            r: _hash(y * n + x),
          ),
        );
      }
    }
  }
  var reach = 1.0;
  final distances = <double>[];
  for (final p in pieces) {
    final dx = p.x + p.side / 2 - ox;
    final dy = p.y + p.side / 2 - oy;
    final d = math.sqrt(dx * dx + dy * dy);
    distances.add(d);
    reach = math.max(reach, d);
  }
  for (var i = 0; i < pieces.length; i++) {
    pieces[i].d = distances[i] / reach;
  }
  return _Layout(
    cell: cell,
    dot: dot,
    radius: dot * 0.32,
    pieces: pieces,
    reach: reach,
    ox: ox,
    oy: oy,
    size: size,
  );
}

double _pieceStart(_Piece p, BeuiQrCodeVariant variant, double size) {
  final mid = (p.y + p.side / 2) / size;
  switch (variant) {
    case BeuiQrCodeVariant.scan:
      return _clamp01(mid) * _spread;
    case BeuiQrCodeVariant.smoke:
      return (1 - _clamp01(mid)) * (_spread - _jitter) + p.r * _jitter;
    case BeuiQrCodeVariant.ripple:
      return p.d * _spread;
    case BeuiQrCodeVariant.swarm:
      return p.d * (_spread - _jitter) + p.r * _jitter;
  }
}

Path _eyePath(double x, double y, double side, double cell, double radius) {
  final r = cell * 2;
  final outer = Path()
    ..addRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, side, side),
        Radius.circular(r),
      ),
    );
  final inner = Path()
    ..addRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x + cell, y + cell, side - cell * 2, side - cell * 2),
        Radius.circular(math.max(0, r - cell)),
      ),
    );
  final core = Path()
    ..addRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          x + cell * 2,
          y + cell * 2,
          side - cell * 4,
          side - cell * 4,
        ),
        Radius.circular(math.max(radius, r - cell * 2)),
      ),
    );
  return Path.combine(
    PathOperation.union,
    Path.combine(PathOperation.difference, outer, inner),
    core,
  );
}

/// A soft puff: a radial falloff in [ink], at [alpha].
Paint _puffPaint(Offset centre, double radius, Color ink, double alpha) {
  return Paint()
    ..shader = ui.Gradient.radial(
      centre,
      radius,
      [
        ink.withValues(alpha: ink.a * alpha),
        ink.withValues(alpha: ink.a * alpha * 0.55),
        ink.withValues(alpha: 0),
      ],
      const [0, 0.45, 1],
    );
}

/// The smoke: a haze over each condensing piece, and the rising puffs.
void _drawSmoke(Canvas canvas, _Layout layout, double clock, Color ink) {
  final size = layout.size;
  final cell = layout.cell;
  for (final p in layout.pieces) {
    final t =
        (clock - _pieceStart(p, BeuiQrCodeVariant.smoke, size)) / _pieceIn;
    if (t <= 0 || t >= 1) continue;
    final k = _settle(t);
    final half = p.side / 2;
    final haze = (p.eye ? half * 1.3 : cell * 1.6) * (1.4 - k);
    final centre = Offset(
      p.x + half,
      p.y + half + (1 - k) * cell * _smokeDrift,
    );
    canvas.drawCircle(
      centre,
      haze,
      _puffPaint(centre, haze, ink, 0.35 * math.min(1, t * 4) * (1 - k)),
    );
  }
  for (var i = 0; i < _puffs; i++) {
    final age = clock - (i / _puffs) * _smokeEmit;
    final u = age / _puffLife;
    if (u <= 0 || u >= 1) continue;
    final h1 = _hash(i * 3 + 1);
    final h2 = _hash(i * 3 + 2);
    final h3 = _hash(i * 3 + 3);
    final rise = size * (0.55 + 0.6 * h2) * (1 - (1 - u) * (1 - u));
    final curl = math.sin(h3 * _tau + u * 4) * cell * 2.4 * u;
    final x = size / 2 + (h1 - 0.5) * size * _smokeBand + curl;
    final y = size + cell * 2 - rise;
    final r = cell * (_puffStart + (_puffEnd - _puffStart) * u);
    final alpha = _puffAlpha * math.min(1, u * 6) * _pow(1 - u, 1.5);
    final centre = Offset(x, y);
    canvas.drawCircle(centre, r, _puffPaint(centre, r, ink, alpha));
  }
}

void _paintCode(
  Canvas canvas,
  _Layout layout,
  double clock,
  BeuiQrCodeVariant variant,
  bool reduce,
  Color ink,
  Color paper,
) {
  final size = layout.size;
  final cell = layout.cell;
  final dot = layout.dot;
  final radius = layout.radius;
  final pieces = layout.pieces;
  canvas.drawRect(Offset.zero & Size.square(size), Paint()..color = paper);
  final inkPaint = Paint()..color = ink;

  if (reduce) {
    final faded = Paint()
      ..color = ink.withValues(alpha: ink.a * clock / _total);
    final dots = Path();
    for (final p in pieces) {
      if (!p.eye) {
        dots.addRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(p.x, p.y, dot, dot),
            Radius.circular(radius),
          ),
        );
      }
    }
    canvas.drawPath(dots, faded);
    for (final p in pieces) {
      if (p.eye) {
        canvas.drawPath(_eyePath(p.x, p.y, p.side, cell, radius), faded);
      }
    }
    return;
  }

  // Landed pieces sit on whole pixels, so they share one path.
  final landedDots = Path();
  for (final p in pieces) {
    if (p.eye) continue;
    if (clock - _pieceStart(p, variant, size) >= _pieceIn) {
      landedDots.addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(p.x, p.y, dot, dot),
          Radius.circular(radius),
        ),
      );
    }
  }
  canvas.drawPath(landedDots, inkPaint);
  for (final p in pieces) {
    if (p.eye && clock - _pieceStart(p, variant, size) >= _pieceIn) {
      canvas.drawPath(_eyePath(p.x, p.y, p.side, cell, radius), inkPaint);
    }
  }

  // The wavefront each piece waits for, drawn faintly while it moves.
  final q = clock / _spread;
  if (q > 0 &&
      q < 1 &&
      (variant == BeuiQrCodeVariant.ripple ||
          variant == BeuiQrCodeVariant.scan)) {
    final fade = math.sin(math.pi * q);
    if (variant == BeuiQrCodeVariant.ripple) {
      canvas.drawCircle(
        Offset(layout.ox, layout.oy),
        q * layout.reach,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = ink.withValues(alpha: ink.a * 0.22 * fade),
      );
    } else {
      final y = q * size;
      canvas.drawRect(
        Rect.fromLTWH(0, y - _scanTrail, size, _scanTrail),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(0, y - _scanTrail),
            Offset(0, y),
            [
              ink.withValues(alpha: 0),
              ink.withValues(alpha: ink.a * 0.08 * fade),
            ],
          ),
      );
      canvas.drawRect(
        Rect.fromLTWH(0, y - 1, size, 1.5),
        Paint()..color = ink.withValues(alpha: ink.a * 0.3 * fade),
      );
    }
  }

  for (final p in pieces) {
    final t = (clock - _pieceStart(p, variant, size)) / _pieceIn;
    if (t <= 0 || t >= 1) continue;
    final k = _settle(t);
    final half = p.side / 2;
    final cx = p.x + half;
    final cy = p.y + half;
    canvas.save();
    switch (variant) {
      case BeuiQrCodeVariant.ripple:
        // Pops in place from a round seed.
        final alpha = math.min(1, t * 4);
        final paint = Paint()..color = ink.withValues(alpha: ink.a * alpha);
        canvas.translate(cx, cy);
        if (p.eye) {
          canvas.scale(k, k);
          canvas.drawPath(_eyePath(-half, -half, p.side, cell, radius), paint);
        } else {
          final s = dot * k;
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: Offset.zero, width: s, height: s),
              Radius.circular(s / 2 + (radius - s / 2) * k),
            ),
            paint,
          );
        }
      case BeuiQrCodeVariant.smoke:
        // Condenses out of the plume, drifting up into place.
        final paint = Paint()
          ..color = ink.withValues(alpha: ink.a * _pow(k, 1.4));
        canvas.translate(0, (1 - k) * cell * _smokeDrift);
        if (p.eye) {
          canvas.drawPath(_eyePath(p.x, p.y, p.side, cell, radius), paint);
        } else {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(p.x, p.y, dot, dot),
              Radius.circular(radius),
            ),
            paint,
          );
        }
      case BeuiQrCodeVariant.scan:
        // Drops a little way into place as the bar passes over it.
        final paint = Paint()
          ..color = ink.withValues(alpha: ink.a * math.min(1, t * 3));
        canvas.translate(0, -(1 - k) * cell * _drop);
        if (p.eye) {
          canvas.drawPath(_eyePath(p.x, p.y, p.side, cell, radius), paint);
        } else {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(p.x, p.y, dot, dot),
              Radius.circular(radius),
            ),
            paint,
          );
        }
      case BeuiQrCodeVariant.swarm:
        // A curved flight from the origin, bowing away from the centre line
        // so the paths fan out like a fountain.
        final ox = layout.ox;
        final oy = layout.oy;
        final dx = cx - ox;
        final dy = cy - oy;
        final side = dx < 0 ? 1 : -1;
        final bend = (_bend + _bendSpread * p.r) * side;
        final qx = ox + dx / 2 + dy * bend;
        final qy = oy + dy / 2 - dx * bend;
        final u = 1 - k;
        final x = u * u * ox + 2 * u * k * qx + k * k * cx;
        final y = u * u * oy + 2 * u * k * qy + k * k * cy;
        final angle = math.atan2(
          u * (qy - oy) + k * (cy - qy),
          u * (qx - ox) + k * (cx - qx),
        );
        const quarter = math.pi / 2;
        final rest = (angle / quarter).roundToDouble() * quarter;
        // Real speed along the curve: it stretches most where it is fastest.
        final v = _speedAt(t) * p.d;
        final eyeFactor = p.eye ? _eyeStretch : 1;
        final along = 1 + _stretch * v * eyeFactor;
        final across = 1 / along;
        final paint = Paint()
          ..color = ink.withValues(alpha: ink.a * math.min(1, t * 6));
        canvas.translate(x, y);
        // Faces its heading in flight and turns square as it settles.
        canvas.rotate(rest + (angle - rest) * (1 - k) * (1 - k));
        if (p.eye) {
          canvas.scale(along, across);
          canvas.drawPath(_eyePath(-half, -half, p.side, cell, radius), paint);
        } else {
          final l = dot * along;
          final w = dot * across;
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: Offset.zero, width: l, height: w),
              Radius.circular(
                math.min(w / 2, radius + (w / 2 - radius) * math.min(1, v * 2)),
              ),
            ),
            paint,
          );
        }
    }
    canvas.restore();
  }
  if (variant == BeuiQrCodeVariant.smoke) {
    _drawSmoke(canvas, layout, clock, ink);
  }
}

/// A QR code for [value] that builds itself on [shown] and takes itself down
/// again when [shown] turns off, playing the build backwards from wherever it
/// is. Four ways to arrive: [BeuiQrCodeVariant].
///
/// The code is `ECC` medium, byte mode, with a two-module quiet zone. Screen
/// readers hear the value while it is shown, and nothing while it is hidden.
///
/// ```dart
/// BeuiQrCode(value: 'https://beui.dev', shown: showCode)
/// ```
class BeuiQrCode extends StatefulWidget {
  /// Creates a QR code for [value].
  const BeuiQrCode({
    required this.value,
    required this.shown,
    this.variant = BeuiQrCodeVariant.swarm,
    this.size = 296,
    this.origin,
    this.ink = const Color(0xFF0A0A0A),
    this.paper = const Color(0xFFFFFFFF),
    this.onSettled,
    this.labels,
    super.key,
  });

  /// The text or URL the code encodes.
  final String value;

  /// Whether the code is drawn. Turning it on builds the code; turning it off
  /// plays the build backwards from wherever it is.
  final bool shown;

  /// How the code arrives.
  final BeuiQrCodeVariant variant;

  /// The side of the square canvas in logical pixels, quiet zone included.
  final double size;

  /// Where swarm pieces fly from and the ripple starts, as a fraction of the
  /// canvas (0,0 is the top left). Defaults to the bottom centre for swarm and
  /// the centre for ripple. Scan and smoke ignore it.
  final Offset? origin;

  /// The dot colour. Defaults to near-black.
  final Color ink;

  /// The background colour. Keep it light so cameras can read the code.
  final Color paper;

  /// Called when a build or a teardown finishes, with the [shown] value it
  /// ended on.
  final ValueChanged<bool>? onSettled;

  /// Overrides the built-in strings. The key is `label`, with `{value}`.
  final Map<String, String>? labels;

  @override
  State<BeuiQrCode> createState() => _BeuiQrCodeState();
}

class _BeuiQrCodeState extends State<BeuiQrCode>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final ValueNotifier<int> _frame = ValueNotifier<int>(0);
  // Read from the first frame only. The clock is never reset by a change of
  // `shown`, or a press would skip to the end.
  late double _clock = widget.shown ? _total : 0;
  double _rate = 0;
  double _target = 0;
  Duration _last = Duration.zero;
  bool _reduce = false;
  late bool _shown = widget.shown;
  _Layout? _layout;
  String? _layoutKey;

  Offset get _origin =>
      widget.origin ??
      switch (widget.variant) {
        BeuiQrCodeVariant.ripple => const Offset(0.5, 0.5),
        _ => const Offset(0.5, 1),
      };

  _Layout _layoutFor() {
    final origin = _origin;
    final key = '${widget.value}|${widget.size}|${origin.dx}|${origin.dy}';
    if (_layout == null || _layoutKey != key) {
      _layout = _buildLayout(widget.value, widget.size, origin);
      _layoutKey = key;
    }
    return _layout!;
  }

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = MediaQuery.disableAnimationsOf(context);
    if (!TickerMode.valuesOf(context).enabled) {
      // Off-stage: land on the right face at once.
      _ticker.stop();
      _clock = _shown ? _total : 0;
      _frame.value++;
    }
  }

  @override
  void didUpdateWidget(covariant BeuiQrCode oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.shown != _shown) {
      _shown = widget.shown;
      _run();
    }
    if (!_ticker.isActive) _frame.value++;
  }

  /// Runs the clock toward the end [_shown] asks for, from where it is.
  void _run() {
    _target = _shown ? _total : 0;
    if (_clock == _target) {
      _frame.value++;
      return;
    }
    // From rest, start at full rate: each piece already eases out of rest.
    if (_clock == 0 || _clock == _total) _rate = _shown ? 1 : -_exitRate;
    // Mid-run the ticker keeps its own time: starting over here would make the
    // next frame count everything since it began.
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _onTick(Duration elapsed) {
    // Real time, so slow frames drop instead of slowing the build. The cap
    // only stops a long stall, like a background tab, from jumping to the end.
    final dt = math.min(250.0, (elapsed - _last).inMicroseconds / 1000);
    _last = elapsed;
    // A press mid-run eases the rate into the new direction, so every piece
    // slows, stops and turns back.
    final goal = _shown ? 1.0 : -_exitRate;
    _rate += (goal - _rate) * (1 - math.exp(-dt / _turnMs));
    final scale = _reduce ? _total / _reducedMs : 1;
    final next = math.min(_total, math.max(0, _clock + dt * _rate * scale));
    _clock = next.toDouble();
    _frame.value++;
    if (_clock == _target) {
      _ticker.stop();
      final settled = _shown;
      widget.onSettled?.call(settled);
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final t = BeuiTranslator.of(
      context,
      'AnimatedQrCode',
      beuiQrCodeMessages,
      widget.labels,
    );
    final layout = _layoutFor();
    final size = widget.size;
    final canvas = CustomPaint(
      size: Size.square(size),
      painter: _QrPainter(
        layout: layout,
        clock: () => _clock,
        variant: widget.variant,
        reduce: _reduce,
        ink: widget.ink,
        paper: widget.paper,
        repaint: _frame,
      ),
    );
    // A ring drawn over the canvas edge, so the canvas keeps its exact size.
    // In less room than that it shrinks whole (source `max-w-full`): a cropped
    // code does not scan.
    final framed = FittedBox(
      fit: BoxFit.scaleDown,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: colors.border),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SizedBox.square(dimension: size, child: canvas),
        ),
      ),
    );
    if (!_shown) {
      return ExcludeSemantics(child: framed);
    }
    return Semantics(
      image: true,
      label: t('label', {'value': widget.value}),
      child: framed,
    );
  }
}

class _QrPainter extends CustomPainter {
  _QrPainter({
    required this.layout,
    required this.clock,
    required this.variant,
    required this.reduce,
    required this.ink,
    required this.paper,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final _Layout layout;
  final double Function() clock;
  final BeuiQrCodeVariant variant;
  final bool reduce;
  final Color ink;
  final Color paper;

  @override
  void paint(Canvas canvas, Size size) {
    _paintCode(canvas, layout, clock(), variant, reduce, ink, paper);
  }

  @override
  bool shouldRepaint(covariant _QrPainter oldDelegate) => true;
}
