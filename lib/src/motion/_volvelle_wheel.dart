/// Stateful animation engine and [CustomPainter] for [BeuiVolvelle].
///
/// Package-internal. Not exported from `lib/beui.dart`.
///
/// Port of `components/motion/volvelle/wheel.ts`. Every spring is driven by a
/// single [Ticker] that stops at rest, painting directly onto one [Canvas]
/// without triggering widget rebuilds per frame.
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../theme/beui_colors.dart';
import '_solved_spring.dart';
import '_volvelle_geometry.dart';
import 'volvelle.dart';

// Every size comes from GAP: 6.
const double volvelleGap = 6;
const double volvelleHub = 13 * volvelleGap; // 78: the window radius
const double volvelleRing = 9 * volvelleGap; // 54: rest ring thickness
const double volvelleSwell = 3 * volvelleGap; // 18: radial swell toward pointer
const double volvelleBand = 7 * volvelleGap; // 42: outer ring of actions
const double volvelleCorner = 2 * volvelleGap; // 12
const double volvellePillH = 4 * volvelleGap; // 24: half-height of closed pill
const double volvelleReach =
    volvelleHub +
    volvelleGap +
    volvelleRing +
    volvelleSwell +
    volvelleGap +
    volvelleBand +
    5 * volvelleGap; // 234
const double _kFish = 1.15;
const double _kGrip = 0.16; // ~9 degrees
const double _kIcon = 28;
const double volvelleSlop = 8; // px a press may wander before counting as drag

// ---------------------------------------------------------------------------
// OKLab colour mixing: CSS `color-mix(in oklab, a wa, b)`.
// ---------------------------------------------------------------------------

double _toLinear(double c) =>
    c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double _toSrgb(double c) => c <= 0.0031308
    ? c * 12.92
    : 1.055 * math.pow(c, 1 / 2.4).toDouble() - 0.055;

(double, double, double) _toOklab(Color color) {
  final r = _toLinear(color.r);
  final g = _toLinear(color.g);
  final b = _toLinear(color.b);
  double cbrt(double c) => math.pow(math.max(0.0, c), 1 / 3).toDouble();
  final l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
  final m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
  final s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
  return (
    0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
    1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
    0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s,
  );
}

Color _fromOklab(double lightness, double a, double b, double alpha) {
  double cube(double c) => c * c * c;
  final l = cube(lightness + 0.3963377774 * a + 0.2158037573 * b);
  final m = cube(lightness - 0.1055613458 * a - 0.0638541728 * b);
  final s = cube(lightness - 0.0894841775 * a - 1.2914855480 * b);
  double channel(double c) => _toSrgb(c.clamp(0.0, 1.0)).clamp(0.0, 1.0);
  return Color.from(
    alpha: alpha.clamp(0.0, 1.0),
    red: channel(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s),
    green: channel(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
    blue: channel(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s),
  );
}

Color _mixOklab(Color a, double wa, Color b) {
  final (l1, a1, b1) = _toOklab(a);
  final (l2, a2, b2) = _toOklab(b);
  double lerp(double x, double y) => x * wa + y * (1 - wa);
  return _fromOklab(lerp(l1, l2), lerp(a1, a2), lerp(b1, b2), lerp(a.a, b.a));
}

/// Resolved palette matching `components/motion/volvelle/styles.ts`.
@immutable
class VolvellePalette {
  /// Builds the palette from [colors].
  factory VolvellePalette.fromColors(BeuiColors colors) {
    final fg = colors.foreground;
    final bg = colors.background;
    return VolvellePalette(
      ring: _mixOklab(fg, 0.08, bg),
      text: fg,
      muted: colors.mutedForeground,
      scale: _mixOklab(fg, 0.35, bg),
      active: colors.primary,
      onActive: colors.primaryForeground,
      // Transparent has powerless RGB in CSS Color 4, so mixing only scales alpha.
      keyBorder: fg.withValues(alpha: fg.a * 0.2),
    );
  }

  /// Creates an explicit palette.
  const VolvellePalette({
    required this.ring,
    required this.text,
    required this.muted,
    required this.scale,
    required this.active,
    required this.onActive,
    required this.keyBorder,
  });

  /// `--v-ring`.
  final Color ring;

  /// `--v-text`.
  final Color text;

  /// `--v-muted`.
  final Color muted;

  /// `--v-scale`.
  final Color scale;

  /// `--v-active`.
  final Color active;

  /// `--v-on-active`.
  final Color onActive;

  /// `color-mix(in oklab, var(--v-text) 20%, transparent)`.
  final Color keyBorder;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is VolvellePalette &&
          ring == other.ring &&
          text == other.text &&
          muted == other.muted &&
          scale == other.scale &&
          active == other.active &&
          onActive == other.onActive &&
          keyBorder == other.keyBorder;

  @override
  int get hashCode =>
      Object.hash(ring, text, muted, scale, active, onActive, keyBorder);
}

/// Active item and optional action index. `-1` means none.
@immutable
class VolvelleChoice {
  /// Creates a choice pointing to [item] and optional [action].
  const VolvelleChoice(this.item, this.action);

  /// No item or action highlighted.
  static const none = VolvelleChoice(-1, -1);

  /// Index into the item list, or `-1`.
  final int item;

  /// Index into the item's actions list, or `-1` for the item itself.
  final int action;

  @override
  bool operator ==(Object other) =>
      other is VolvelleChoice && other.item == item && other.action == action;

  @override
  int get hashCode => Object.hash(item, action);
}

/// Translate function signature matching [BeuiTranslator.call].
typedef VolvelleTranslate =
    String Function(String key, [Map<String, Object>? values]);

/// Inputs passed to [VolvelleWheel.update].
class VolvelleWheelConfig {
  /// Creates a wheel configuration snapshot.
  const VolvelleWheelConfig({
    required this.items,
    required this.value,
    required this.controlled,
    required this.reduced,
    required this.hover,
    required this.palette,
    required this.textStyle,
    required this.textScaler,
    required this.textDirection,
    required this.t,
  });

  /// Destination items.
  final List<BeuiVolvelleItem> items;

  /// Currently selected item index.
  final int value;

  /// Whether selection is controlled by the parent widget.
  final bool controlled;

  /// Whether reduced motion is active.
  final bool reduced;

  /// Whether a real hover-capable pointer is available.
  final bool hover;

  /// Theme colors.
  final VolvellePalette palette;

  /// Base text style inherited from the widget tree.
  final TextStyle textStyle;

  /// Text scaler from [MediaQuery].
  final TextScaler textScaler;

  /// Ambient text direction.
  final TextDirection textDirection;

  /// Message lookup.
  final VolvelleTranslate t;
}

/// Colour washes across a piece from the side entered and drains out of the
/// side left. It never fades, so there is no muddy halfway colour.
class _Wash {
  _Wash([BeuiSolvedSpring? lo, BeuiSolvedSpring? hi])
    : lo = lo ?? BeuiSolvedSpring(0.5),
      hi = hi ?? BeuiSolvedSpring(0.5);

  final BeuiSolvedSpring lo;
  final BeuiSolvedSpring hi;

  void enter(int dir) {
    if (hi.x - lo.x < 0.02) {
      final from = dir > 0
          ? 0.0
          : dir < 0
          ? 1.0
          : 0.5;
      lo.set(from);
      hi.set(from);
    }
    lo.to(0, time: 0.24);
    hi.to(1, time: 0.24);
  }

  void leave(int dir) {
    final target = dir > 0
        ? 1.0
        : dir < 0
        ? 0.0
        : 0.5;
    lo.to(target, time: 0.24);
    hi.to(target, time: 0.24);
  }

  bool has(double u) => hi.x - lo.x > 0.01 && u >= lo.x && u <= hi.x;

  void paint(
    Canvas canvas,
    double a0,
    double a1,
    VolvelleRadiusFn inner,
    VolvelleRadiusFn outer,
    Paint ringPaint,
    Paint activePaint,
  ) {
    final d = volvellePiece(a0, a1, inner, outer, volvelleGap, volvelleCorner);
    final loC = volvelleClamp(lo.x);
    final hiC = volvelleClamp(hi.x);
    final empty = d.getBounds().isEmpty;
    final none = empty || hiC - loC < 0.01;
    final full = !none && loC < 0.004 && hiC > 0.996;
    if (!full && !empty) {
      canvas.drawPath(d, ringPaint);
    }
    if (none) return;
    if (full) {
      canvas.drawPath(d, activePaint);
      return;
    }
    final sweep = volvellePiece(
      volvelleMix(a0, a1, loC) - 1e-3,
      volvelleMix(a0, a1, hiC) + 1e-3,
      (a) => inner(a) - 2,
      (a) => outer(a) + 2,
      0,
      0,
    );
    canvas.save();
    canvas.clipPath(d);
    canvas.drawPath(sweep, activePaint);
    canvas.restore();
  }
}

/// Pre-measured letter painters placed one by one along a curve.
class _Word {
  _Word._({
    required this.pale,
    required this.dark,
    required this.x,
    required this.baselines,
    required this.width,
  });

  factory _Word.build({
    required String text,
    required double fontSize,
    required TextStyle baseStyle,
    required TextScaler textScaler,
    required Color paleColor,
    required Color darkColor,
  }) {
    final chars = text.characters.toList(growable: false);
    final paleStyle = _textStyle(baseStyle, fontSize, 560, paleColor);
    final darkStyle = _textStyle(baseStyle, fontSize, 560, darkColor);

    double measure(String s) {
      final tp = TextPainter(
        text: TextSpan(text: s, style: paleStyle),
        textDirection: TextDirection.ltr,
        textScaler: textScaler,
        maxLines: 1,
      )..layout();
      final w = tp.width;
      tp.dispose();
      return w;
    }

    final pale = <TextPainter>[];
    final dark = <TextPainter>[];
    final x = <double>[];
    final baselines = <double>[];
    final prefix = StringBuffer();
    for (final ch in chars) {
      prefix.write(ch);
      final p = TextPainter(
        text: TextSpan(text: ch, style: paleStyle),
        textDirection: TextDirection.ltr,
        textScaler: textScaler,
        maxLines: 1,
      )..layout();
      final d = TextPainter(
        text: TextSpan(text: ch, style: darkStyle),
        textDirection: TextDirection.ltr,
        textScaler: textScaler,
        maxLines: 1,
      )..layout();
      final upTo = measure(prefix.toString());
      x.add(upTo - p.width / 2);
      baselines.add(p.computeDistanceToActualBaseline(TextBaseline.alphabetic));
      pale.add(p);
      dark.add(d);
    }
    return _Word._(
      pale: pale,
      dark: dark,
      x: x,
      baselines: baselines,
      width: measure(text),
    );
  }

  final List<TextPainter> pale;
  final List<TextPainter> dark;
  final List<double> x;
  final List<double> baselines;
  final double width;

  void dispose() {
    for (final p in pale) {
      p.dispose();
    }
    for (final d in dark) {
      d.dispose();
    }
  }
}

class _Cell {
  _Cell({required this.wash, required this.word});

  final _Wash wash;
  final _Word word;

  void dispose() => word.dispose();
}

class _Piece {
  _Piece({
    required this.wash,
    required this.word,
    required this.cells,
    required this.band,
    required this.lit,
    required this.play,
    required this.layers,
  });

  final _Wash wash;
  final _Word word;
  final List<_Cell> cells;
  final BeuiSolvedSpring band;
  final BeuiSolvedSpring lit;
  final BeuiSolvedSpring play;
  List<BeuiVolvelleLayer> layers;
  double posed = 0;

  void dispose() {
    word.dispose();
    for (final c in cells) {
      c.dispose();
    }
  }
}

abstract class _CardFace {
  void paint(Canvas canvas);
  void dispose();
}

class _QuestionFace extends _CardFace {
  _QuestionFace(
    String text,
    TextStyle baseStyle,
    TextScaler scaler,
    Color color,
  ) : _painter = TextPainter(
        text: TextSpan(
          text: text,
          style: _textStyle(baseStyle, 21, 560, color, letterSpacing: -0.015),
        ),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout() {
    _baseline = _painter.computeDistanceToActualBaseline(
      TextBaseline.alphabetic,
    );
  }

  final TextPainter _painter;
  late final double _baseline;

  @override
  void paint(Canvas canvas) {
    _painter.paint(canvas, Offset(-_painter.width / 2, 7 - _baseline));
  }

  @override
  void dispose() => _painter.dispose();
}

class _ValueFace extends _CardFace {
  _ValueFace({
    required String value,
    required String note,
    required double zoom,
    required TextStyle baseStyle,
    required TextScaler scaler,
    required VolvellePalette palette,
  }) {
    final rawValueW = _measureText(value, 44, 620, baseStyle, scaler);
    final valueSize = rawValueW > 0
        ? math.min(44.0, (44.0 * (volvelleHub * 2 - 40)) / rawValueW)
        : 44.0;
    final noteBase = volvelleClamp(12 * zoom, 13, 17);
    final rawNoteW = _measureText(note, noteBase, 480, baseStyle, scaler);
    final noteSize = rawNoteW > 0
        ? math.min(noteBase, (noteBase * 126) / rawNoteW)
        : noteBase;

    _valueSize = valueSize;
    _valuePainter = TextPainter(
      text: TextSpan(
        text: value,
        style: _textStyle(
          baseStyle,
          valueSize,
          620,
          palette.active,
          letterSpacing: -0.035,
        ),
      ),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    _valueBaseline = _valuePainter.computeDistanceToActualBaseline(
      TextBaseline.alphabetic,
    );

    _notePainter = TextPainter(
      text: TextSpan(
        text: note,
        style: _textStyle(baseStyle, noteSize, 480, palette.muted),
      ),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    _noteBaseline = _notePainter.computeDistanceToActualBaseline(
      TextBaseline.alphabetic,
    );
  }

  late final double _valueSize;
  late final TextPainter _valuePainter;
  late final double _valueBaseline;
  late final TextPainter _notePainter;
  late final double _noteBaseline;

  @override
  void paint(Canvas canvas) {
    final vy = _valueSize * 0.36 - 9;
    _valuePainter.paint(
      canvas,
      Offset(-_valuePainter.width / 2, vy - _valueBaseline),
    );
    _notePainter.paint(
      canvas,
      Offset(-_notePainter.width / 2, 33 - _noteBaseline),
    );
  }

  @override
  void dispose() {
    _valuePainter.dispose();
    _notePainter.dispose();
  }
}

class _PillFace extends _CardFace {
  _PillFace({
    required BeuiVolvelleItem item,
    required double zoom,
    required bool hover,
    required String spaceLabel,
    required TextStyle baseStyle,
    required TextScaler scaler,
    required VolvellePalette palette,
  }) : _zoom = zoom,
       _layers = item.icon(0),
       _palette = palette {
    _namePainter = TextPainter(
      text: TextSpan(
        text: item.name,
        style: _textStyle(baseStyle, 16, 560, palette.text),
      ),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    _nameBaseline = _namePainter.computeDistanceToActualBaseline(
      TextBaseline.alphabetic,
    );

    if (hover) {
      final keyPainter = TextPainter(
        text: TextSpan(
          text: spaceLabel,
          style: _textStyle(baseStyle, 12, 560, palette.muted),
        ),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      _keyPainter = keyPainter;
      _keyBaseline = keyPainter.computeDistanceToActualBaseline(
        TextBaseline.alphabetic,
      );
      _cap = keyPainter.width + 18;
    } else {
      _keyPainter = null;
      _keyBaseline = 0;
      _cap = 0;
    }

    const inset = volvellePillH - _kIcon / 2 + 3;
    _total =
        inset +
        _kIcon +
        9 +
        _namePainter.width +
        (_cap > 0 ? 14 + _cap + volvellePillH - 13 : volvellePillH - 4);
    _left = -_total / 2 + inset;
    pillHalfW = (_total / 2) * zoom;
  }

  final double _zoom;
  final List<BeuiVolvelleLayer> _layers;
  final VolvellePalette _palette;
  late final TextPainter _namePainter;
  late final double _nameBaseline;
  late final TextPainter? _keyPainter;
  late final double _keyBaseline;
  late final double _cap;
  late final double _total;
  late final double _left;
  late final double pillHalfW;

  @override
  void paint(Canvas canvas) {
    canvas.save();
    canvas.scale(_zoom);

    canvas.save();
    canvas.translate(_left, -_kIcon / 2);
    canvas.scale(_kIcon / 24);
    _paintIconLayers(
      canvas,
      _layers,
      mark: _palette.active,
      behind: _palette.ring,
    );
    canvas.restore();

    _namePainter.paint(canvas, Offset(_left + _kIcon + 9, 5.6 - _nameBaseline));

    final keyPainter = _keyPainter;
    if (keyPainter != null && _cap > 0) {
      final x = _total / 2 - (volvellePillH - 13) - _cap;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, -13, _cap, 26),
        const Radius.circular(13),
      );
      canvas.drawRRect(
        rect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = _palette.keyBorder,
      );
      keyPainter.paint(
        canvas,
        Offset(x + _cap / 2 - keyPainter.width / 2, 4.3 - _keyBaseline),
      );
    }

    canvas.restore();
  }

  @override
  void dispose() {
    _namePainter.dispose();
    _keyPainter?.dispose();
  }
}

class _Card {
  _Card({required this.face, required this.pos});

  _CardFace face;
  final double pos;

  void dispose() => face.dispose();
}

TextStyle _textStyle(
  TextStyle base,
  double fontSize,
  int weight,
  Color color, {
  double letterSpacing = 0,
}) => base.copyWith(
  fontSize: fontSize,
  color: color,
  height: 1.0,
  letterSpacing: letterSpacing == 0 ? null : letterSpacing * fontSize,
  fontWeight: weight >= 600
      ? FontWeight.w600
      : weight >= 500
      ? FontWeight.w500
      : FontWeight.w400,
  fontVariations: [ui.FontVariation('wght', weight.toDouble())],
);

double _measureText(
  String text,
  double size,
  int weight,
  TextStyle base,
  TextScaler scaler,
) {
  final tp = TextPainter(
    text: TextSpan(
      text: text,
      style: _textStyle(base, size, weight, const Color(0xFF000000)),
    ),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
    maxLines: 1,
  )..layout();
  final w = tp.width;
  tp.dispose();
  return w;
}

void _paintIconLayers(
  Canvas canvas,
  List<BeuiVolvelleLayer> layers, {
  required Color mark,
  required Color behind,
  double opacity = 1.0,
}) {
  final fill = Paint()
    ..style = PaintingStyle.fill
    ..color = mark.withValues(alpha: mark.a * opacity);
  final line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = mark.withValues(alpha: mark.a * opacity);
  final cut = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = behind.withValues(alpha: behind.a * opacity);

  for (final layer in layers) {
    if (layer.path.getBounds().isEmpty) continue;
    switch (layer.kind) {
      case BeuiVolvelleLayerKind.ink:
        canvas.drawPath(layer.path, fill);
      case BeuiVolvelleLayerKind.line:
        canvas.drawPath(layer.path, line);
      case BeuiVolvelleLayerKind.cut:
        canvas.drawPath(layer.path, cut);
    }
  }
}

class _View {
  _View({
    required this.hub,
    required this.inner,
    required this.outer,
    required this.span,
    required this.turn,
    required this.fold,
    required this.thick,
  });

  final VolvelleRadiusFn hub;
  final VolvelleRadiusFn inner;
  final VolvelleRadiusFn outer;
  final (double, double) Function(int i) span;
  final VolvelleRadiusFn turn;
  final double fold;
  final double thick;
}

class _FanCell {
  const _FanCell(this.a0, this.a1);
  final double a0;
  final double a1;
}

class _Fan {
  const _Fan(this.mid, this.half, this.cells);
  final double mid;
  final double half;
  final List<_FanCell> cells;
}

class _Push {
  const _Push(this.mid, this.half, this.by);
  final double mid;
  final double half;
  final double by;
}

/// All springs, state, hit-testing, and painting for one [BeuiVolvelle].
class VolvelleWheel extends ChangeNotifier {
  /// Creates a wheel attached to [vsync].
  VolvelleWheel({
    required TickerProvider vsync,
    required VolvelleWheelConfig config,
    required this.onOpenChanged,
    required this.onChoose,
    required this.onSemanticsChanged,
    required this.onFocusChanged,
  }) : _config = config,
       value = config.value,
       _signature = _computeSignature(config) {
    _ticker = vsync.createTicker(_onTick);
    _build();
    _showPill(still: true);
    width.set(pillW);
  }

  /// Called when the open state flips.
  final ValueChanged<bool> onOpenChanged;

  /// Called when a destination (and optional action) is chosen.
  final void Function(BeuiVolvelleItem item, BeuiVolvelleAction? action)
  onChoose;

  /// Called when semantics-facing state (open, aim, value, items) changes.
  final VoidCallback onSemanticsChanged;

  /// Requests focus move to menu (`true`) or back to trigger (`false`).
  final ValueChanged<bool> onFocusChanged;

  /// Whether the wheel is open.
  bool open = false;

  /// Currently highlighted choice.
  VolvelleChoice aim = VolvelleChoice.none;

  /// Selected item index.
  int value;

  /// Number of items currently built.
  int n = 0;

  /// Half-width of the closed pill in viewBox units (`REACH * 2`).
  double pillW = 60;

  /// How much text and the pill grow to stay readable in small containers.
  double zoom = 1;

  /// Who is currently holding the wheel open (`''`, `'pointer'`, or `'Space'`).
  String heldBy = '';

  /// Whether the pointer or keyboard moved away from the neutral trigger.
  bool heldMoved = false;

  /// Start position of the active pointer press in logical widget pixels.
  Offset heldStart = Offset.zero;

  /// Current painted width of the closed pill in logical units.
  double get currentPillHalfW => width.x;

  /// Current half-height of the closed pill in viewBox units.
  double get currentPillHalfH => volvellePillH * zoom;

  // Shared-clock springs matching wheel.ts verbatim.
  final BeuiSolvedSpring fold = BeuiSolvedSpring(0);
  final BeuiSolvedSpring thick = BeuiSolvedSpring(0);
  final BeuiSolvedSpring round = BeuiSolvedSpring(0);
  final BeuiSolvedSpring width = BeuiSolvedSpring(60);
  final BeuiSolvedSpring focus = BeuiSolvedSpring(0.4);
  final BeuiSolvedSpring power = BeuiSolvedSpring(0);
  final BeuiSolvedSpring press = BeuiSolvedSpring(0);
  final BeuiSolvedSpring turn = BeuiSolvedSpring(0);
  final BeuiSolvedSpring ring = BeuiSolvedSpring(0);

  VolvelleWheelConfig _config;
  Object _signature;
  double _containerWidth = 0;
  List<_Piece> _pieces = [];
  List<_Card> _cards = [];
  late final Ticker _ticker;
  Duration _lastElapsed = Duration.zero;
  bool _disposed = false;

  double get _label => volvelleClamp(12 * zoom, 15, 18);

  /// Updates container width and rebuilds cached measurements if [zoom] changes.
  void setContainerWidth(double containerWidth, {bool duringBuild = false}) {
    if (containerWidth <= 0 || containerWidth == _containerWidth) return;
    _containerWidth = containerWidth;
    if (_fit()) {
      _rebuild(_config.items, duringBuild: duringBuild);
    }
  }

  /// Takes new props without losing open state, highlighted item, or focus.
  void update(VolvelleWheelConfig next, {bool duringBuild = false}) {
    final prev = _config;
    final prevSig = _signature;
    _config = next;
    _signature = _computeSignature(next);
    final changed = prevSig != _signature;
    if (changed) {
      _rebuild(prev.items, duringBuild: duringBuild);
    }
    select(next.value, duringBuild: duringBuild);
  }

  static Object _computeSignature(VolvelleWheelConfig c) => (
    Object.hashAll(
      c.items.map(
        (it) => Object.hash(
          it.id,
          it.name,
          it.key,
          it.value,
          it.note,
          it.icon,
          Object.hashAll(
            it.actions.map((a) => Object.hash(a.name, a.value, a.note)),
          ),
        ),
      ),
    ),
    c.t('trigger'),
    c.t('question'),
    c.t('space'),
    c.t('menu'),
    c.t('instructions'),
    c.hover,
    c.palette,
    c.textStyle.fontFamily,
    c.textStyle.fontFamilyFallback?.join(','),
    c.textScaler,
    c.textDirection,
  );

  bool _fit() {
    final k = _containerWidth <= 0
        ? 1.0
        : _containerWidth / (volvelleReach * 2);
    final nextZoom = volvelleClamp((10 / k).round() / 10, 1.0, 1.5);
    if (nextZoom == zoom) return false;
    zoom = nextZoom;
    return true;
  }

  void _build([Map<String, _Piece>? before]) {
    final items = _config.items;
    final oldPieces = _pieces;
    n = items.length;
    _pieces = [
      for (final item in items)
        () {
          final old = before?[item.id];
          final wash = old != null ? _Wash(old.wash.lo, old.wash.hi) : _Wash();
          final band = old?.band ?? BeuiSolvedSpring(0);
          final lit = old?.lit ?? BeuiSolvedSpring(0);
          final play = old?.play ?? BeuiSolvedSpring(0);
          final word = _Word.build(
            text: item.name,
            fontSize: _label,
            baseStyle: _config.textStyle,
            textScaler: _config.textScaler,
            paleColor: _config.palette.text,
            darkColor: _config.palette.onActive,
          );
          final cells = [
            for (var j = 0; j < item.actions.length; j++)
              () {
                final oldCell = old != null && j < old.cells.length
                    ? old.cells[j]
                    : null;
                final cellWash = oldCell != null
                    ? _Wash(oldCell.wash.lo, oldCell.wash.hi)
                    : _Wash();
                final cellWord = _Word.build(
                  text: item.actions[j].name,
                  fontSize: _label,
                  baseStyle: _config.textStyle,
                  textScaler: _config.textScaler,
                  paleColor: _config.palette.text,
                  darkColor: _config.palette.onActive,
                );
                return _Cell(wash: cellWash, word: cellWord);
              }(),
          ];
          return _Piece(
            wash: wash,
            word: word,
            cells: cells,
            band: band,
            lit: lit,
            play: play,
            layers: item.icon(0),
          );
        }(),
    ];
    for (final p in oldPieces) {
      p.dispose();
    }
  }

  void _rebuild(List<BeuiVolvelleItem> before, {bool duringBuild = false}) {
    final items = _config.items;
    if (items.isEmpty) {
      for (final p in _pieces) {
        p.dispose();
      }
      _pieces = [];
      n = 0;
      return;
    }
    final was = aim;
    int find(int i) {
      if (i < 0 || i >= before.length) return -1;
      final id = before[i].id;
      return items.indexWhere((it) => it.id == id);
    }

    final beforeCount = n;
    value = math.max(0, find(value));
    final item = find(was.item);
    final action = item < 0
        ? -1
        : math.min(was.action, items[item].actions.length - 1);
    final moved = item != was.item || items.length != beforeCount;
    aim = VolvelleChoice(item, action);

    final map = <String, _Piece>{
      for (var i = 0; i < before.length && i < _pieces.length; i++)
        before[i].id: _pieces[i],
    };
    _build(map);

    if (item >= 0) {
      final p = _pieces[item];
      if (action < 0) p.band.to(0, time: 0.2);
      for (var j = 0; j < p.cells.length; j++) {
        if (j == action) {
          p.cells[j].wash.enter(0);
        } else {
          p.cells[j].wash.leave(0);
        }
      }
      if (moved) {
        focus.to(
          focus.x + volvelleWrap(_middle(item) - focus.x),
          time: 0.32,
          damp: 0.88,
        );
      }
    } else {
      power.to(0, time: 0.24);
    }

    // Refresh the active card face in place (matching wheel.ts line 365).
    for (final card in _cards) {
      if (card.pos == turn.goal) {
        card.face.dispose();
        card.face = _makeFace();
        break;
      }
    }
    if (!open) {
      if (_ticker.isActive) {
        width.to(pillW, time: 0.34, damp: 0.9);
      } else {
        width.set(pillW);
      }
    }
    if (!duringBuild) {
      _notifySemantics();
      notifyListeners();
      _wake();
    } else if (_config.reduced) {
      _stepAll(0, snap: true);
    } else if (!_ticker.isActive) {
      _lastElapsed = Duration.zero;
      _ticker.start();
    }
  }

  /// Selects [index] when closed (updating the pill).
  void select(int index, {bool duringBuild = false}) {
    if (value == index) return;
    value = index;
    if (!open) {
      _showPill();
      width.to(pillW, time: 0.34, damp: 0.9);
      if (duringBuild) {
        if (_config.reduced) {
          _stepAll(0, snap: true);
        } else if (!_ticker.isActive) {
          _lastElapsed = Duration.zero;
          _ticker.start();
        }
      } else {
        _wake();
      }
    }
    if (!duringBuild) _notifySemantics();
  }

  void _card(int dir, _CardFace fill, {bool still = false}) {
    var pos = turn.goal + (still ? 0 : dir);
    bool seen(_Card c) => (c.pos - turn.x).abs() < 0.9;
    while (_cards.any((c) => c.pos == pos && seen(c))) {
      pos += dir;
    }
    final remaining = <_Card>[];
    for (final c in _cards) {
      if (c.pos == pos) {
        c.dispose();
      } else {
        remaining.add(c);
      }
    }
    remaining.add(_Card(face: fill, pos: pos));
    _cards = remaining;
    if (!still) {
      turn.to(pos, time: 0.42, damp: 0.9);
    }
  }

  _CardFace _makeFace() {
    if (!open) {
      final pill = _PillFace(
        item: _config.items[value.clamp(0, _config.items.length - 1)],
        zoom: zoom,
        hover: _config.hover,
        spaceLabel: _config.t('space'),
        baseStyle: _config.textStyle,
        scaler: _config.textScaler,
        palette: _config.palette,
      );
      pillW = pill.pillHalfW;
      return pill;
    }
    final item = aim.item >= 0 && aim.item < _config.items.length
        ? _config.items[aim.item]
        : null;
    if (item == null) {
      return _QuestionFace(
        _config.t('question'),
        _config.textStyle,
        _config.textScaler,
        _config.palette.text,
      );
    }
    final useAction = aim.action >= 0 && aim.action < item.actions.length;
    final val = useAction ? item.actions[aim.action].value : item.value;
    final note = useAction ? item.actions[aim.action].note : item.note;
    return _ValueFace(
      value: val,
      note: note,
      zoom: zoom,
      baseStyle: _config.textStyle,
      scaler: _config.textScaler,
      palette: _config.palette,
    );
  }

  void _showPill({bool still = false}) {
    _card(-1, _makeFace(), still: still);
  }

  // ————— state —————

  /// Opens the wheel. When [keyboard] is true, immediately highlights [value].
  void show({bool keyboard = false}) {
    if (open || _config.items.isEmpty) return;
    open = true;
    aim = VolvelleChoice.none;
    power.set(0);
    fold.to(1, time: 0.46, damp: 1);
    thick.to(1, time: 0.3, damp: 0.86);
    round.to(1, time: 0.34, damp: 0.84);
    _card(1, _makeFace());
    _notifySemantics();
    if (keyboard) {
      point(VolvelleChoice(value, -1), null);
    }
    onFocusChanged(true);
    onOpenChanged(true);
    _wake();
  }

  /// Closes the wheel, optionally committing [choice].
  void hide(VolvelleChoice? choice, {bool returnFocus = true}) {
    if (!open) return;
    open = false;
    heldBy = '';
    heldMoved = false;
    onOpenChanged(false);
    if (returnFocus) onFocusChanged(false);
    _release();
    aim = VolvelleChoice.none;
    if (choice != null && !_config.controlled) {
      value = choice.item;
    }
    press.to(0, time: 0.16);
    power.to(0, time: 0.24);
    fold.to(0, time: 0.34, damp: 1);
    thick.to(0, time: 0.26, damp: 1, wait: 0.1);
    round.to(0, time: 0.34, damp: 0.9, wait: 0.09);
    _showPill();
    width.to(pillW, time: 0.34, damp: 0.9);
    _notifySemantics();
    _wake();
    if (choice != null &&
        choice.item >= 0 &&
        choice.item < _config.items.length) {
      final it = _config.items[choice.item];
      final action = choice.action < 0 || choice.action >= it.actions.length
          ? null
          : it.actions[choice.action];
      onChoose(it, action);
    }
  }

  /// Commits the current [aim], or cancels if nothing is highlighted.
  void commit() {
    hide(aim.item < 0 ? null : aim);
  }

  void _release([int dir = 0]) {
    if (aim.item < 0 || aim.item >= _pieces.length) return;
    final p = _pieces[aim.item];
    p.band.to(0, time: 0.2);
    p.lit.to(0, time: 0.2);
    p.play.to(0, time: 0.34);
    p.wash.leave(dir);
    for (final c in p.cells) {
      c.wash.leave(0);
    }
  }

  /// Highlights [next] (and aims the fisheye toward optional [angle]).
  void point(VolvelleChoice next, double? angle) {
    final was = aim;
    if (was != next) {
      final sideways = was.item >= 0 && next.item >= 0 && was.item != next.item;
      final dir = sideways
          ? (volvelleWrap(
              ((next.item - was.item) * volvelleTau) / n,
            ).sign.toInt())
          : next.action > was.action
          ? 1
          : next.item < 0
          ? -1
          : next.action < was.action
          ? -1
          : 1;
      final effectiveDir = sideways && dir == 0 ? 1 : dir;
      if (was.item != next.item) {
        _release(sideways ? effectiveDir : 0);
      }
      aim = next;
      if (next.item >= 0 && next.item < _pieces.length) {
        final p = _pieces[next.item];
        p.lit.to(1, time: 0.17);
        if (was.item != next.item) {
          p.wash.enter(sideways ? effectiveDir : 0);
        }
        p.play.to(1, time: 0.95);
        p.band.to(
          next.action >= 0 ? 1 : 0,
          time: next.action >= 0 ? 0.32 : 0.2,
          damp: next.action >= 0 ? 0.84 : 1,
        );
        final way = math.cos(_middle(next.item)) < 0 ? -1 : 1;
        final along =
            was.item == next.item && was.action >= 0 && next.action >= 0
            ? (next.action - was.action).sign * way
            : 0;
        for (var i = 0; i < p.cells.length; i++) {
          if (i == next.action) {
            p.cells[i].wash.enter(along);
          } else {
            p.cells[i].wash.leave(along);
          }
        }
      }
      _card(next.item >= 0 ? effectiveDir : -1, _makeFace());
      power.to(next.item >= 0 ? 1 : 0, time: 0.34, damp: 0.9);
      _notifySemantics();
    }
    if (next.item >= 0 && next.item < n) {
      final mid = _middle(next.item);
      final target =
          mid +
          (angle == null
              ? 0.0
              : volvelleClamp(volvelleWrap(angle - mid), -0.7, 0.7) * 0.16);
      if (power.x < 0.02) focus.set(target);
      focus.to(
        focus.x + volvelleWrap(target - focus.x),
        time: 0.32,
        damp: 0.88,
      );
    }
    _wake();
  }

  /// Sets the keyboard focus ring state on the closed pill.
  void setFocusRing(bool visible) {
    ring.to(visible ? 1 : 0, time: 0.12);
    _wake();
  }

  /// Sets the hover swell state for a real mouse over the closed pill.
  void setHover(bool hovering) {
    if (open) return;
    press.to(hovering ? -1 : 0, time: 0.2, damp: hovering ? 0.8 : 1);
    _wake();
  }

  /// Plays the brief tap-down pulse on opening from closed.
  void pulsePressDown() {
    press.set(1);
    press.to(0, time: 0.3);
    _wake();
  }

  /// Sets pressed squish when pressing down on the open wheel.
  void setPressDown() {
    press.to(1, time: 0.12);
    _wake();
  }

  double _middle(int i) => ((i + 0.5) / n) * volvelleTau;

  // ————— hit testing —————

  /// Converts a widget-local position inside [size] into viewBox `(r, a)`.
  ({double r, double a}) locate(Offset local, Size size) {
    final k = (volvelleReach * 2) / size.width;
    final x = (local.dx - size.width / 2) * k;
    final y = (local.dy - size.height / 2) * k;
    return (
      r: math.sqrt(x * x + y * y),
      a: (math.atan2(x, -y) + volvelleTau) % volvelleTau,
    );
  }

  /// Whether [local] inside [size] lies on the closed pill.
  bool hitsPill(Offset local, Size size) {
    final k = (volvelleReach * 2) / size.width;
    final x = (local.dx - size.width / 2) * k;
    final y = (local.dy - size.height / 2) * k;
    return x.abs() <= currentPillHalfW && y.abs() <= currentPillHalfH;
  }

  /// Highlights the item or action under [local], using goal geometry.
  /// Returns the pointer's radius in viewBox units.
  double pointAt(Offset local, Size size) {
    final (:r, :a) = locate(local, size);
    if (r < volvelleHub * 0.72) {
      point(VolvelleChoice.none, null);
      return r;
    }
    final v = _view(goal: true);
    final cur = aim.item;
    if (cur >= 0 && cur < _pieces.length) {
      final f = _fan(cur, v);
      final d = volvelleWrap(a - f.mid);
      final edge =
          v.outer(a) + (aim.action >= 0 ? -volvelleGap : volvelleGap / 2);
      if (f.cells.isNotEmpty && r > edge && d.abs() < f.half + 0.12) {
        var best = 0;
        var bestOff = double.infinity;
        for (var j = 0; j < f.cells.length; j++) {
          final c = f.cells[j];
          final off =
              volvelleWrap(a - (c.a0 + c.a1) / 2).abs() - (c.a1 - c.a0) / 2;
          if (off < bestOff) {
            bestOff = off;
            best = j;
          }
        }
        point(VolvelleChoice(cur, best), a);
        return r;
      }
    }
    var item = ((a / volvelleTau) * n).floor() % n;
    if (cur >= 0 &&
        volvelleWrap(a - _middle(cur)).abs() < volvelleTau / n / 2 + _kGrip) {
      item = cur;
    }
    point(VolvelleChoice(item, -1), a);
    return r;
  }

  // ————— view & fan geometry —————

  _View _view({bool goal = false}) {
    double get(BeuiSolvedSpring k) => goal ? k.goal : k.x;
    final focusVal = get(focus);
    final powerVal = get(power);
    final pressVal = math.max(-0.6, press.x);
    final foldVal = get(fold);
    final thickVal = math.max(0.0, get(thick));
    final roundVal = get(round);
    final swell = powerVal * (1 - 0.45 * math.max(0.0, pressVal));
    final more = 2 * math.max(0.0, -pressVal);
    final high = volvelleMix(
      volvellePillH * zoom + more,
      volvelleHub,
      roundVal,
    );
    final shape = volvellePill(
      math.max(high, volvelleMix(get(width) + more, volvelleHub, roundVal)),
      high,
    );
    double turnFn(double rest) {
      final raw = rest - focusVal;
      final d = raw > math.pi
          ? raw - volvelleTau
          : raw < -math.pi
          ? raw + volvelleTau
          : raw;
      return focusVal + volvelleFisheye(d, _kFish * powerVal);
    }

    double hubFn(double a) =>
        shape(a) +
        0.42 *
            volvelleSwell *
            swell *
            volvelleBell(volvelleWrap(a - focusVal), 0.6);
    double innerFn(double a) => hubFn(a) + volvelleGap;
    double outerFn(double a) =>
        innerFn(a) +
        thickVal *
            (volvelleRing +
                0.58 *
                    volvelleSwell *
                    swell *
                    volvelleBell(volvelleWrap(a - focusVal), 0.85));
    (double, double) spanFn(int i) {
      final half = (volvelleTau / n / 2) * foldVal;
      final mid = (i + 0.5) * 2 * half;
      final d = volvelleWrap(mid - focusVal);
      return (
        focusVal + volvelleFisheye(d - half, _kFish * powerVal),
        focusVal + volvelleFisheye(d + half, _kFish * powerVal),
      );
    }

    return _View(
      hub: hubFn,
      inner: innerFn,
      outer: outerFn,
      span: spanFn,
      turn: turnFn,
      fold: foldVal,
      thick: thickVal,
    );
  }

  _Fan _fan(int i, _View v) {
    final p = _pieces[i];
    final (a0, a1) = v.span(i);
    final mid = (a0 + a1) / 2;
    final r = v.outer(mid) + volvelleGap + volvelleBand / 2;
    final wide = [
      for (final c in p.cells) (c.word.width + 2 * 17 + volvelleGap) / r,
    ];
    final half = wide.fold(0.0, (x, y) => x + y) / 2;
    final way = math.cos(mid) < 0 ? -1.0 : 1.0;
    var a = mid - way * half;
    final cells = <_FanCell>[];
    for (final w in wide) {
      final b = a + way * w;
      cells.add(_FanCell(math.min(a, b), math.max(a, b)));
      a = b;
    }
    return _Fan(mid, half, cells);
  }

  // ————— animation loop —————

  void _wake() {
    if (_disposed) return;
    if (_config.reduced) {
      _stepAll(0, snap: true);
      notifyListeners();
      return;
    }
    if (_ticker.isActive) return;
    _lastElapsed = Duration.zero;
    _ticker.start();
  }

  void _onTick(Duration elapsed) {
    final dt = volvelleClamp(
      (elapsed - _lastElapsed).inMicroseconds / 1e6,
      0,
      0.05,
    );
    _lastElapsed = elapsed;
    final busy = _stepAll(dt, snap: _config.reduced);
    if (!busy) {
      _ticker.stop();
    }
    notifyListeners();
  }

  bool _stepAll(double dt, {required bool snap}) {
    var busy = false;
    for (final s in [
      fold,
      thick,
      round,
      width,
      focus,
      power,
      press,
      turn,
      ring,
    ]) {
      if (s.step(dt, snap: snap)) busy = true;
    }
    for (final p in _pieces) {
      for (final s in [p.band, p.lit, p.play, p.wash.lo, p.wash.hi]) {
        if (s.step(dt, snap: snap)) busy = true;
      }
      for (final c in p.cells) {
        if (c.wash.lo.step(dt, snap: snap)) busy = true;
        if (c.wash.hi.step(dt, snap: snap)) busy = true;
      }
    }
    // Prune off-screen cards after stepping turn.
    final kept = <_Card>[];
    for (final c in _cards) {
      final d = c.pos - turn.x;
      if (d.abs() > 1.6 && (c.pos - turn.goal).abs() > 0.5) {
        c.dispose();
      } else {
        kept.add(c);
      }
    }
    _cards = kept;
    return busy;
  }

  void _notifySemantics() {
    onSemanticsChanged();
  }

  // ————— drawing —————

  /// Paints the entire wheel in its own `[-REACH, REACH]` coordinate space,
  /// scaled to fill [size].
  void paint(Canvas canvas, Size size) {
    if (n == 0 || size.isEmpty) return;

    final scale = size.width / (volvelleReach * 2);
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale);

    final palette = _config.palette;
    final ringPaint = Paint()
      ..style = PaintingStyle.fill
      ..color = palette.ring;
    final activePaint = Paint()
      ..style = PaintingStyle.fill
      ..color = palette.active;

    final v = _view();
    final pushes = <_Push>[];

    // Precompute pieces and push envelopes so ticks can be drawn underneath,
    // matching wheel.ts SVG z-order (ticks, bands, ring, hub, disc).
    final tickData = <(_Piece, int, double, double, double, double, _Fan?)>[];
    for (var i = 0; i < _pieces.length; i++) {
      final p = _pieces[i];
      final (a0, a1) = v.span(i);
      final mid = (a0 + a1) / 2;
      final wide = (a1 - a0) * ((v.inner(mid) + v.outer(mid)) / 2);
      final bandVal = math.max(0.0, p.band.x);
      final f = bandVal > 0.02 ? _fan(i, v) : null;
      if (f != null) {
        pushes.add(_Push(mid, f.half, bandVal * (volvelleBand + volvelleGap)));
      }
      tickData.add((p, i, a0, a1, mid, wide, f));
    }

    // 1. Scale ticks round the outside.
    final show = v.thick;
    if (show > 0.05) {
      final tickPath = Path();
      final marks = n * 9;
      for (var k = 0; k <= marks; k++) {
        final rest = (k / marks) * volvelleTau * v.fold;
        if (k == marks && v.fold > 0.999) continue;
        final a = v.turn(rest);
        final near = volvelleBell(volvelleWrap(a - focus.x), 0.5) * power.x;
        var push = 0.0;
        for (final q in pushes) {
          push = math.max(
            push,
            q.by *
                (1 -
                    volvelleSmooth(
                      q.half - 0.02,
                      q.half + 0.2,
                      volvelleWrap(a - q.mid).abs(),
                    )),
          );
        }
        final r = v.outer(a) + 9 + push;
        final length = ((k % 9 != 0) ? 3.5 : 7.0) + 4 * near;
        final p0 = volvelleAt(r, a);
        final p1 = volvelleAt(r + length * show, a);
        tickPath
          ..moveTo(p0.dx, p0.dy)
          ..lineTo(p1.dx, p1.dy);
      }
      final tickOpacity = volvelleSmooth(0.3, 1, show);
      if (tickOpacity > 0.001) {
        canvas.drawPath(
          tickPath,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.25
            ..strokeCap = StrokeCap.round
            ..color = palette.scale.withValues(
              alpha: palette.scale.a * tickOpacity,
            ),
        );
      }
    }

    // 2. Outer action bands.
    for (final (p, _, _, _, mid, _, f) in tickData) {
      if (f == null) continue;
      final bandVal = math.max(0.0, p.band.x);
      final spreadFactor = math.min(bandVal, 1.04);
      final openAmount = volvelleMix(0.55, 1, spreadFactor);
      double from(double a) =>
          v.outer(a) + volvelleGap * math.min(1, bandVal * 2);
      double to(double a) => from(a) + volvelleBand * bandVal;
      final sp = volvelleSmooth(0.3, 1, bandVal);
      final wordAlpha = volvelleSmooth(0.35, 0.9, bandVal);
      for (var j = 0; j < p.cells.length && j < f.cells.length; j++) {
        final c = p.cells[j];
        final cell = f.cells[j];
        final b0 = mid + (cell.a0 - mid) * openAmount;
        final b1 = mid + (cell.a1 - mid) * openAmount;
        c.wash.paint(canvas, b0, b1, from, to, ringPaint, activePaint);
        final m = (b0 + b1) / 2;
        _lay(
          canvas,
          c.word,
          (a) => (from(a) + to(a)) / 2,
          m,
          (-c.word.width / 2) * sp,
          sp,
          wordAlpha,
          (a) => c.wash.has((a - b0) / (b1 - b0)),
        );
      }
    }

    // 3. Main ring pieces, icons, and labels.
    for (final (p, i, a0, a1, mid, wide, _) in tickData) {
      final litVal = p.lit.x;
      final shown = v.thick > 0.04 && wide > volvelleGap + 2;
      if (shown) {
        p.wash.paint(canvas, a0, a1, v.inner, v.outer, ringPaint, activePaint);
      }
      final spread =
          volvelleClamp((wide - 124) / 34) * volvelleSmooth(0, 0.4, litVal);
      final total = _kIcon + spread * (9 + p.word.width);
      double lane(double a) => (v.inner(a) + v.outer(a)) / 2;
      final way = math.cos(mid) < 0 ? -1.0 : 1.0;
      final ia = mid + (way * (_kIcon - total)) / 2 / lane(mid);
      final iconPos = volvelleAt(lane(ia), ia);
      final grow =
          volvelleSmooth(0.35, 0.95, v.thick) * volvelleSmooth(20, 40, wide);
      final k = (_kIcon / 24) * volvelleMix(0.7, 1, grow);

      if ((p.posed - p.play.x).abs() > 1e-3) {
        p.posed = p.play.x;
        p.layers = _config.items[i].icon(volvelleClamp(p.play.x));
      }
      if (grow > 0.001) {
        final over = p.wash.has((ia - a0) / (a1 - a0));
        canvas.save();
        canvas.translate(iconPos.dx - 12 * k, iconPos.dy - 12 * k);
        canvas.scale(k);
        _paintIconLayers(
          canvas,
          p.layers,
          mark: over ? palette.onActive : palette.text,
          behind: over ? palette.active : palette.ring,
          opacity: grow,
        );
        canvas.restore();
      }

      _lay(
        canvas,
        p.word,
        lane,
        mid,
        _kIcon / 2 + 9 * spread - (total - _kIcon) / 2,
        spread,
        1,
        (a) => p.wash.has((a - a0) / (a1 - a0)),
      );
    }

    // 4. Hub focus stroke (paint-order: stroke, so behind the fill) and fill.
    final shape = volvelleBlob(v.hub);
    final ringStroke = 3 * ring.x * (open ? 0 : 1);
    if (ringStroke > 0.01) {
      canvas.drawPath(
        shape,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = ringStroke
          ..color = palette.text,
      );
    }
    canvas.drawPath(shape, ringPaint);

    // 5. Rotating card disc clipped inside the hub window.
    canvas.save();
    canvas.clipPath(shape);
    for (final c in _cards) {
      final d = c.pos - turn.x;
      if (d.abs() > 1.6 && (c.pos - turn.goal).abs() > 0.5) continue;
      canvas.save();
      canvas.translate(0, volvelleHub * 2.6);
      canvas.rotate(d * 46 * math.pi / 180);
      canvas.translate(0, -volvelleHub * 2.6);
      c.face.paint(canvas);
      canvas.restore();
    }
    canvas.restore();

    canvas.restore();
  }

  void _lay(
    Canvas canvas,
    _Word word,
    VolvelleRadiusFn r,
    double mid,
    double start,
    double spread,
    double alpha,
    bool Function(double a) isOnTone,
  ) {
    final under = math.cos(mid) < 0;
    final way = under ? -1.0 : 1.0;
    final rad = r(mid);
    for (var j = 0; j < word.pale.length; j++) {
      final on = alpha * volvelleSmooth(j * 0.05, 0.55 + j * 0.05, spread);
      if (on < 0.01) continue;
      final a = mid + (way * (start + word.x[j] * spread)) / rad;
      final pos = volvelleAt(r(a) + (under ? 1 : -1) * _label * 0.355, a);
      final tp = isOnTone(a) ? word.dark[j] : word.pale[j];
      final offset = Offset(-tp.width / 2, -word.baselines[j]);
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(a + (under ? math.pi : 0));
      if (on < 0.999) {
        final rect = Rect.fromLTWH(
          offset.dx - 2,
          offset.dy - 2,
          tp.width + 4,
          tp.height + 4,
        );
        canvas.saveLayer(rect, Paint()..color = Color.fromRGBO(0, 0, 0, on));
        tp.paint(canvas, offset);
        canvas.restore();
      } else {
        tp.paint(canvas, offset);
      }
      canvas.restore();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker.dispose();
    for (final p in _pieces) {
      p.dispose();
    }
    _pieces = [];
    for (final c in _cards) {
      c.dispose();
    }
    _cards = [];
    super.dispose();
  }
}

/// Repaints [wheel] directly from its [ChangeNotifier] ticks.
class VolvellePainter extends CustomPainter {
  /// Creates a painter backed by [wheel].
  VolvellePainter(this.wheel) : super(repaint: wheel);

  /// The wheel instance owning geometry and springs.
  final VolvelleWheel wheel;

  @override
  void paint(Canvas canvas, Size size) => wheel.paint(canvas, size);

  @override
  bool shouldRepaint(VolvellePainter oldDelegate) => oldDelegate.wheel != wheel;
}
