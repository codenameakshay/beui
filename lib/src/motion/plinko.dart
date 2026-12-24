import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../locale/beui_locale.dart';
import '../sound/sound_provider.dart';
import '../sound/sounds.dart';
import '../theme/beui_colors.dart';
import '../tokens/icons.dart';
import '../tokens/motion.dart';
import '_announcer.dart';
import '_engine.dart' show NoMotion;
import 'action_swap.dart' show BeuiActionSwapIcon, BeuiActionSwapVariant;
import 'button/base.dart';
import 'plinko_model.dart'
    show PlinkoRenderedHitTracker, PlinkoTrajectory, generatePlinkoSlots;
import 'tooltip.dart';
import '_random.dart';

/// Slot values accepted by [BeuiPlinko]. Use numbers for payouts or strings for
/// custom labels. Other object types are intentionally unsupported.
typedef BeuiPlinkoValue = Object;

/// English defaults for Plinko. Override per instance with `labels`.
const BeuiMessages beuiPlinkoMessages = {
  'board': 'Plinko board',
  'drop': 'Drop ball',
  'pegFlash': 'Peg flash',
  'sound': 'Sound',
  'landed': 'Ball {ball} landed in slot {slot}: {value}',
};

/// Generates the symmetric geometric payouts for a Plinko board.
///
/// [rows] is clamped to at least one. [center] defaults to 1 and [edge] to
/// 100. Values from 1 (inclusive) to 10 (exclusive) round to whole numbers;
/// other values round to one significant digit.
List<num> beuiPlinkoSlots(int rows, {num center = 1, num edge = 100}) =>
    generatePlinkoSlots(rows, center: center, edge: edge);

/// A responsive Plinko board with source-shaped peg bounces and payouts.
///
/// [slots] overrides [rows]. It must contain at least two values to render;
/// otherwise the board is empty. Without custom [slots], [rows] is clamped to
/// at least one and payouts come from [beuiPlinkoSlots].
///
/// Drops can overlap up to [maxBalls]. [onLand] is called once for every ball
/// that lands. [pegFlash] and [sound] each support controlled and uncontrolled
/// ownership. With sound on, every peg clicks and a landing thuds, brighter
/// toward the edge slots.
///
/// One ticker drives every ball and flash. It runs only while something moves,
/// stops with the tree's [TickerMode], and the board repaints without
/// rebuilding its widgets.
class BeuiPlinko extends StatefulWidget {
  /// Creates a responsive board. The default board has 12 peg rows.
  const BeuiPlinko({
    this.rows = 12,
    this.slots,
    this.onLand,
    this.maxBalls = 12,
    this.dropLabel,
    this.pegFlash,
    this.defaultPegFlash = true,
    this.onPegFlashChange,
    this.pegFlashLabel,
    this.sound,
    this.defaultSound = false,
    this.onSoundChange,
    this.soundLabel,
    this.semanticLabel,
    this.labels,
    this.random,
    super.key,
  }) : assert(maxBalls >= 0);

  /// Peg rows when [slots] is omitted. Defaults to 12.
  final int rows;

  /// Left-to-right labels or payouts. The count determines rows as count - 1.
  final List<BeuiPlinkoValue>? slots;

  /// Called once with the slot index and value when a ball lands.
  final void Function(int slot, BeuiPlinkoValue value)? onLand;

  /// Maximum number of simultaneous flights. Defaults to 12.
  final int maxBalls;

  /// Drop-button label. Defaults to the translated "Drop ball".
  final String? dropLabel;

  /// Controlled peg-flash state. Null uses [defaultPegFlash].
  final bool? pegFlash;

  /// Initial peg-flash state when uncontrolled. Defaults to true.
  final bool defaultPegFlash;

  /// Called when peg-flash preference changes.
  final ValueChanged<bool>? onPegFlashChange;

  /// Tooltip and accessible name of the peg-flash control. Defaults to the
  /// translated "Peg flash" label.
  final String? pegFlashLabel;

  /// Controlled sound preference. Null uses [defaultSound].
  final bool? sound;

  /// Initial sound preference when uncontrolled. Defaults to false.
  final bool defaultSound;

  /// Called when the sound preference changes.
  final ValueChanged<bool>? onSoundChange;

  /// Tooltip and accessible name of the sound control. Defaults to the
  /// translated "Sound" label.
  final String? soundLabel;

  /// Accessible name of the board. Defaults to the translated "Plinko board"
  /// label.
  final String? semanticLabel;

  /// Overrides the built-in English text for this instance. Keys are the
  /// names in [beuiPlinkoMessages]; unset keys keep their default.
  final BeuiMessages? labels;

  /// Random source for each ball's path. Defaults to a fresh [math.Random];
  /// pass a seeded one for repeatable drops.
  final math.Random? random;

  @override
  State<BeuiPlinko> createState() => _BeuiPlinkoState();
}

const double _boardGap = 32;
const double _boardRow = 30;
const double _boardPegRadius = 3.5;
const double _boardBallRadius = 7;
const double _boardTop = 48;
const double _boardSlotHeight = 34;
// Seconds for a ball to scale in, then to fade out after it lands.
const double _enterSeconds = 0.15;
const double _exitSeconds = 0.12;
// Seconds a peg flash and a slot pulse take to run out.
const double _pulseSeconds = 0.3;

/// A ball in the air, then fading out once it has landed.
class _BallFlight {
  _BallFlight(this.trajectory)
    : hitTracker = PlinkoRenderedHitTracker(trajectory);

  final PlinkoTrajectory trajectory;
  final PlinkoRenderedHitTracker hitTracker;

  /// Seconds since the drop.
  double elapsed = 0;

  /// Seconds since the ball reached its slot; null while it is in the air.
  double? landedFor;

  bool get landed => landedFor != null;

  /// Fraction of the fall completed, from 0 to 1.
  double get progress =>
      (elapsed / trajectory.durationSeconds).clamp(0.0, 1.0).toDouble();
}

/// The repaint signal: the ticker beats it once per frame it is needed.
class _BoardFrames extends ChangeNotifier {
  void beat() => notifyListeners();
}

class _BeuiPlinkoState extends State<BeuiPlinko>
    with SingleTickerProviderStateMixin {
  late final math.Random _random;
  late final Ticker _ticker;
  final _BoardFrames _frames = _BoardFrames();
  final List<_BallFlight> _flights = [];
  // Seconds since each pulse began. A pulse is removed once it has run out.
  final Map<int, double> _slotPulses = {};
  final Map<String, double> _pegPulses = {};
  Duration _lastTick = Duration.zero;
  int _landingCount = 0;
  int? _lastSlot;
  String _announcement = '';
  late bool _internalPegFlash;
  late bool _internalSound;

  List<BeuiPlinkoValue> get _labels =>
      widget.slots ?? beuiPlinkoSlots(widget.rows);

  int get _rows => _labels.length - 1;

  int get _activeFlights => _flights.where((flight) => !flight.landed).length;

  bool get _flashOn => widget.pegFlash ?? _internalPegFlash;

  bool get _soundOn => widget.sound ?? _internalSound;

  BeuiTranslator get _t =>
      BeuiTranslator.of(context, 'plinko', beuiPlinkoMessages, widget.labels);

  bool _reducedMotion(BuildContext context) =>
      motionFor(context, beuiSpringLayout, isMovement: true) is NoMotion;

  /// Runs a consumer callback. A throw is reported and the board carries on.
  void _report(VoidCallback callback) {
    try {
      callback();
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'beui',
          context: ErrorDescription('while calling a Plinko callback'),
        ),
      );
    }
  }

  @override
  void initState() {
    super.initState();
    _random = widget.random ?? beuiRandom();
    _ticker = createTicker(_onTick);
    _internalPegFlash = widget.defaultPegFlash;
    _internalSound = widget.defaultSound;
  }

  @override
  void didUpdateWidget(covariant BeuiPlinko oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldRows =
        (oldWidget.slots?.length ?? beuiPlinkoSlots(oldWidget.rows).length) - 1;
    if (oldRows != _rows) {
      // Balls in flight aim at pegs that have moved: drop them all at once.
      _flights.clear();
      _slotPulses.clear();
      _pegPulses.clear();
      _stopTicker();
      _lastSlot = null;
      _announcement = '';
      _frames.beat();
    }
  }

  @override
  void dispose() {
    _stopTicker();
    _ticker.dispose();
    _frames.dispose();
    _flights.clear();
    _slotPulses.clear();
    _pegPulses.clear();
    super.dispose();
  }

  void _stopTicker() {
    if (_ticker.isActive) _ticker.stop();
  }

  void _startTicker() {
    if (_ticker.isActive) return;
    _lastTick = Duration.zero;
    _ticker.start();
  }

  /// One frame: advance every ball and pulse by the time since the last frame,
  /// land the balls that arrived, then repaint. Stops once nothing is moving.
  void _onTick(Duration now) {
    final dt =
        (now - _lastTick).inMicroseconds / Duration.microsecondsPerSecond;
    _lastTick = now;
    // Pulses age first: one started by this frame's hit or landing begins at
    // zero and runs from the next frame, so it reads 90ms after the turn.
    _slotPulses.updateAll((_, seconds) => seconds + dt);
    _slotPulses.removeWhere((_, seconds) => seconds >= _pulseSeconds);
    _pegPulses.updateAll((_, seconds) => seconds + dt);
    _pegPulses.removeWhere((_, seconds) => seconds >= _pulseSeconds);
    final arrived = <_BallFlight>[];
    for (final flight in _flights) {
      if (flight.landed) {
        flight.landedFor = flight.landedFor! + dt;
        continue;
      }
      flight.elapsed += dt;
      final y = flight.trajectory.positionAt(flight.progress).dy;
      final hitRow = flight.hitTracker.observe(y);
      if (hitRow != null) {
        if (_flashOn) _pulsePeg(flight.trajectory.pegIds[hitRow]);
        beuiPlaySound(context, BeuiSounds.tick, enabled: _soundOn);
      }
      if (flight.progress >= 1) arrived.add(flight);
    }
    for (final flight in arrived) {
      // A landing callback may unmount the board: stop at once.
      if (!mounted) return;
      flight
        ..elapsed = flight.trajectory.durationSeconds
        ..landedFor = 0;
      _land(flight.trajectory.slot);
    }
    _flights.removeWhere(
      (flight) => flight.landed && flight.landedFor! >= _exitSeconds,
    );
    _frames.beat();
    if (_flights.isEmpty && _slotPulses.isEmpty && _pegPulses.isEmpty) {
      _stopTicker();
    }
  }

  void _pulsePeg(String pegId) => _pegPulses[pegId] = 0;

  void _land(int slot) {
    final labels = _labels;
    if (slot < 0 || slot >= labels.length) return;
    final t = _t;
    _landingCount++;
    // Duller in the centre slot, brighter toward the rarer edges.
    beuiPlaySound(
      context,
      BeuiSounds.tick,
      enabled: _soundOn,
      pitch: 0.55 + 0.4 * ((slot - _rows / 2).abs() / (_rows / 2)),
    );
    _slotPulses[slot] = 0;
    setState(() {
      _lastSlot = slot;
      _announcement = t('landed', {
        'ball': _landingCount,
        'slot': slot + 1,
        'value': labels[slot],
      });
    });
    _report(() => widget.onLand?.call(slot, labels[slot]));
  }

  void _drop() {
    if (_activeFlights >= widget.maxBalls) return;
    final rows = _rows;
    final width = (rows + 2) * _boardGap;
    final trajectory = PlinkoTrajectory(
      rows: rows,
      width: width,
      nextRight: () => _random.nextBool(),
    );
    if (_reducedMotion(context)) {
      _land(trajectory.slot);
      // The slot's pulse is a fade, so it still plays, and needs frames to end.
      _startTicker();
      return;
    }
    setState(() => _flights.add(_BallFlight(trajectory)));
    _startTicker();
    _frames.beat();
  }

  void _togglePegFlash() {
    final next = !_flashOn;
    if (widget.pegFlash == null) setState(() => _internalPegFlash = next);
    _report(() => widget.onPegFlashChange?.call(next));
  }

  void _toggleSound() {
    final next = !_soundOn;
    if (widget.sound == null) setState(() => _internalSound = next);
    _report(() => widget.onSoundChange?.call(next));
  }

  @override
  Widget build(BuildContext context) {
    if (_labels.length < 2) return const SizedBox.shrink();
    final colors = BeuiColors.resolve(context);
    final reduce = _reducedMotion(context);
    final t = _t;
    final rows = _rows;
    final designWidth = (rows + 2) * _boardGap;
    final designHeight = _boardTop + rows * _boardRow + _boardSlotHeight;
    final board = LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : designWidth * 1.4;
        final width = math.min(maxWidth, designWidth * 1.4).toDouble();
        return Center(
          child: Semantics(
            container: true,
            label: widget.semanticLabel ?? t('board'),
            child: ExcludeSemantics(
              child: CustomPaint(
                size: Size(width, width * designHeight / designWidth),
                painter: _PlinkoPainter(
                  frames: _frames,
                  rows: rows,
                  width: designWidth,
                  labels: _labels,
                  colors: colors,
                  lastSlot: _lastSlot,
                  flights: _flights,
                  slotPulses: _slotPulses,
                  pegPulses: _pegPulses,
                  textDirection: Directionality.of(context),
                  inheritedTextStyle: DefaultTextStyle.of(context).style,
                ),
              ),
            ),
          ),
        );
      },
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        board,
        const SizedBox(height: 16),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            Semantics(
              container: true,
              button: true,
              enabled: _activeFlights < widget.maxBalls,
              label: widget.dropLabel ?? t('drop'),
              onTap: _drop,
              child: ExcludeSemantics(
                child: Opacity(
                  opacity: _activeFlights >= widget.maxBalls ? 0.5 : 1,
                  child: BeuiButton(
                    onPressed: _drop,
                    pressScale: 0.96,
                    child: Text(widget.dropLabel ?? t('drop')),
                  ),
                ),
              ),
            ),
            if (!reduce)
              _PlinkoToggle(
                on: _flashOn,
                label: widget.pegFlashLabel ?? t('pegFlash'),
                onIcon: LucideIcons.zap,
                offIcon: LucideIcons.zap_off,
                onToggle: _togglePegFlash,
              ),
            _PlinkoToggle(
              on: _soundOn,
              label: widget.soundLabel ?? t('sound'),
              onIcon: LucideIcons.volume_2,
              offIcon: LucideIcons.volume_x,
              onToggle: _toggleSound,
            ),
          ],
        ),
        BeuiAnnouncer(_announcement),
      ],
    );
  }
}

class _PlinkoToggle extends StatelessWidget {
  const _PlinkoToggle({
    required this.on,
    required this.label,
    required this.onIcon,
    required this.offIcon,
    required this.onToggle,
  });

  final bool on;
  final String label;
  final IconData onIcon;
  final IconData offIcon;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    return Semantics(
      container: true,
      button: true,
      enabled: true,
      toggled: on,
      label: label,
      onTap: onToggle,
      child: ExcludeSemantics(
        child: BeuiTooltip(
          content: Text(label),
          child: BeuiButton(
            variant: BeuiButtonVariant.secondary,
            width: 40,
            onPressed: onToggle,
            pressScale: 0.96,
            child: IconTheme.merge(
              data: IconThemeData(
                color: on ? colors.foreground : colors.mutedForeground,
              ),
              child: BeuiActionSwapIcon(
                value: on ? 'on' : 'off',
                icon: on ? onIcon : offIcon,
                variant: BeuiActionSwapVariant.cascade,
                size: 16,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PlinkoPainter extends CustomPainter {
  _PlinkoPainter({
    required this.frames,
    required this.rows,
    required this.width,
    required this.labels,
    required this.colors,
    required this.lastSlot,
    required this.flights,
    required this.slotPulses,
    required this.pegPulses,
    required this.textDirection,
    required this.inheritedTextStyle,
  }) : super(repaint: frames);

  final _BoardFrames frames;
  final int rows;
  final double width;
  final List<BeuiPlinkoValue> labels;
  final BeuiColors colors;
  final int? lastSlot;
  // The state's live lists: the painter reads them on each beat, not on build.
  final List<_BallFlight> flights;
  final Map<int, double> slotPulses;
  final Map<String, double> pegPulses;
  final TextDirection textDirection;
  final TextStyle inheritedTextStyle;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / width;
    canvas.save();
    canvas.scale(scale);
    final basePaint = Paint()..style = PaintingStyle.fill;
    for (var row = 0; row < rows; row++) {
      for (var index = 0; index < row + 3; index++) {
        final id = '$row-${index - 1}';
        final x = width / 2 + (index - 1 - row / 2) * _boardGap;
        final y = _boardTop + row * _boardRow;
        final pulse = pegPulses[id];
        final flash = pulse == null ? null : _pegFlashAt(pulse / _pulseSeconds);
        final radius = _boardPegRadius * (flash?.scale ?? 1);
        basePaint.color = colors.foreground.withValues(
          alpha: flash?.opacity ?? 0.4,
        );
        canvas.drawCircle(Offset(x, y), radius, basePaint);
      }
    }

    final slotTop = _boardTop + rows * _boardRow;
    for (var slot = 0; slot < labels.length; slot++) {
      final left = width / 2 + (slot - rows / 2) * _boardGap - _boardGap / 2;
      final rect = Rect.fromLTWH(
        left + 2,
        slotTop,
        _boardGap - 4,
        _boardSlotHeight - 4,
      );
      basePaint.color = slot == lastSlot
          ? colors.primary.withValues(alpha: 0.2)
          : colors.muted;
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(6)),
        basePaint,
      );
      final pulse = slotPulses[slot];
      if (pulse != null) {
        final fade =
            0.9 *
            (1 -
                beuiEaseOut.transform((pulse / _pulseSeconds).clamp(0.0, 1.0)));
        basePaint.color = colors.primary.withValues(alpha: fade);
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(6)),
          basePaint,
        );
      }
      final label = labels[slot].toString();
      final fontSize = math.min(9.0, (_boardGap - 8) / (label.length * 0.6));
      final painter = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            fontFamily: inheritedTextStyle.fontFamily,
            fontFamilyFallback: inheritedTextStyle.fontFamilyFallback,
            color: colors.foreground,
            fontSize: fontSize,
            fontWeight: FontWeight.w500,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        textDirection: textDirection,
        maxLines: 1,
      )..layout(maxWidth: _boardGap - 8);
      painter.paint(
        canvas,
        Offset(
          rect.center.dx - painter.width / 2,
          rect.center.dy - painter.height / 2,
        ),
      );
    }

    for (final flight in flights) {
      final enter = beuiEaseOut.transform(
        (flight.elapsed / _enterSeconds).clamp(0.0, 1.0).toDouble(),
      );
      final landedFor = flight.landedFor;
      final exit =
          1 -
          beuiEaseOut.transform(
            landedFor == null
                ? 0.0
                : (landedFor / _exitSeconds).clamp(0.0, 1.0).toDouble(),
          );
      basePaint.color = colors.primary.withValues(alpha: enter * exit);
      canvas.drawCircle(
        flight.trajectory.positionAt(flight.progress) +
            Offset(0, 4 * (1 - exit)),
        _boardBallRadius * (0.9 + 0.1 * enter),
        basePaint,
      );
    }
    canvas.restore();
  }

  /// A peg flash at [progress] from 0 to 1: it pops to 1.8× over the first 30%
  /// of the pulse, then settles back.
  static _PegFlash _pegFlashAt(double progress) {
    final firstPhase = (progress / 0.3).clamp(0.0, 1.0).toDouble();
    final secondPhase = ((progress - 0.3) / 0.7).clamp(0.0, 1.0).toDouble();
    final attack = beuiEaseOut.transform(firstPhase);
    final decay = beuiEaseOut.transform(secondPhase);
    return _PegFlash(
      progress < 0.3 ? 1 + 0.8 * attack : 1.8 - 0.8 * decay,
      progress < 0.3 ? 0.4 + 0.6 * attack : 1 - 0.6 * decay,
    );
  }

  @override
  bool shouldRepaint(covariant _PlinkoPainter oldDelegate) => true;
}

class _PegFlash {
  const _PegFlash(this.scale, this.opacity);

  final double scale;
  final double opacity;
}
