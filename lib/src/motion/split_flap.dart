/// Split-flap display: a row of tiles whose flaps turn over, one letter at a
/// time, until each tile shows its letter, the way a departure board does.
///
/// Port of `components/motion/split-flap.tsx`.
library;

import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../sound/sound_provider.dart';
import '../sound/sounds.dart';
import '../theme/beui_colors.dart';
import '../theme/beui_text_theme.dart';
import '../tokens/motion.dart';
import '_announcer.dart';
import 'micro/_micro_button.dart' show microKeyframe;

/// The order of the flaps on every tile, like the drum of a real board.
const String beuiSplitFlapCharacters =
    " ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789:.,-/!?&'+";

/// Where the text sits when it is shorter than the number of tiles.
enum BeuiSplitFlapAlign {
  /// Text starts at the first tile and the blanks follow it.
  left,

  /// Text ends at the last tile, with blanks in front.
  right,

  /// Text sits in the middle, with blanks split on both sides.
  center,
}

/// A split-flap display. Each tile turns its flaps forward through
/// [characters] until it reaches the next letter, one tile after another.
///
/// The text is shown in upper case. Screen readers hear [value] once each time
/// it settles, not once per flap. Pass [onSettled] to learn when every tile has
/// landed on [value].
///
/// Reduced motion (the platform's disable-animations setting) swaps the letters
/// with no flaps, and the display stops moving once it has settled.
///
/// ```dart
/// BeuiSplitFlap(value: 'OSLO', length: 8)
/// ```
class BeuiSplitFlap extends StatefulWidget {
  /// Creates a split-flap display that shows [value].
  const BeuiSplitFlap({
    required this.value,
    this.length,
    this.align = BeuiSplitFlapAlign.left,
    this.initialValue,
    this.characters = beuiSplitFlapCharacters,
    this.maxFlips = 10,
    this.flipDuration = const Duration(milliseconds: 80),
    this.stagger = const Duration(milliseconds: 30),
    this.delay = Duration.zero,
    this.sound = false,
    this.onSettled,
    this.style,
    this.tileColor,
    super.key,
  });

  /// The text the board shows. Letters are shown in upper case.
  final String value;

  /// Number of tiles. Shorter text is padded with blanks and longer text is
  /// cut. Defaults to the number of characters in [value].
  final int? length;

  /// Where the text sits when it is shorter than [length].
  final BeuiSplitFlapAlign align;

  /// The text the tiles show on the first frame, flipping to [value] once
  /// mounted. Defaults to [value], so nothing flips on mount.
  final String? initialValue;

  /// The flap order on every tile. A tile only flips forward through it,
  /// wrapping at the end.
  final String characters;

  /// The most flaps a tile turns per change. The rest of the drum is skipped.
  final int maxFlips;

  /// How long one flap takes to fall. The last flap of a run is slower.
  final Duration flipDuration;

  /// The gap between neighbouring tiles starting to turn.
  final Duration stagger;

  /// How long before the first tile starts, so several rows can cascade.
  final Duration delay;

  /// Plays a soft click as flaps land. Off by default.
  final bool sound;

  /// Called once every tile has settled on the latest [value].
  final VoidCallback? onSettled;

  /// Text style merged over the ambient style. Its font size sets the tile
  /// size (a tile is one em wide and 1.4 em tall) and its colour sets the
  /// letters. Defaults to the ambient font size and [BeuiColors.foreground].
  final TextStyle? style;

  /// Tile background. Defaults to [BeuiColors.muted].
  final Color? tileColor;

  @override
  State<BeuiSplitFlap> createState() => _BeuiSplitFlapState();
}

// Shortest gap between two clicks, so a whole row landing at once reads as a
// rattle instead of one loud burst.
const double _soundGapMs = 28;

// Flaps before the last one turn at this share of the flip duration, like a
// drum that is already spinning.
const double _spinPace = 0.7;

// The last flap's landing, bounce included, takes this many falls.
const double _landStretch = 1.9;

// How far the last flap kicks back up off the stop, in degrees.
const double _bounceDeg = 14;

// Each flap's speed varies by up to this share either way, so a row never
// turns in lockstep.
const double _jitter = 0.14;

// The bottom half picks up the falling flap mid-swing, so it starts fast and
// keeps accelerating until it hits the stop. Specific to this hinge.
const Cubic _swing = Cubic(0.3, 0.3, 0.8, 0.6);

// Geometry, in ems of the tile font size.
const double _tileWidthEm = 1;
const double _tileHeightEm = 1.4;
const double _gapEm = 0.1;
const double _radiusEm = 0.14;
const double _ruleEm = 0.04;
// CSS `perspective: 4em` on the tile.
const double _perspectiveEm = 4;

/// A steady pseudo-random factor around 1 for a tile and flap number.
double _flapJitter(int seed, int step) {
  final noise = math.sin(seed * 12.9898 + step * 78.233) * 43758.5453;
  return 1 + ((noise - noise.floor()) * 2 - 1) * _jitter;
}

/// The row of flap letters for [value], upper-cased and aligned in [length].
List<String> _layoutLetters(
  String value,
  int length,
  BeuiSplitFlapAlign align,
) {
  final letters = value
      .toUpperCase()
      .runes
      .map((rune) => String.fromCharCode(rune))
      .toList();
  final cut = letters.length > length ? letters.sublist(0, length) : letters;
  final space = length - cut.length;
  final before = switch (align) {
    BeuiSplitFlapAlign.left => 0,
    BeuiSplitFlapAlign.right => space,
    BeuiSplitFlapAlign.center => space ~/ 2,
  };
  return [
    for (var i = 0; i < before; i++) ' ',
    ...cut,
    for (var i = 0; i < space - before; i++) ' ',
  ];
}

/// Next flap on the way from [from] to [to], skipping ahead so that at most
/// [maxFlips] remain. Mirrors `nextCharacter` in the source.
String _nextCharacter(String from, String to, List<String> drum, int maxFlips) {
  final size = drum.length;
  final target = drum.indexOf(to);
  if (target == -1) return to;
  final current = drum.indexOf(from);
  final distance = current == -1 ? size : (target - current + size) % size;
  if (distance > maxFlips) {
    return drum[((target - maxFlips + 1) % size + size) % size];
  }
  return drum[(current + 1) % size];
}

enum _Phase { idle, waiting, falling, landing }

/// One tile's run. Mutable and driven by the single ticker, so a flip never
/// rebuilds the widget tree.
class _Tile {
  _Tile(this.seed, this.shown, this.goal);

  /// The tile's position. Neighbours turn at slightly different speeds.
  final int seed;

  /// The letter the tile shows at rest.
  String shown;

  /// The letter the tile is heading for. A change mid-run only redirects it.
  String goal;

  bool running = false;
  _Phase phase = _Phase.idle;
  double waitMs = 0;
  double phaseMs = 0;
  double fallMs = 0;
  double landMs = 0;
  String from = ' ';
  String to = ' ';
  bool last = false;
  int step = 0;

  bool get flipping => phase == _Phase.falling || phase == _Phase.landing;
}

class _BeuiSplitFlapState extends State<BeuiSplitFlap>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  // Bumped once per frame; the painter listens, so only it repaints.
  final ValueNotifier<int> _repaint = ValueNotifier<int>(0);
  final Stopwatch _clock = clock.stopwatch()..start();
  final List<_Tile> _tiles = [];
  Set<int> _pending = {};
  List<String> _targets = const [];
  List<String> _laidOut = const [];
  bool _started = false;
  bool _reduce = false;
  bool _tickerOn = true;
  bool _settledQueued = false;
  Duration _last = Duration.zero;
  int _lastSoundMs = -1000000;
  String _spoken = '';

  // Glyph painters, rebuilt when the text style changes.
  TextStyle? _glyphStyle;
  final Map<String, TextPainter> _glyphs = {};

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    final length = widget.length ?? widget.value.runes.length;
    _targets = _layoutLetters(widget.value, length, widget.align);
    final starts = _startLetters(length);
    _laidOut = starts;
    // Nothing is pending unless the first text differs from the initial one.
    _pending = listEquals(starts, _targets)
        ? <int>{}
        : {for (var i = 0; i < _targets.length; i++) i};
    for (var i = 0; i < _targets.length; i++) {
      _tiles.add(_Tile(i, starts[i], _targets[i]));
    }
  }

  List<String> _startLetters(int length) =>
      _layoutLetters(widget.initialValue ?? widget.value, length, widget.align);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = MediaQuery.disableAnimationsOf(context);
    final tickerOn = TickerMode.valuesOf(context).enabled;
    _tickerOn = tickerOn;
    if (!tickerOn) _finishAll();
    if (!_started) {
      _started = true;
      // From here on only a new text settles the board again.
      _laidOut = _targets;
      _retarget();
    }
  }

  @override
  void didUpdateWidget(covariant BeuiSplitFlap oldWidget) {
    super.didUpdateWidget(oldWidget);
    final length = widget.length ?? widget.value.runes.length;
    final targets = _layoutLetters(widget.value, length, widget.align);
    if (listEquals(targets, _laidOut)) return;
    final starts = _startLetters(length);
    _laidOut = targets;
    _targets = targets;
    _pending = {for (var i = 0; i < targets.length; i++) i};
    while (_tiles.length > targets.length) {
      _tiles.removeLast();
    }
    while (_tiles.length < targets.length) {
      final i = _tiles.length;
      _tiles.add(_Tile(i, starts[i], targets[i]));
    }
    _retarget();
  }

  /// Points every tile at its letter. A running tile only takes the new goal:
  /// its loop reads the goal before each flap, so it steers toward it.
  void _retarget() {
    for (var i = 0; i < _tiles.length; i++) {
      final tile = _tiles[i];
      tile.goal = _targets[i];
      if (tile.running) continue;
      if (tile.shown == tile.goal) {
        _settle(i);
      } else if (_reduce || !_tickerOn) {
        // No movement wanted, or no ticks will come: land on the letter now.
        tile.shown = tile.goal;
        _settle(i);
      } else {
        _startRun(i, tile);
      }
    }
  }

  void _startRun(int index, _Tile tile) {
    tile.running = true;
    tile.step = 0;
    tile.waitMs = _reduce ? 0 : _ms(widget.delay) + _ms(widget.stagger) * index;
    tile.phase = _Phase.waiting;
    if (tile.waitMs <= 0) _beginFlap(tile);
    _ensureTicking();
  }

  /// Starts the next flap. Reduced motion and a disabled ticker make it
  /// instant: zero-length phases finish within the same advance.
  void _beginFlap(_Tile tile) {
    // Reduced motion (turned on mid-run) lands in one flap with no pace.
    final instant = _reduce;
    final drum = widget.characters.runes
        .map((rune) => String.fromCharCode(rune))
        .toList();
    final next = instant
        ? tile.goal
        : _nextCharacter(
            tile.shown,
            tile.goal,
            drum,
            math.max(1, widget.maxFlips),
          );
    tile.from = tile.shown;
    tile.to = next;
    tile.last = next == tile.goal;
    final pace = instant
        ? 0.0
        : _ms(widget.flipDuration) * _flapJitter(tile.seed, tile.step);
    tile.step++;
    tile.fallMs = tile.last ? pace : pace * _spinPace;
    tile.landMs = tile.last ? pace * _landStretch : pace * _spinPace;
    tile.phaseMs = 0;
    tile.phase = _Phase.falling;
  }

  void _endFlap(int index, _Tile tile) {
    tile.shown = tile.to;
    tile.phase = _Phase.idle;
    _flipped();
    if (tile.shown == tile.goal) {
      tile.running = false;
      _settle(index);
    } else {
      _beginFlap(tile);
    }
  }

  /// Turns every running tile to its goal at once. Used when tickers are off.
  void _finishAll() {
    for (var i = 0; i < _tiles.length; i++) {
      final tile = _tiles[i];
      if (!tile.running) continue;
      tile.shown = tile.goal;
      tile.phase = _Phase.idle;
      tile.running = false;
      _settle(i);
    }
  }

  void _advance(int index, _Tile tile, double dt) {
    var left = dt;
    while (tile.running && left > 0) {
      switch (tile.phase) {
        case _Phase.idle:
          left = 0;
        case _Phase.waiting:
          if (tile.waitMs > left) {
            tile.waitMs -= left;
            left = 0;
          } else {
            left -= tile.waitMs;
            tile.waitMs = 0;
            _beginFlap(tile);
          }
        case _Phase.falling:
          final room = tile.fallMs - tile.phaseMs;
          if (room > left) {
            tile.phaseMs += left;
            left = 0;
          } else {
            left -= room;
            tile.phaseMs = 0;
            tile.phase = _Phase.landing;
          }
        case _Phase.landing:
          final room = tile.landMs - tile.phaseMs;
          if (room > left) {
            tile.phaseMs += left;
            left = 0;
          } else {
            left -= room;
            tile.phaseMs = 0;
            _endFlap(index, tile);
          }
      }
    }
  }

  /// Settles one tile. The callback waits for every tile, and runs on the
  /// next tick so it never fires during a build.
  void _settle(int index) {
    if (_pending.remove(index) && _pending.isEmpty) {
      _settledQueued = true;
      _ensureTicking();
    }
  }

  void _flipped() {
    final now = _clock.elapsedMilliseconds;
    if (now - _lastSoundMs < _soundGapMs) return;
    _lastSoundMs = now;
    beuiPlaySound(context, BeuiSounds.tick, enabled: widget.sound, volume: 0.5);
  }

  void _ensureTicking() {
    if (_ticker.isActive) return;
    _last = Duration.zero;
    _ticker.start();
  }

  void _onTick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1000;
    _last = elapsed;
    var anyRunning = false;
    for (var i = 0; i < _tiles.length; i++) {
      final tile = _tiles[i];
      if (!tile.running) continue;
      _advance(i, tile, dt);
      anyRunning = anyRunning || tile.running;
    }
    _repaint.value++;
    if (_settledQueued) {
      _settledQueued = false;
      setState(() => _spoken = widget.value);
      // The callback may unmount this widget, so check before going on.
      widget.onSettled?.call();
      if (!mounted) return;
    }
    if (!anyRunning) _ticker.stop();
  }

  double _ms(Duration duration) => duration.inMicroseconds / 1000;

  TextPainter _glyph(String letter, TextStyle style) {
    if (_glyphStyle != style) {
      for (final painter in _glyphs.values) {
        painter.dispose();
      }
      _glyphs.clear();
      _glyphStyle = style;
    }
    return _glyphs.putIfAbsent(letter, () {
      final painter = TextPainter(
        text: TextSpan(text: letter, style: style),
        textDirection: TextDirection.ltr,
        textScaler: TextScaler.noScaling,
      )..layout();
      return painter;
    });
  }

  @override
  void dispose() {
    _ticker.dispose();
    _repaint.dispose();
    for (final painter in _glyphs.values) {
      painter.dispose();
    }
    _glyphs.clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final ambient = DefaultTextStyle.of(context).style;
    final fontSize = widget.style?.fontSize ?? ambient.fontSize ?? 14;
    final em = MediaQuery.textScalerOf(context).scale(fontSize);
    final style = ambient
        .merge(
          TextStyle(
            fontFamily: const BeuiTextTheme().monoFamily,
            fontFamilyFallback: const BeuiTextTheme().monoFamilyFallback,
            fontWeight: FontWeight.w600,
            height: 1,
            color: colors.foreground,
          ),
        )
        .merge(widget.style)
        .copyWith(fontSize: em);
    final count = _tiles.length;
    final width = count == 0
        ? 0.0
        : count * _tileWidthEm * em + (count - 1) * _gapEm * em;
    final height = _tileHeightEm * em;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final tileRadius = _radiusEm * em;
    return Semantics(
      container: true,
      label: widget.value,
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          children: [
            ExcludeSemantics(
              child: CustomPaint(
                size: Size(width, height),
                painter: _FlapPainter(
                  tiles: _tiles,
                  em: em,
                  rtl: rtl,
                  glyph: (letter) => _glyph(letter, style),
                  tile: widget.tileColor ?? colors.muted,
                  rule: colors.background.withValues(alpha: 0.7),
                  radius: tileRadius,
                  repaint: _repaint,
                ),
              ),
            ),
            BeuiAnnouncer(_spoken),
          ],
        ),
      ),
    );
  }
}

/// Paints every tile from its state. The math follows the source's
/// Web-Animations keyframes: the top flap falls toward the viewer on
/// [beuiEaseIn], and the bottom flap swings in on [_swing] and lands.
class _FlapPainter extends CustomPainter {
  _FlapPainter({
    required this.tiles,
    required this.em,
    required this.rtl,
    required this.glyph,
    required this.tile,
    required this.rule,
    required this.radius,
    required this.repaint,
  }) : super(repaint: repaint);

  final List<_Tile> tiles;
  final double em;
  final bool rtl;
  final TextPainter Function(String letter) glyph;
  final Color tile;
  final Color rule;
  final double radius;
  final Listenable repaint;

  @override
  void paint(Canvas canvas, Size size) {
    final pitch = (_tileWidthEm + _gapEm) * em;
    final height = _tileHeightEm * em;
    final halfW = _tileWidthEm * em / 2;
    final halfH = height / 2;
    final tileFill = Paint()..color = tile;
    for (var i = 0; i < tiles.length; i++) {
      final t = tiles[i];
      final column = rtl ? tiles.length - 1 - i : i;
      canvas.save();
      // Tile space: the origin is the tile's centre, which is also the
      // perspective origin.
      canvas.translate(column * pitch + halfW, halfH);
      final tileRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(-halfW, -halfH, halfW * 2, height),
        Radius.circular(radius),
      );
      canvas.drawRRect(tileRect, tileFill);
      // Every flap and half is cut to the tile's rounded outline.
      canvas.clipRRect(tileRect);

      final flipping = t.flipping;
      final falling = t.phase == _Phase.falling;
      final fallT = t.fallMs <= 0
          ? 1.0
          : (t.phaseMs / t.fallMs).clamp(0.0, 1.0);
      final landT = t.landMs <= 0
          ? 1.0
          : (t.phaseMs / t.landMs).clamp(0.0, 1.0);

      // The static halves: the new letter on top, the old one underneath
      // during a flip, and the shade that falls over each as the flap turns.
      final topLetter = flipping ? t.to : t.shown;
      final bottomLetter = flipping ? t.from : t.shown;
      final topShade = !flipping
          ? 0.0
          : falling
          ? microKeyframe(fallT, const [0.3, 0], curves: const [beuiEaseIn])
          : 0.0;
      final bottomShade = !flipping
          ? 0.0
          : falling
          ? microKeyframe(fallT, const [0, 0.25], curves: const [beuiEaseIn])
          : 0.25;
      _half(
        canvas,
        topLetter,
        upper: true,
        shade: topShade,
        halfW: halfW,
        halfH: halfH,
      );
      _half(
        canvas,
        bottomLetter,
        upper: false,
        shade: bottomShade,
        halfW: halfW,
        halfH: halfH,
      );

      if (flipping) {
        // The falling flap: the top half of the old letter.
        final fallAngle = falling
            ? microKeyframe(fallT, const [0, -90], curves: const [beuiEaseIn])
            : -90.0;
        final fallShade = falling
            ? microKeyframe(fallT, const [0, 0.4], curves: const [beuiEaseIn])
            : 0.4;
        if (fallAngle > -90) {
          _flap(
            canvas,
            t.from,
            upper: true,
            angle: fallAngle,
            shade: fallShade,
            halfW: halfW,
            halfH: halfH,
            height: height,
          );
        }
        // The landing flap: the bottom half of the new letter, swinging down.
        if (!falling) {
          final landAngle = t.last
              ? microKeyframe(
                  landT,
                  const [90, 0, _bounceDeg, 0],
                  times: const [0, 0.55, 0.75, 1],
                  curves: const [_swing, beuiEaseOut, beuiEaseIn],
                )
              : microKeyframe(landT, const [90, 0], curves: const [_swing]);
          final landShade = t.last
              ? microKeyframe(
                  landT,
                  const [0.4, 0, 0.08, 0],
                  times: const [0, 0.55, 0.75, 1],
                  curves: const [_swing, Curves.linear, Curves.linear],
                )
              : microKeyframe(landT, const [0.4, 0], curves: const [_swing]);
          if (landAngle < 90) {
            _flap(
              canvas,
              t.to,
              upper: false,
              angle: landAngle,
              shade: landShade,
              halfW: halfW,
              halfH: halfH,
              height: height,
            );
          }
        }
      }

      // The gap between the two halves of the drum.
      canvas.drawRect(
        Rect.fromLTWH(-halfW, -_ruleEm * em / 2, halfW * 2, _ruleEm * em),
        Paint()..color = rule,
      );
      canvas.restore();
    }
  }

  void _half(
    Canvas canvas,
    String letter, {
    required bool upper,
    required double shade,
    required double halfW,
    required double halfH,
  }) {
    canvas.save();
    canvas.clipRect(
      upper
          ? Rect.fromLTRB(-halfW, -halfH, halfW, 0)
          : Rect.fromLTRB(-halfW, 0, halfW, halfH),
    );
    _letter(canvas, letter);
    if (shade > 0) {
      canvas.drawRect(
        Rect.fromLTRB(-halfW, -halfH, halfW, halfH),
        Paint()..color = Color.fromRGBO(0, 0, 0, shade),
      );
    }
    canvas.restore();
  }

  /// One flap, turned about the tile's centre line by [angle] degrees, the way
  /// CSS `rotateX` with perspective does. Its own half is clipped in its plane.
  void _flap(
    Canvas canvas,
    String letter, {
    required bool upper,
    required double angle,
    required double shade,
    required double halfW,
    required double halfH,
    required double height,
  }) {
    final radians = angle * math.pi / 180;
    final cosA = math.cos(radians);
    final sinA = math.sin(radians);
    final d = _perspectiveEm * em;
    // Homogeneous map of the flap plane onto the screen: x' = d x, y' = d cos
    // y, w = d - sin y (the perspective divide happens in the canvas).
    final matrix = Matrix4.identity()
      ..setEntry(0, 0, d)
      ..setEntry(1, 1, d * cosA)
      ..setEntry(3, 1, -sinA)
      ..setEntry(3, 3, d);
    canvas.save();
    canvas.transform(matrix.storage);
    canvas.clipRect(
      upper
          ? Rect.fromLTRB(-halfW, -halfH, halfW, 0)
          : Rect.fromLTRB(-halfW, 0, halfW, halfH),
    );
    canvas.drawRect(
      Rect.fromLTWH(-halfW, -halfH, halfW * 2, height),
      Paint()..color = tile,
    );
    _letter(canvas, letter);
    if (shade > 0) {
      canvas.drawRect(
        Rect.fromLTRB(-halfW, -halfH, halfW, halfH),
        Paint()..color = Color.fromRGBO(0, 0, 0, shade),
      );
    }
    canvas.restore();
  }

  /// A letter centred on the tile. Each half clips the same full-height glyph.
  void _letter(Canvas canvas, String letter) {
    final painter = glyph(letter);
    painter.paint(canvas, Offset(-painter.width / 2, -painter.height / 2));
  }

  @override
  bool shouldRepaint(covariant _FlapPainter oldDelegate) => true;
}
