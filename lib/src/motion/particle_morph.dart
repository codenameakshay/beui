/// A word or icon made of dots that fly into the next shape and scatter from
/// the pointer.
///
/// Port of `components/motion/particle-morph.tsx`.
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../theme/beui_colors.dart';
import '../tokens/motion.dart';
import '_svg_path.dart';

/// Most dots drawn at once. A larger shape spaces its dots out instead.
const int _maxDots = 5000;

/// Share of the box a shape fills, leaving room for dots to scatter into.
const double _fit = 0.8;

/// Share of `duration` between the first and the last dot leaving.
const double _spread = 0.28;

/// Below 1 a dot runs slightly past its place and comes back, like something
/// with weight.
const double _damping = 0.82;

/// Sideways pull in flight, as a share of the pull home, so paths curve. Each
/// dot adds up to [_swirlSpread] more.
const double _swirl = 0.25;
const double _swirlSpread = 0.45;

/// Distance from home, in px, under which that pull fades away.
const double _swirlFade = 40;

/// Strength of the pointer's push, against the pull home.
const double _push = 1.1;

/// Outward speed a press gives the dots under it, in px/s, and its reach as a
/// share of `scatterRadius`.
const double _burstSpeed = 900;
const double _burstReach = 2.2;

/// Cross-fade that replaces the flight under reduced motion.
const Duration _reducedDuration = Duration(milliseconds: 200);

/// Fixed physics substep so 60Hz and 120Hz follow the same path.
const double _fixedStep = 1 / 120;

/// Largest frame step accepted before slowing down on a dropped frame.
const double _maxFrameStep = 1 / 30;

/// A shape that [BeuiParticleMorph] forms out of dots: a word, or an icon
/// drawn from SVG path data.
sealed class BeuiParticleShape {
  const BeuiParticleShape();

  /// A word or short label set in the widget's text style.
  const factory BeuiParticleShape.word(String text) = BeuiParticleWord;

  /// An icon drawn from SVG path data.
  const factory BeuiParticleShape.icon({
    required String path,
    required String label,
    double viewBox,
    double? strokeWidth,
  }) = BeuiParticleIcon;

  /// What the shape means, read by screen readers.
  String get label;
}

/// A word formed out of dots.
@immutable
final class BeuiParticleWord extends BeuiParticleShape {
  /// Creates a word shape displaying [text].
  const BeuiParticleWord(this.text);

  /// The text drawn by the dots.
  final String text;

  @override
  String get label => text;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is BeuiParticleWord && other.text == text;

  @override
  int get hashCode => Object.hash(BeuiParticleWord, text);
}

/// An icon drawn from SVG path data and formed out of dots.
@immutable
final class BeuiParticleIcon extends BeuiParticleShape {
  /// Creates an icon shape from SVG [path] data.
  const BeuiParticleIcon({
    required this.path,
    required this.label,
    this.viewBox = 24,
    this.strokeWidth,
  });

  /// SVG path data. Join several paths into one string.
  final String path;

  /// What the icon means, read by screen readers.
  @override
  final String label;

  /// Side of the square the path was drawn in. Defaults to 24.
  final double viewBox;

  /// Line width in viewBox units. Leave it null to fill the path.
  final double? strokeWidth;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BeuiParticleIcon &&
          other.path == path &&
          other.label == label &&
          other.viewBox == viewBox &&
          other.strokeWidth == strokeWidth;

  @override
  int get hashCode =>
      Object.hash(BeuiParticleIcon, path, label, viewBox, strokeWidth);
}

/// A word or icon made of dots on a canvas. Changing [shape] sends the dots
/// flying into the new one, and the pointer pushes them apart.
///
/// The dots live outside widget rebuilds and paint in a single draw call; the
/// ticker stops once they come to rest.
///
/// Reduced motion (the platform's disable-animations setting) disables flight
/// and pointer scattering, replacing each shape change with a 200ms cross-fade
/// on [beuiEaseOut].
///
/// ```dart
/// BeuiParticleMorph(shape: const BeuiParticleShape.word('hello'))
/// ```
class BeuiParticleMorph extends StatefulWidget {
  /// Creates a dot morph displaying [shape].
  const BeuiParticleMorph({
    required this.shape,
    this.gap = 4,
    this.dotSize,
    this.duration = const Duration(milliseconds: 900),
    this.scatterRadius = 48,
    this.onSettled,
    this.height = 160,
    this.color,
    this.style,
    super.key,
  });

  /// What the dots form. Changing it sends every dot to the new shape.
  final BeuiParticleShape shape;

  /// Distance between dots, in logical pixels. Smaller is sharper and uses
  /// more dots. Defaults to 4.
  final double gap;

  /// Diameter of one dot, in logical pixels. Defaults to 0.75 of [gap].
  final double? dotSize;

  /// Rough length of a morph. Defaults to 0.9 seconds.
  final Duration duration;

  /// How far around the pointer dots are pushed away, in logical pixels. `0`
  /// turns scattering off. Defaults to 48.
  final double scatterRadius;

  /// Called when the dots come to rest in a new shape.
  final VoidCallback? onSettled;

  /// Height of the canvas. Defaults to 160 (source `h-40`).
  final double height;

  /// Colour of the dots. Defaults to [BeuiColors.foreground].
  final Color? color;

  /// Text style used for word shapes. Merged over the ambient style with bold
  /// weight by default.
  final TextStyle? style;

  @override
  State<BeuiParticleMorph> createState() => _BeuiParticleMorphState();
}

/// 32-bit integer multiplication matching JS `Math.imul` on both VM and web.
int _imul32(int a, int b) {
  final aLo = a & 0xffff;
  final aHi = (a >> 16) & 0xffff;
  final bLo = b & 0xffff;
  final bHi = (b >> 16) & 0xffff;
  return (aLo * bLo + (((aHi * bLo + aLo * bHi) & 0xffff) << 16)) & 0xffffffff;
}

/// Deterministic 0..1 hash matching the source's `hash`.
double _hash(int n) {
  var t = _imul32((n ^ 0x9e3779b9) & 0xffffffff, 0x85ebca6b);
  t = (t ^ (t >>> 13)) & 0xffffffff;
  t = _imul32(t, 0xc2b2ae35);
  return ((t ^ (t >>> 16)) & 0xffffffff) / 4294967296.0;
}

class _Point {
  const _Point(this.x, this.y);

  final double x;
  final double y;
}

class _Dot {
  _Dot({
    required this.x,
    required this.y,
    required this.tx,
    required this.ty,
    required this.nextX,
    required this.nextY,
    required this.r,
  });

  double x;
  double y;
  double vx = 0;
  double vy = 0;
  double tx;
  double ty;
  double nextX;
  double nextY;
  double wait = 0;
  final double r;
}

/// Samples a pitch grid using the source's 3x3 supersample threshold.
List<_Point> _collectGrid(
  double width,
  double height,
  double gap,
  bool Function(int px, int py) isFilled,
) {
  final w = math.max(1, width.round());
  final h = math.max(1, height.round());

  List<_Point> collect(double pitch) {
    final points = <_Point>[];
    final startX = (w / 2) % pitch;
    final startY = (h / 2) % pitch;
    final reach = pitch / 3;
    for (var y = startY; y < h; y += pitch) {
      for (var x = startX; x < w; x += pitch) {
        var hits = 0;
        for (var row = -1; row <= 1; row++) {
          for (var column = -1; column <= 1; column++) {
            final px = (x + column * reach).floor();
            final py = (y + row * reach).floor();
            if (px < 0 || py < 0 || px >= w || py >= h) continue;
            if (isFilled(px, py)) hits++;
          }
        }
        // Binary coverage matches source `ink > 9 * 115` (5 of 9 samples).
        if (hits >= 5) points.add(_Point(x, y));
      }
    }
    return points;
  }

  var pitch = math.max(2.0, gap);
  var points = collect(pitch);
  while (points.length > _maxDots) {
    pitch *= math.sqrt(points.length / _maxDots) * 1.02;
    points = collect(pitch);
  }
  return points;
}

/// Samples a pitch grid from raw RGBA alpha bytes matching the source canvas.
List<_Point> _collectFromAlpha(
  int w,
  int h,
  double gap,
  Uint8List rgba,
  int shiftX,
  int shiftY,
) {
  List<_Point> collect(double pitch) {
    final points = <_Point>[];
    final startX = (w / 2) % pitch;
    final startY = (h / 2) % pitch;
    final reach = pitch / 3;
    for (var y = startY; y < h; y += pitch) {
      for (var x = startX; x < w; x += pitch) {
        var ink = 0;
        for (var row = -1; row <= 1; row++) {
          for (var column = -1; column <= 1; column++) {
            final px = (x + column * reach).floor() + shiftX;
            final py = (y + row * reach).floor() + shiftY;
            if (px < 0 || py < 0 || px >= w || py >= h) continue;
            ink += rgba[(py * w + px) * 4 + 3];
          }
        }
        if (ink > 9 * 115) points.add(_Point(x, y));
      }
    }
    return points;
  }

  var pitch = math.max(2.0, gap);
  var points = collect(pitch);
  while (points.length > _maxDots) {
    pitch *= math.sqrt(points.length / _maxDots) * 1.02;
    points = collect(pitch);
  }
  return points;
}

/// Flattened segment used for synchronous stroked-icon sampling.
class _Segment {
  const _Segment(
    this.ax,
    this.ay,
    this.bx,
    this.by,
    this.minX,
    this.minY,
    this.maxX,
    this.maxY,
  );

  final double ax;
  final double ay;
  final double bx;
  final double by;
  final double minX;
  final double minY;
  final double maxX;
  final double maxY;

  double distanceSquared(double px, double py) {
    final abx = bx - ax;
    final aby = by - ay;
    final lenSq = abx * abx + aby * aby;
    if (lenSq == 0) {
      final dx = px - ax;
      final dy = py - ay;
      return dx * dx + dy * dy;
    }
    final t = (((px - ax) * abx + (py - ay) * aby) / lenSq).clamp(0.0, 1.0);
    final cx = ax + abx * t;
    final cy = ay + aby * t;
    final dx = px - cx;
    final dy = py - cy;
    return dx * dx + dy * dy;
  }
}

/// Samples an icon synchronously from its SVG path geometry. Filled paths use
/// `Path.contains`; stroked paths use distance to flattened segments with round
/// caps and joins.
List<_Point> _sampleIcon(
  BeuiParticleIcon icon,
  double width,
  double height,
  double gap,
) {
  if (icon.path.trim().isEmpty || icon.viewBox <= 0) return const [];
  final raw = beuiSvgPath(icon.path);
  final side = math.min(width, height) * _fit;
  if (side <= 0) return const [];
  final scale = side / icon.viewBox;
  final tx = (width - side) / 2;
  final ty = (height - side) / 2;
  final matrix = Float64List.fromList([
    scale, 0, 0, 0, //
    0, scale, 0, 0, //
    0, 0, 1, 0, //
    tx, ty, 0, 1, //
  ]);
  final transformed = raw.transform(matrix);
  final strokeWidth = icon.strokeWidth;
  if (strokeWidth == null || strokeWidth <= 0) {
    return _collectGrid(
      width,
      height,
      gap,
      (px, py) => transformed.contains(Offset(px + 0.5, py + 0.5)),
    );
  }

  final halfStroke = (strokeWidth * scale) / 2;
  final halfStrokeSq = halfStroke * halfStroke;
  final step = math.max(1.0, math.min(4.0, halfStroke / 2));
  final segments = <_Segment>[];
  for (final metric in transformed.computeMetrics()) {
    final length = metric.length;
    if (length == 0) {
      final tangent = metric.getTangentForOffset(0);
      if (tangent != null) {
        final p = tangent.position;
        segments.add(
          _Segment(
            p.dx,
            p.dy,
            p.dx,
            p.dy,
            p.dx - halfStroke,
            p.dy - halfStroke,
            p.dx + halfStroke,
            p.dy + halfStroke,
          ),
        );
      }
      continue;
    }
    final first = metric.getTangentForOffset(0)?.position;
    if (first == null) continue;
    var prev = first;
    for (var d = step; d < length; d += step) {
      final next = metric.getTangentForOffset(d)?.position;
      if (next == null) continue;
      segments.add(
        _Segment(
          prev.dx,
          prev.dy,
          next.dx,
          next.dy,
          math.min(prev.dx, next.dx) - halfStroke,
          math.min(prev.dy, next.dy) - halfStroke,
          math.max(prev.dx, next.dx) + halfStroke,
          math.max(prev.dy, next.dy) + halfStroke,
        ),
      );
      prev = next;
    }
    final end = metric.getTangentForOffset(length)?.position;
    if (end != null) {
      segments.add(
        _Segment(
          prev.dx,
          prev.dy,
          end.dx,
          end.dy,
          math.min(prev.dx, end.dx) - halfStroke,
          math.min(prev.dy, end.dy) - halfStroke,
          math.max(prev.dx, end.dx) + halfStroke,
          math.max(prev.dy, end.dy) + halfStroke,
        ),
      );
    }
  }
  if (segments.isEmpty) return const [];
  return _collectGrid(width, height, gap, (px, py) {
    final fx = px + 0.5;
    final fy = py + 0.5;
    for (var i = 0; i < segments.length; i++) {
      final seg = segments[i];
      if (fx < seg.minX || fx > seg.maxX || fy < seg.minY || fy > seg.maxY) {
        continue;
      }
      if (seg.distanceSquared(fx, fy) <= halfStrokeSq) return true;
    }
    return false;
  });
}

/// Rasterises a word offscreen with `Picture.toImage` and reads its alpha map,
/// centring on the drawn ink just like Canvas2D's `actualBoundingBox*`.
Future<List<_Point>> _sampleWord(
  String text,
  double width,
  double height,
  double gap,
  TextStyle style,
) async {
  if (text.trim().isEmpty) return const [];
  final w = math.max(1, width.round());
  final h = math.max(1, height.round());

  final measure = TextPainter(
    text: TextSpan(text: text, style: style.copyWith(fontSize: 100)),
    textDirection: TextDirection.ltr,
    textScaler: TextScaler.noScaling,
    maxLines: 1,
  )..layout();
  final wide = measure.width > 0 ? measure.width : 1.0;
  measure.dispose();

  final size = math.min(height * _fit, ((width * _fit) / wide) * 100);
  if (size <= 0) return const [];

  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: style.copyWith(fontSize: size, color: const Color(0xff000000)),
    ),
    textDirection: TextDirection.ltr,
    textScaler: TextScaler.noScaling,
    maxLines: 1,
  )..layout();

  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  painter.paint(
    canvas,
    Offset((w - painter.width) / 2, (h - painter.height) / 2),
  );
  painter.dispose();

  final picture = recorder.endRecording();
  ui.Image? image;
  ByteData? byteData;
  try {
    image = await picture.toImage(w, h);
    byteData = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  } finally {
    image?.dispose();
    picture.dispose();
  }
  if (byteData == null) return const [];
  final rgba = byteData.buffer.asUint8List();

  var minX = w;
  var maxX = -1;
  var minY = h;
  var maxY = -1;
  for (var y = 0; y < h; y++) {
    final row = y * w;
    for (var x = 0; x < w; x++) {
      if (rgba[(row + x) * 4 + 3] > 16) {
        if (x < minX) minX = x;
        if (x > maxX) maxX = x;
        if (y < minY) minY = y;
        if (y > maxY) maxY = y;
      }
    }
  }
  if (maxX < minX || maxY < minY) return const [];
  final shiftX = ((minX + maxX) / 2 - w / 2).round();
  final shiftY = ((minY + maxY) / 2 - h / 2).round();
  return _collectFromAlpha(w, h, gap, rgba, shiftX, shiftY);
}

/// Gives every dot a place in the new shape. Both sides are ordered left to
/// right with some noise so the crowd moves together without crossing itself.
void _assign(
  List<_Dot> dots,
  List<_Point> points,
  double width,
  double spread,
  bool instant,
) {
  if (points.isEmpty) {
    dots.clear();
    return;
  }
  final born = dots.length;
  while (dots.length < points.length) {
    final index = dots.length;
    final r = _hash(index);
    final _Point from;
    if (born > 0) {
      final parent = dots[(r * born).floor()];
      from = _Point(parent.x, parent.y);
    } else {
      from = points[index];
    }
    dots.add(
      _Dot(
        x: from.x,
        y: from.y,
        tx: from.x,
        ty: from.y,
        nextX: from.x,
        nextY: from.y,
        r: r,
      ),
    );
  }
  final noise = width * 0.12;
  List<T> order<T>(List<T> list, double Function(T item) xOf, int seed) {
    final indexed = [
      for (var i = 0; i < list.length; i++)
        (item: list[i], key: xOf(list[i]) + _hash(i + seed) * noise),
    ];
    indexed.sort((a, b) => a.key.compareTo(b.key));
    return [for (final entry in indexed) entry.item];
  }

  final places = order(points, (p) => p.x, 7919);
  final orderedDots = order(dots, (d) => d.x, 104729);
  final count = orderedDots.length;
  final placeCount = places.length;
  for (var index = 0; index < count; index++) {
    final dot = orderedDots[index];
    final share = index / count;
    final place = places[(index * placeCount) ~/ count];
    dot.nextX = place.x;
    dot.nextY = place.y;
    dot.wait = instant ? 0 : (share * 0.7 + dot.r * 0.3) * spread;
    if (!instant) continue;
    dot.x = dot.tx = place.x;
    dot.y = dot.ty = place.y;
    dot.vx = dot.vy = 0;
  }
}

/// Moves every dot by [dt] seconds. Returns whether any is still moving.
bool _stepDots(
  List<_Dot> dots,
  double dt,
  double durationSeconds,
  Offset? pointer,
  double radius,
) {
  final pace = 9.5 / math.max(0.1, durationSeconds);
  var moving = false;
  for (var i = 0; i < dots.length; i++) {
    final dot = dots[i];
    if (dot.wait > 0) {
      dot.wait -= dt;
      moving = true;
    }
    if (dot.wait <= 0) {
      dot.tx = dot.nextX;
      dot.ty = dot.nextY;
    }
    // Dots differ a little in weight so they never land in one block.
    final omega = pace * (0.85 + dot.r * 0.4);
    final pull = omega * omega;
    final dx = dot.tx - dot.x;
    final dy = dot.ty - dot.y;
    // Fades out near home so dots curve on the way and land straight.
    final curve = math.min(1.0, (dx.abs() + dy.abs()) / _swirlFade);
    final sign = (dot.r * 97) % 1 < 0.5 ? -1.0 : 1.0;
    final swirl = (_swirl + _swirlSpread * dot.r) * sign * curve;
    var ax = pull * (dx - dy * swirl);
    var ay = pull * (dy + dx * swirl);
    if (pointer != null && radius > 0) {
      final awayX = dot.x - pointer.dx;
      final awayY = dot.y - pointer.dy;
      var distance = math.sqrt(awayX * awayX + awayY * awayY);
      if (distance == 0) distance = 0.01;
      if (distance < radius) {
        // Scaled by the pull home so the hole is the same size at any duration.
        final force = (pull * _push * (radius - distance)) / distance;
        ax += awayX * force;
        ay += awayY * force;
      }
    }
    final drag = math.exp(-2 * _damping * omega * dt);
    dot.vx = (dot.vx + ax * dt) * drag;
    dot.vy = (dot.vy + ay * dt) * drag;
    dot.x += dot.vx * dt;
    dot.y += dot.vy * dt;
    if (dot.vx.abs() + dot.vy.abs() > 1.5) {
      moving = true;
    } else if (pointer == null && dx.abs() + dy.abs() > 0.3) {
      moving = true;
    }
  }
  return moving;
}

class _BeuiParticleMorphState extends State<BeuiParticleMorph>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final ValueNotifier<int> _repaint = ValueNotifier<int>(0);
  final List<_Dot> _dots = [];
  // Reused coordinate buffer for drawRawPoints; grows only up to _maxDots * 2.
  final Float32List _coords = Float32List(_maxDots * 2);
  Float32List? _coordsView;
  int _coordsViewLength = -1;

  Offset? _pointer;
  Size _size = Size.zero;
  TextStyle _wordStyle = const TextStyle(fontWeight: FontWeight.bold);
  bool _reduce = false;
  bool _tickerOn = true;
  bool _morphing = false;
  bool _hasLast = false;
  Duration _last = Duration.zero;
  double _accumulator = 0;

  // Reduced-motion 200ms fade progress (0..1), driven on the same ticker.
  double _fadeElapsed = 0;
  bool _fading = false;
  double _opacity = 1;

  // Incremented per sampling request so a newer shape always wins.
  int _sampleToken = 0;
  bool _initialFormed = false;
  bool _settledQueued = false;
  // A new shape was asked for and has not reached the dots yet.
  bool _shapePending = false;

  double get _dotSize => widget.dotSize ?? widget.gap * 0.75;
  double get _durationSeconds => widget.duration.inMicroseconds / 1000000.0;
  bool get _active => !_reduce && widget.scatterRadius > 0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    PaintingBinding.instance.systemFonts.addListener(_onFontsChanged);
  }

  /// A font that arrives late changes the word's outline.
  void _onFontsChanged() {
    if (!mounted || _morphing || widget.shape is! BeuiParticleWord) return;
    _form(instant: true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final prevReduce = _reduce;
    _reduce = MediaQuery.disableAnimationsOf(context);
    _tickerOn = TickerMode.valuesOf(context).enabled;
    final nextWordStyle = _resolveWordStyle(context);
    final styleChanged = nextWordStyle != _wordStyle;
    _wordStyle = nextWordStyle;

    if (!_tickerOn) {
      _finishInstant();
    } else if (_reduce && !prevReduce) {
      _pointer = null;
      _finishInstant();
    }
    if (styleChanged && _initialFormed && widget.shape is BeuiParticleWord) {
      _form(instant: true);
    }
  }

  @override
  void didUpdateWidget(covariant BeuiParticleMorph oldWidget) {
    super.didUpdateWidget(oldWidget);
    final shapeChanged = widget.shape != oldWidget.shape;
    final metricsChanged =
        widget.gap != oldWidget.gap || widget.dotSize != oldWidget.dotSize;
    final nextWordStyle = _resolveWordStyle(context);
    final styleChanged = nextWordStyle != _wordStyle;
    _wordStyle = nextWordStyle;
    if (shapeChanged && _size.width > 0 && _size.height > 0) {
      _shapePending = true;
      final still = _reduce || !_tickerOn;
      _form(instant: still, startFade: _reduce && _tickerOn);
      return;
    }
    if ((metricsChanged ||
            (styleChanged && widget.shape is BeuiParticleWord)) &&
        _size.width > 0 &&
        _size.height > 0) {
      _form(instant: true);
    }
    if (widget.scatterRadius <= 0 && _pointer != null) {
      _release();
    }
  }

  TextStyle _resolveWordStyle(BuildContext context) {
    final ambient = DefaultTextStyle.of(context).style;
    return ambient
        .merge(const TextStyle(fontWeight: FontWeight.bold))
        .merge(widget.style)
        // Only the outline counts. The dots have their own colour and the word
        // its own size, so a theme that fades must not form the word again.
        .copyWith(
          color: const Color(0xff000000),
          fontSize: 100,
          decoration: TextDecoration.none,
        );
  }

  void _queueSettled() {
    if (_settledQueued) return;
    _settledQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _settledQueued = false;
      if (!mounted) return;
      widget.onSettled?.call();
    });
  }

  void _finishInstant() {
    _ticker.stop();
    _hasLast = false;
    _accumulator = 0;
    _fading = false;
    _opacity = 1;
    for (var i = 0; i < _dots.length; i++) {
      final dot = _dots[i];
      dot.x = dot.tx = dot.nextX;
      dot.y = dot.ty = dot.nextY;
      dot.vx = dot.vy = 0;
      dot.wait = 0;
    }
    _repaint.value++;
    if (_morphing) {
      _morphing = false;
      _queueSettled();
    }
  }

  void _form({required bool instant, bool startFade = false}) {
    if (_size.width <= 0 || _size.height <= 0) return;
    final token = ++_sampleToken;
    final shape = widget.shape;
    final width = _size.width;
    final height = _size.height;
    final gap = widget.gap;

    if (shape is BeuiParticleIcon) {
      final points = _sampleIcon(shape, width, height, gap);
      _applyPoints(points, width, instant: instant, startFade: startFade);
      return;
    }

    final word = shape as BeuiParticleWord;
    final style = _wordStyle;
    unawaited(
      _sampleWord(word.text, width, height, gap, style).then((points) {
        if (!mounted || token != _sampleToken) return;
        _applyPoints(points, width, instant: instant, startFade: startFade);
      }),
    );
  }

  void _applyPoints(
    List<_Point> points,
    double width, {
    required bool instant,
    required bool startFade,
  }) {
    // A word arrives later than it was asked for, and by then motion may be off.
    final still = _reduce || !_tickerOn;
    if (!instant && still) {
      instant = true;
      startFade = _reduce && _tickerOn;
    }
    // Only now: a tick while a word is still being read is not a landing. A
    // resize can also put the new shape in place before it ever flew.
    if (_shapePending) {
      _shapePending = false;
      if (instant) {
        _morphing = false;
        _queueSettled();
      } else {
        _morphing = true;
      }
    }
    final spread = _durationSeconds * _spread;
    _assign(_dots, points, width, spread, instant);
    if (startFade) {
      _fading = true;
      _fadeElapsed = 0;
      _opacity = 0;
      _wake();
      _repaint.value++;
      return;
    }
    if (instant) {
      _fading = false;
      _opacity = 1;
      _repaint.value++;
    } else {
      _fading = false;
      _opacity = 1;
      _wake();
    }
  }

  void _wake() {
    if (!_tickerOn) {
      _finishInstant();
      return;
    }
    if (_ticker.isActive) return;
    _hasLast = false;
    _ticker.start();
  }

  void _onTick(Duration elapsed) {
    final rawDt = _hasLast
        ? (elapsed - _last).inMicroseconds / 1000000.0
        : 1 / 60;
    _last = elapsed;
    _hasLast = true;
    final dt = math.min(math.max(rawDt, 0.0), _maxFrameStep);

    var keepRunning = false;

    if (_fading) {
      _fadeElapsed += math.max(rawDt, 0.0);
      final t = (_fadeElapsed / (_reducedDuration.inMicroseconds / 1000000.0))
          .clamp(0.0, 1.0);
      _opacity = beuiEaseOut.transform(t);
      if (t >= 1.0) {
        _fading = false;
        _opacity = 1.0;
      } else {
        keepRunning = true;
      }
    }

    var moving = false;
    if (!_reduce && _dots.isNotEmpty) {
      final seconds = _durationSeconds;
      final maxOmega = (9.5 / math.max(0.1, seconds)) * 1.25;
      // Keep explicit Euler stable even at the shortest durations.
      final stepSize = maxOmega * _fixedStep > 0.25
          ? 0.25 / maxOmega
          : _fixedStep;
      _accumulator += dt;
      if (_accumulator >= stepSize) {
        while (_accumulator >= stepSize) {
          moving = _stepDots(
            _dots,
            stepSize,
            seconds,
            _pointer,
            widget.scatterRadius,
          );
          _accumulator -= stepSize;
        }
      } else {
        moving = true;
      }
      if (!moving && _pointer == null) {
        _accumulator = 0;
        for (var i = 0; i < _dots.length; i++) {
          final dot = _dots[i];
          dot.x = dot.tx;
          dot.y = dot.ty;
          dot.vx = dot.vy = 0;
        }
      }
      if (moving) keepRunning = true;
    }

    _repaint.value++;

    if (!moving && _morphing) {
      _morphing = false;
      widget.onSettled?.call();
      if (!mounted) return;
    }
    if (!keepRunning) {
      _ticker.stop();
      _hasLast = false;
      _accumulator = 0;
    }
  }

  Float32List _packedCoords() {
    final count = _dots.length;
    final viewLen = count * 2;
    for (var i = 0; i < count; i++) {
      final dot = _dots[i];
      _coords[i * 2] = dot.x;
      _coords[i * 2 + 1] = dot.y;
    }
    if (_coordsView == null || _coordsViewLength != viewLen) {
      _coordsView = Float32List.sublistView(_coords, 0, viewLen);
      _coordsViewLength = viewLen;
    }
    return _coordsView!;
  }

  void _move(PointerMoveEvent event) {
    // Flutter keeps sending a pressed mouse here after it has left the box.
    if (event.kind == PointerDeviceKind.mouse &&
        !(Offset.zero & _size).contains(event.localPosition)) {
      _release();
      return;
    }
    _track(event.localPosition);
  }

  void _track(Offset position) {
    if (!_active) return;
    _pointer = position;
    _wake();
  }

  void _release() {
    if (_pointer == null) return;
    _pointer = null;
    _wake();
  }

  void _burst(PointerDownEvent event) {
    if (!_active) return;
    final pos = event.localPosition;
    _track(pos);
    final reach = widget.scatterRadius * _burstReach;
    for (var i = 0; i < _dots.length; i++) {
      final dot = _dots[i];
      final dx = dot.x - pos.dx;
      final dy = dot.y - pos.dy;
      var distance = math.sqrt(dx * dx + dy * dy);
      if (distance == 0) distance = 0.01;
      if (distance > reach) continue;
      final speed =
          (_burstSpeed * (1 - distance / reach) * (0.6 + dot.r * 0.8)) /
          distance;
      dot.vx += dx * speed;
      dot.vy += dy * speed;
    }
  }

  void _onLayout(Size nextSize) {
    if (nextSize == _size) return;
    _size = nextSize;
    if (nextSize.width <= 0 || nextSize.height <= 0) {
      _sampleToken++;
      _dots.clear();
      _repaint.value++;
      return;
    }
    _initialFormed = true;
    _form(instant: true);
  }

  @override
  void dispose() {
    _sampleToken++;
    PaintingBinding.instance.systemFonts.removeListener(_onFontsChanged);
    _ticker.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? BeuiColors.resolve(context).foreground;
    return Semantics(
      container: true,
      image: true,
      label: widget.shape.label,
      child: SizedBox(
        height: widget.height,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth.isFinite
                ? constraints.maxWidth
                : 0.0;
            final height = constraints.maxHeight.isFinite
                ? constraints.maxHeight
                : widget.height;
            final nextSize = Size(width, height);
            if (nextSize != _size) {
              // Run after layout completes so sampling never mutates state in build.
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted) return;
                _onLayout(nextSize);
              });
            }
            return MouseRegion(
              onExit: (_) => _release(),
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerHover: (event) => _track(event.localPosition),
                onPointerMove: _move,
                onPointerDown: _burst,
                onPointerCancel: (_) => _release(),
                onPointerUp: (event) {
                  // A finger that lifts is gone; a mouse is still there.
                  if (event.kind != PointerDeviceKind.mouse) _release();
                },
                child: ExcludeSemantics(
                  child: CustomPaint(
                    size: nextSize,
                    painter: _ParticleMorphPainter(
                      coords: _packedCoords,
                      dotCount: () => _dots.length,
                      dotSize: _dotSize,
                      color: color,
                      opacity: () => _opacity,
                      repaint: _repaint,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _ParticleMorphPainter extends CustomPainter {
  _ParticleMorphPainter({
    required this.coords,
    required this.dotCount,
    required this.dotSize,
    required this.color,
    required this.opacity,
    required this.repaint,
  }) : super(repaint: repaint);

  final Float32List Function() coords;
  final int Function() dotCount;
  final double dotSize;
  final Color color;
  final double Function() opacity;
  final Listenable repaint;

  @override
  void paint(Canvas canvas, Size size) {
    final count = dotCount();
    if (count == 0 || dotSize <= 0) return;
    final alpha = opacity();
    if (alpha <= 0) return;

    final paint = Paint()
      ..color = color
      ..strokeWidth = dotSize
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    canvas.save();
    // Dots a press throws past the edge are cut off, as on the source's canvas.
    canvas.clipRect(Offset.zero & size);
    final layer = alpha < 1.0;
    if (layer) {
      canvas.saveLayer(
        Offset.zero & size,
        Paint()..color = Color.fromRGBO(0, 0, 0, alpha),
      );
    }
    canvas.drawRawPoints(ui.PointMode.points, coords(), paint);
    if (layer) canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ParticleMorphPainter oldDelegate) =>
      oldDelegate.dotSize != dotSize || oldDelegate.color != color;
}
