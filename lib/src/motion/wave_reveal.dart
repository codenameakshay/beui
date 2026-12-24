/// A wave carries the next screen in over the first one, from where the button
/// was pressed.
///
/// Port of `components/motion/wave-reveal.tsx`. Its SVG filters and masked CSS
/// gradients are two fragment shaders here: `beui_wave_lens.frag` bends and
/// blurs the screens under the front, and `beui_wave_color.frag` paints the
/// colour. Where a shader cannot load, the wave still plays with a plain band.
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../tokens/motion.dart';
import '_engine.dart';

/// The shape of the wave front.
enum BeuiWaveRevealType {
  /// A wide arc that travels up or down.
  vertical,

  /// A tall arc that travels sideways.
  horizontal,

  /// A ring that grows from the centre.
  center,
}

/// Default colours of the wave and the glow it leaves on the edges.
const List<Color> beuiWaveRevealColors = [
  Color(0xFFFFC915),
  Color(0xFF7EC4FF),
  Color(0xFFEB64A0),
  Color(0xFFFFB07A),
  Color(0xFF7FD9EE),
];

// Anticipation: the screen pulls toward the source and gathers light there.
const double _gatherS = 0.42;
// How long the edge glow stays after the front has left.
const double _lingerS = 0.9;
const double _reducedS = 0.2;
// How far the screen pulls in toward the source while it gathers.
const double _pull = 0.962;
const _pullMotion = CurvedMotion(Duration(milliseconds: 420), beuiEaseOut);
// Width of the soft seam between the two screens, in px.
const double _seam = 24;
// Colour reaching ahead of the front, and trailing behind it, in px.
const double _lead = 110;
const double _tail = 280;
// Extra travel past the farthest corner so the colour fully leaves.
const double _overshoot = 140;
// How much wider (vertical) or taller (horizontal) the arc is than it is deep.
const double _arc = 1.45;
// Backdrop blur under the front, in CSS px.
const double _blur = 8;
const int _dots = 26;
const int _sparks = 44;
const double _sparkLifeS = 0.9;
// The most colours the shader takes.
const int _maxColors = 8;

// The front leaves briskly and eases as it reaches the far edge, like a wave
// spreading from a touch.
const Cubic _waveEase = Cubic(0.3, 0.1, 0.3, 1);

double _clamp01(double v) => v.clamp(0.0, 1.0);

double _smooth(double edge0, double edge1, double value) {
  final x = _clamp01((value - edge0) / (edge1 - edge0));
  return x * x * (3 - 2 * x);
}

/// The two programs, loaded once for the whole app.
abstract final class _Shaders {
  static ui.FragmentProgram? lens;
  static ui.FragmentProgram? color;
  static Future<void>? _loading;

  static Future<void> load() => _loading ??= _loadAll();

  static Future<void> _loadAll() async {
    try {
      lens = await _program('shaders/beui_wave_lens.frag');
      color = await _program('shaders/beui_wave_color.frag');
    } catch (_) {
      // No shaders on this renderer: the plain band plays instead.
      lens = null;
      color = null;
    }
  }

  static Future<ui.FragmentProgram> _program(String path) async {
    try {
      return await ui.FragmentProgram.fromAsset('packages/beui/$path');
    } catch (_) {
      return ui.FragmentProgram.fromAsset(path);
    }
  }
}

/// Shows [child] until [revealed] turns true, then carries
/// [revealedContent] in on a wave. Turning [revealed] back plays the wave
/// toward the first screen.
///
/// The wave leaves from [sourceKey] if given, else from the last press inside,
/// else from the bottom edge (vertical), the left edge (horizontal) or the
/// centre (center). Reduced motion keeps a short crossfade.
///
/// ```dart
/// BeuiWaveReveal(
///   revealed: sent,
///   revealedContent: const Text('Invite sent'),
///   child: FilledButton(onPressed: () => setState(() => sent = true), child: const Text('Send')),
/// )
/// ```
class BeuiWaveReveal extends StatefulWidget {
  /// Creates a wave between [child] and [revealedContent].
  const BeuiWaveReveal({
    required this.child,
    required this.revealedContent,
    required this.revealed,
    this.type = BeuiWaveRevealType.vertical,
    this.sourceKey,
    this.duration = const Duration(milliseconds: 1600),
    this.colors = beuiWaveRevealColors,
    this.distortion = 26,
    this.borderRadius = 0,
    this.onRevealComplete,
    super.key,
  });

  /// The first screen, shown while [revealed] is false.
  final Widget child;

  /// The screen the wave carries in when [revealed] turns true.
  final Widget revealedContent;

  /// Which screen shows. Flip it to play the wave.
  final bool revealed;

  /// The shape of the wave front.
  final BeuiWaveRevealType type;

  /// The element the wave leaves from, such as the confirm button.
  final GlobalKey? sourceKey;

  /// The time the wave takes to cross the screen. A short gather before it and
  /// the glow after it add about 1.3 seconds.
  final Duration duration;

  /// The colours of the wave and of the glow it leaves on the edges, up to
  /// eight.
  final List<Color> colors;

  /// How far the wave swells the screen under it, in logical pixels. 0 turns the
  /// swell off.
  final double distortion;

  /// The corner radius of the card. The wave is clipped to it, and the glow it
  /// leaves follows it.
  final double borderRadius;

  /// Called when a wave finishes, with the [revealed] value it carried in.
  final ValueChanged<bool>? onRevealComplete;

  @override
  State<BeuiWaveReveal> createState() => _BeuiWaveRevealState();
}

class _BeuiWaveRevealState extends State<BeuiWaveReveal>
    with TickerProviderStateMixin {
  final GlobalKey _stageKey = GlobalKey();
  final FocusScopeNode _firstScope = FocusScopeNode(debugLabel: 'wave first');
  final FocusScopeNode _secondScope = FocusScopeNode(debugLabel: 'wave second');
  final SnapshotController _snapshot = SnapshotController();
  late final Ticker _ticker;
  late final SingleMotionController _scale;

  /// The wave in progress, as the painters read it.
  final _Wave _wave = _Wave();
  bool _reduce = false;
  Duration? _startedAt;

  // Counts runs, so the end of an older pull never touches a newer one.
  int _run = 0;

  Offset? _pressAt;
  final Stopwatch _sincePress = clock.stopwatch();

  @override
  void initState() {
    super.initState();
    _wave.target = widget.revealed;
    _ticker = createTicker(_onTick);
    _scale = SingleMotionController(
      motion: _pullMotion,
      vsync: this,
      initialValue: 1,
    );
    _Shaders.load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void didUpdateWidget(covariant BeuiWaveReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.revealed != oldWidget.revealed) _start(widget.revealed);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _scale.dispose();
    _snapshot.dispose();
    _wave.dispose();
    _firstScope.dispose();
    _secondScope.dispose();
    super.dispose();
  }

  void _start(bool target) {
    _run++;
    // A wave can start while another runs (a flip back). It starts over.
    _ticker.stop();
    _wave.target = target;
    final stage = _stageKey.currentContext?.findRenderObject() as RenderBox?;
    if (stage == null || !stage.hasSize) return;
    final size = stage.size;

    final type = widget.type;
    var origin = Offset(
      type == BeuiWaveRevealType.horizontal ? 0 : size.width / 2,
      type == BeuiWaveRevealType.vertical ? size.height : size.height / 2,
    );
    if (type != BeuiWaveRevealType.center) {
      final source = widget.sourceKey?.currentContext?.findRenderObject();
      final press = _pressAt;
      if (source is RenderBox && source.hasSize) {
        origin = stage.globalToLocal(
          source.localToGlobal(source.size.center(Offset.zero)),
        );
      } else if (press != null && _sincePress.elapsedMilliseconds < 1500) {
        origin = stage.globalToLocal(press);
      }
    }
    _pressAt = null;

    final arc = Offset(
      type == BeuiWaveRevealType.vertical ? _arc : 1,
      type == BeuiWaveRevealType.horizontal ? _arc : 1,
    );
    var far = 0.0;
    for (final corner in [
      Offset.zero,
      Offset(size.width, 0),
      Offset(0, size.height),
      Offset(size.width, size.height),
    ]) {
      final d = corner - origin;
      far = math.max(far, Offset(d.dx / arc.dx, d.dy / arc.dy).distance);
    }

    // Focus goes along when it was on the screen that leaves.
    if ((target ? _firstScope : _secondScope).hasFocus) _moveFocus(target);

    _startedAt = null;
    _wave.begin(
      type: type,
      size: size,
      origin: origin,
      arc: arc,
      reach: far + _overshoot,
      travel: math.max(0.001, widget.duration.inMicroseconds / 1e6),
      colors: widget.colors.isEmpty
          ? beuiWaveRevealColors
          : widget.colors.take(_maxColors).toList(),
      distortion: widget.distortion,
      corner: widget.borderRadius,
      reduce: _reduce,
    );
    _snapshot.allowSnapshotting = !_reduce && _Shaders.lens != null;
    if (_reduce) {
      _scale.value = 1;
    } else {
      final run = _run;
      _scale.motion = _pullMotion;
      _scale.value = 1;
      _scale.animateTo(_pull).whenComplete(() {
        if (!mounted || run != _run) return;
        _scale.motion = beuiSpringPress;
        _scale.animateTo(1).ignore();
      }).ignore();
    }
    _ticker.start();
  }

  /// Focuses the first control of the screen the wave carries in, once it can
  /// take focus.
  void _moveFocus(bool target) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _wave.target != target) return;
      final scope = target ? _secondScope : _firstScope;
      scope.traversalDescendants
          .firstWhere(
            (node) => node.canRequestFocus && !node.skipTraversal,
            orElse: () => scope,
          )
          .requestFocus();
    });
  }

  void _onTick(Duration elapsed) {
    final started = _startedAt ??= elapsed;
    final clock = (elapsed - started).inMicroseconds / 1e6;
    if (clock >= _wave.length) {
      _ticker.stop();
      _snapshot.allowSnapshotting = false;
      _wave.end();
      widget.onRevealComplete?.call(_wave.target);
      return;
    }
    // The masks move every frame, so the picture under the lens is stale.
    if (_snapshot.allowSnapshotting) _snapshot.clear();
    _wave.advance(clock);
  }

  @override
  Widget build(BuildContext context) {
    // One fixed tree for the life of the widget: both screens and the colour
    // stay mounted in place. A frame of the wave only repaints.
    final screens = SnapshotWidget(
      controller: _snapshot,
      mode: SnapshotMode.permissive,
      painter: _wave.lens,
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          _screen(false, _firstScope, widget.child),
          _screen(true, _secondScope, widget.revealedContent),
        ],
      ),
    );
    return Listener(
      onPointerDown: (event) {
        _pressAt = event.position;
        _sincePress
          ..reset()
          ..start();
      },
      child: AnimatedBuilder(
        animation: _scale,
        // The whole card, colour included, pulls in and springs back.
        builder: (context, child) {
          final size = _wave.size;
          return Transform.scale(
            scale: _scale.value,
            alignment: size.isEmpty
                ? Alignment.center
                : Alignment(
                    _wave.origin.dx / size.width * 2 - 1,
                    _wave.origin.dy / size.height * 2 - 1,
                  ),
            child: child,
          );
        },
        child: ClipRRect(
          borderRadius: BorderRadius.circular(widget.borderRadius),
          child: Stack(
            key: _stageKey,
            fit: StackFit.passthrough,
            children: [
              screens,
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(painter: _WavePainter(_wave)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// One screen. The one the wave leaves behind takes no taps, focus or
  /// semantics from the moment the wave starts, as the source's `inert` does.
  Widget _screen(bool second, FocusScopeNode scope, Widget content) {
    final target = widget.revealed == second;
    return ExcludeSemantics(
      excluding: !target,
      child: IgnorePointer(
        ignoring: !target,
        child: ExcludeFocus(
          excluding: !target,
          child: _ScreenMask(
            wave: _wave,
            second: second,
            child: FocusScope(node: scope, child: content),
          ),
        ),
      ),
    );
  }
}

/// One run of the wave: its geometry, its clock and everything read off it. It
/// notifies once per frame, and the painters listen.
class _Wave extends ChangeNotifier {
  _Wave() {
    lens = _LensPainter(this);
  }

  late final _LensPainter lens;

  /// The screen that shows, or that the wave is carrying in.
  bool target = false;
  bool running = false;
  bool reduce = false;
  BeuiWaveRevealType type = BeuiWaveRevealType.vertical;
  Size size = Size.zero;
  Offset origin = Offset.zero;
  Offset arc = const Offset(1, 1);
  double reach = 1;
  double travel = 1;
  double distortion = 0;
  double corner = 0;
  List<Color> colors = beuiWaveRevealColors;
  List<_Dot> dots = const [];
  List<_Spark> sparks = const [];

  /// Seconds since the run began: gather, then travel, then linger.
  double clock = 0;

  double get length => reduce ? _reducedS : _gatherS + travel + _lingerS;
  double get progress => _clamp01((clock - _gatherS) / travel);
  double get radius => math.max(0.5, _waveEase.transform(progress) * reach);
  double get _released => _smooth(_gatherS, _gatherS + 0.14, clock);
  double get band => _released * (1 - _smooth(0.62, 1, progress));

  /// The core only lights once the front has room, so the first frames are not a
  /// white disc.
  double get core => band * _smooth(24, 110, radius);
  double get energy => _released * (1 - _smooth(0.45, 1, progress));
  double get rim =>
      _released * (1 - _smooth(0, _lingerS, clock - _gatherS - travel));
  double get gather =>
      0.55 *
      _smooth(0, _gatherS, clock) *
      (1 - _smooth(_gatherS, _gatherS + 0.3, clock));

  void begin({
    required BeuiWaveRevealType type,
    required Size size,
    required Offset origin,
    required Offset arc,
    required double reach,
    required double travel,
    required List<Color> colors,
    required double distortion,
    required double corner,
    required bool reduce,
  }) {
    this.type = type;
    this.size = size;
    this.origin = origin;
    this.arc = arc;
    this.reach = reach;
    this.travel = travel;
    this.colors = colors;
    this.distortion = distortion;
    this.corner = corner;
    this.reduce = reduce;
    // Decoration only, so a fixed seed is fine and keeps pictures repeatable.
    final random = math.Random(7);
    dots = [
      for (var i = 0; i < _dots; i++)
        _Dot(
          angle: i / _dots * math.pi * 2 + random.nextDouble() * 0.4,
          reach: 46 + random.nextDouble() * 90,
          delay: random.nextDouble() * _gatherS * 0.45,
          size: 1 + random.nextDouble(),
          color: colors[i % colors.length],
        ),
    ];
    sparks = [
      for (var i = 0; i < _sparks; i++)
        _Spark(
          at: _gatherS + random.nextDouble() * travel * 0.7,
          angle: random.nextDouble() * math.pi * 2,
          drift: 14 + random.nextDouble() * 30,
          size: 0.7 + random.nextDouble() * 1.1,
          color: i % 3 == 0
              ? const Color(0xFFFFFFFF)
              : colors[i % colors.length],
        ),
    ];
    clock = 0;
    running = true;
    notifyListeners();
  }

  void advance(double seconds) {
    clock = seconds;
    notifyListeners();
  }

  void end() {
    running = false;
    notifyListeners();
  }

  @override
  void dispose() {
    lens.dispose();
    super.dispose();
  }
}

class _Dot {
  const _Dot({
    required this.angle,
    required this.reach,
    required this.delay,
    required this.size,
    required this.color,
  });

  final double angle;
  final double reach;
  final double delay;
  final double size;
  final Color color;
}

class _Spark {
  const _Spark({
    required this.at,
    required this.angle,
    required this.drift,
    required this.size,
    required this.color,
  });

  final double at;
  final double angle;
  final double drift;
  final double size;
  final Color color;
}

/// Shows a screen through the part of the wave's ellipse that belongs to it:
/// inside the front for the one coming in, outside for the one leaving. At rest
/// it draws one screen plainly and the other not at all.
class _ScreenMask extends SingleChildRenderObjectWidget {
  const _ScreenMask({
    required this.wave,
    required this.second,
    required super.child,
  });

  final _Wave wave;
  final bool second;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderScreenMask(wave, second);
}

class _RenderScreenMask extends RenderProxyBox {
  _RenderScreenMask(this._wave, this._second);

  final _Wave _wave;
  final bool _second;
  bool _wasRunning = false;

  @override
  bool get alwaysNeedsCompositing => child != null && _wave.running;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _wave.addListener(_onWave);
  }

  @override
  void detach() {
    _wave.removeListener(_onWave);
    super.detach();
  }

  void _onWave() {
    if (_wave.running != _wasRunning) {
      _wasRunning = _wave.running;
      markNeedsCompositingBitsUpdate();
    }
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final incoming = _wave.target == _second;
    if (!_wave.running) {
      layer = null;
      if (incoming) super.paint(context, offset);
      return;
    }
    if (_wave.reduce) {
      final fade = _clamp01(_wave.clock / _reducedS);
      final old = layer;
      layer = context.pushOpacity(
        offset,
        ((incoming ? fade : 1 - fade) * 255).round(),
        super.paint,
        oldLayer: old is OpacityLayer ? old : null,
      );
      return;
    }
    final radius = _wave.radius;
    final rx = radius * _wave.arc.dx;
    final ry = radius * _wave.arc.dy;
    final matrix = Matrix4.identity()
      ..translateByDouble(_wave.origin.dx, _wave.origin.dy, 0, 1)
      ..scaleByDouble(rx, ry, 1, 1);
    const shown = Color(0xFF000000);
    const hidden = Color(0x00000000);
    final old = layer;
    final mask = old is ShaderMaskLayer ? old : ShaderMaskLayer();
    mask
      ..shader = ui.Gradient.radial(
        Offset.zero,
        1,
        incoming ? const [shown, hidden] : const [hidden, shown],
        // The seam is measured along the wave's wide axis.
        [math.max(0, 1 - _seam / math.max(_seam, rx)), 1],
        ui.TileMode.clamp,
        matrix.storage,
      )
      ..maskRect = offset & size
      ..blendMode = BlendMode.dstIn;
    layer = mask;
    context.pushLayer(mask, super.paint, offset);
  }
}

/// Draws the two screens through the lens shader.
class _LensPainter extends SnapshotPainter {
  _LensPainter(this._wave);

  final _Wave _wave;
  ui.FragmentShader? _shader;

  @override
  void paint(
    PaintingContext context,
    Offset offset,
    Size size,
    PaintingContextCallback painter,
  ) => painter(context, offset);

  @override
  void paintSnapshot(
    PaintingContext context,
    Offset offset,
    Size size,
    ui.Image image,
    Size sourceSize,
    double pixelRatio,
  ) {
    final shader = _shader ??= _Shaders.lens!.fragmentShader();
    var i = 0;
    for (final value in [
      size.width,
      size.height,
      _wave.origin.dx,
      _wave.origin.dy,
      _wave.arc.dx,
      _wave.arc.dy,
      _wave.radius,
      _wave.energy * _wave.distortion,
      _wave.band,
      beuiBlurSigma(_blur),
    ]) {
      shader.setFloat(i++, value);
    }
    shader.setImageSampler(0, image);
    context.canvas
      ..save()
      ..translate(offset.dx, offset.dy)
      ..drawRect(Offset.zero & size, Paint()..shader = shader)
      ..restore();
  }

  @override
  bool shouldRepaint(covariant _LensPainter oldDelegate) => false;

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }
}

/// The wave's colour, its glow on the edges, the light gathering at the source,
/// and the sparks.
class _WavePainter extends CustomPainter {
  _WavePainter(this.wave) : super(repaint: wave);

  final _Wave wave;

  @override
  void paint(Canvas canvas, Size size) {
    if (!wave.running || wave.reduce) return;
    final program = _Shaders.color;
    if (program == null) {
      _plainBand(canvas, size);
    } else {
      _color(canvas, size, program);
    }
    _gather(canvas);
    _sparksAndDots(canvas);
  }

  void _color(Canvas canvas, Size size, ui.FragmentProgram program) {
    if (wave.band <= 0 && wave.rim <= 0) return;
    final shader = program.fragmentShader();
    final colors = wave.colors;
    var i = 0;
    for (final value in [
      size.width,
      size.height,
      wave.origin.dx,
      wave.origin.dy,
      wave.arc.dx,
      wave.arc.dy,
      wave.radius,
      wave.clock,
      switch (wave.type) {
        BeuiWaveRevealType.vertical => 0.0,
        BeuiWaveRevealType.horizontal => 1.0,
        BeuiWaveRevealType.center => 2.0,
      },
      wave.band,
      wave.core,
      wave.rim,
      wave.corner,
      colors.length.toDouble(),
      for (var c = 0; c < _maxColors; c++) ...[
        colors[c % colors.length].r,
        colors[c % colors.length].g,
        colors[c % colors.length].b,
      ],
    ]) {
      shader.setFloat(i++, value);
    }
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
    shader.dispose();
  }

  /// The band without shaders: the palette across the card, strongest at the
  /// front.
  void _plainBand(Canvas canvas, Size size) {
    if (wave.band <= 0) return;
    final rect = Offset.zero & size;
    final outer = wave.radius + _lead;
    canvas
      ..saveLayer(rect, Paint())
      ..drawRect(
        rect,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset.zero,
            wave.type == BeuiWaveRevealType.horizontal
                ? Offset(0, size.height)
                : Offset(size.width, 0),
            [...wave.colors, wave.colors.first],
            [
              for (var i = 0; i <= wave.colors.length; i++)
                i / wave.colors.length,
            ],
          ),
      )
      ..drawRect(
        rect,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = ui.Gradient.radial(
            Offset.zero,
            outer,
            [
              for (final alpha in const [0.0, 0.45, 0.97, 0.0])
                Color.fromRGBO(0, 0, 0, alpha * wave.band),
            ],
            [
              for (final at in const [-_tail, -_tail * 0.42, 0.0, _lead])
                _clamp01((wave.radius + at) / outer),
            ],
            ui.TileMode.clamp,
            (Matrix4.identity()
                  ..translateByDouble(wave.origin.dx, wave.origin.dy, 0, 1)
                  ..scaleByDouble(wave.arc.dx, wave.arc.dy, 1, 1))
                .storage,
          ),
      )
      ..restore();
  }

  /// Light gathering at the source before the wave leaves: a 112px disc under a
  /// 10px blur.
  void _gather(Canvas canvas) {
    final alpha = wave.gather;
    if (alpha <= 0) return;
    final scale = 0.55 + 0.45 * _smooth(0, _gatherS, wave.clock);
    final radius = 56 * scale;
    final colors = wave.colors;
    final sigma = beuiBlurSigma(10) * scale;
    canvas
      ..saveLayer(
        Rect.fromCircle(center: wave.origin, radius: radius + sigma * 3),
        Paint()
          ..imageFilter = ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
      )
      ..drawCircle(
        wave.origin,
        radius,
        Paint()
          ..shader = ui.Gradient.radial(
            wave.origin,
            // CSS sizes the gradient to the farthest corner of the disc's box.
            radius * math.sqrt2,
            [
              Color.fromRGBO(255, 255, 255, 0.9 * alpha),
              colors.first.withValues(alpha: alpha),
              colors[2 % colors.length].withValues(alpha: alpha),
              colors[2 % colors.length].withValues(alpha: 0),
            ],
            const [0, 0.22, 0.42, 0.7],
          ),
      )
      ..restore();
  }

  void _sparksAndDots(Canvas canvas) {
    final t = wave.clock;
    Offset at(double angle, double distance) =>
        wave.origin +
        Offset(
          math.cos(angle) * distance * wave.arc.dx,
          math.sin(angle) * distance * wave.arc.dy,
        );
    // Each spark leaves the crest where it is at its birth, drifts a little
    // further out and fades.
    for (final spark in wave.sparks) {
      final age = t - spark.at;
      if (age <= 0 || age >= _sparkLifeS) continue;
      final life = age / _sparkLifeS;
      final born =
          _waveEase.transform(_clamp01((spark.at - _gatherS) / wave.travel)) *
          wave.reach;
      canvas.drawCircle(
        at(spark.angle, born + spark.drift * (1 - math.exp(-age * 3))),
        spark.size * (1 - life * 0.5),
        Paint()
          ..color = spark.color.withValues(
            alpha: math.sin(math.pi * life) * .9,
          ),
      );
    }
    if (t > _gatherS + 0.1) return;
    for (final dot in wave.dots) {
      final k = _clamp01((t - dot.delay) / (_gatherS - dot.delay));
      if (k <= 0) continue;
      canvas.drawCircle(
        at(dot.angle, dot.reach * math.pow(1 - k, 3)),
        dot.size,
        Paint()
          ..color = dot.color.withValues(
            alpha:
                math.sin(math.pi * k) *
                (1 - _smooth(_gatherS, _gatherS + 0.1, t)),
          ),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WavePainter oldDelegate) =>
      oldDelegate.wave != wave;
}
