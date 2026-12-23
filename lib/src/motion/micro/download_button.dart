import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../locale/beui_locale.dart';
import '../../sound/sound_provider.dart';
import '../../sound/sounds.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/motion.dart';
import '../_announcer.dart';
import '../_engine.dart';
import '../text_morph.dart';
import '_micro_button.dart';

/// English strings for [BeuiDownloadButton]. Override per instance with `labels`, or
/// app-wide with `BeuiLocaleProvider` under the `DownloadButton` namespace.
const beuiDownloadButtonMessages = <String, String>{
  'download': 'Download',
  'downloading': 'Downloading',
  'downloaded': 'Downloaded',
  'progress': 'Download progress',
};

/// The pill, and the round badge it folds into when the download is done.
const _wide = 192.0;
const _round = 40.0;

/// The badge holds this long before it opens back into the button.
const _doneMs = 1300;

/// Without [BeuiDownloadButton.onDownload], the fill runs over this long.
const _demoMs = 2400;

/// One stripe period, in logical pixels: the stripes slide this far per loop.
const _stripe = 16.0;

const _checkPop = SpringMotion(
  SpringDescription(mass: 0.6, stiffness: 500, damping: 30),
);
const _checkOut = CurvedMotion(Duration(milliseconds: 140), beuiEaseOut);
const _checkDraw = CurvedMotion(Duration(milliseconds: 320), beuiEaseOut);
const _fillDrain = CurvedMotion(Duration(milliseconds: 300), beuiEaseOut);
const _fillOn = CurvedMotion(Duration(milliseconds: 1), beuiEaseOut);
const _demoFill = CurvedMotion(Duration(milliseconds: _demoMs), beuiEaseInOut);

enum _DownloadPhase { idle, downloading, done }

/// A download where the whole button is the progress bar. Colour sweeps across
/// the pill with a bright leading edge and drifting stripes, and the label and
/// icon turn white exactly where the fill passes. When it is done the pill
/// folds into a round badge where a check pops in, then opens back into the
/// button as the colour drains away.
class BeuiDownloadButton extends StatefulWidget {
  /// Creates a download button.
  const BeuiDownloadButton({
    this.onDownload,
    this.labels,
    this.sound = false,
    this.disabled = false,
    super.key,
  });

  /// Runs the download. Call `report` with progress from 0 to 1 to move the
  /// fill; return a future to finish when it settles. Without it the fill runs
  /// on its own, as a demo. Throwing returns the button to idle.
  final Future<void> Function(ValueChanged<double> report)? onDownload;

  /// Overrides for built-in strings, keyed as in `DownloadButton`.
  final Map<String, String>? labels;

  /// Plays a tap on start and a success chime when done. Off by default.
  final bool sound;

  /// Blocks input and dims the button. Default: false.
  final bool disabled;

  @override
  State<BeuiDownloadButton> createState() => _BeuiDownloadButtonState();
}

class _BeuiDownloadButtonState extends State<BeuiDownloadButton>
    with TickerProviderStateMixin {
  _DownloadPhase _phase = _DownloadPhase.idle;
  int _percent = 0;

  /// The reported progress. A spring smooths it into the visible fill.
  double _target = 0;

  /// Runs the demo fill instead of the reports.
  bool _demo = false;

  /// Changes each run, so the fill restarts from empty.
  int _run = 0;
  bool _fillVisible = false;
  bool _hovered = false;
  final List<Timer> _timers = [];

  late final AnimationController _drop;
  late final AnimationController _stripes;

  @override
  void initState() {
    super.initState();
    _drop = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _stripes = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
  }

  @override
  void dispose() {
    for (final timer in _timers) {
      timer.cancel();
    }
    _drop.dispose();
    _stripes.dispose();
    super.dispose();
  }

  void _syncLoops() {
    if (_phase == _DownloadPhase.downloading) {
      if (!_drop.isAnimating) _drop.repeat();
      if (!_stripes.isAnimating) _stripes.repeat();
    } else {
      _drop.stop();
      _stripes.stop();
    }
  }

  /// Takes a report from [run]. One from a run that has ended would move the
  /// next one's fill, and a NaN (0 of 0 bytes) says nothing.
  void _reportFrom(int run, double value) {
    if (run != _run || _phase != _DownloadPhase.downloading) return;
    if (!value.isNaN) _report(value);
  }

  void _report(double value) {
    if (!mounted) return;
    final clamped = value.clamp(0.0, 1.0);
    setState(() {
      _target = clamped;
      _percent = (clamped * 100).round();
    });
  }

  void _start() {
    if (_phase != _DownloadPhase.idle || widget.disabled) return;
    beuiPlaySound(context, BeuiSounds.tap, enabled: widget.sound);
    final run = ++_run;
    final demo = widget.onDownload == null;
    setState(() {
      _phase = _DownloadPhase.downloading;
      _target = demo ? 1 : 0;
      _percent = 0;
      _demo = demo;
      _fillVisible = true;
    });
    _syncLoops();
    _download(run, demo);
  }

  Future<void> _download(int run, bool demo) async {
    try {
      if (demo) {
        // A timer rather than Future.delayed, so removing the button stops it.
        final done = Completer<void>();
        _timers.add(
          Timer(const Duration(milliseconds: _demoMs), done.complete),
        );
        await done.future;
      } else {
        await widget.onDownload!((value) => _reportFrom(run, value));
      }
    } catch (_) {
      if (!mounted || run != _run) return;
      setState(() {
        _phase = _DownloadPhase.idle;
        _fillVisible = false;
        _target = 0;
        _percent = 0;
        _demo = false;
      });
      _syncLoops();
      return;
    }
    if (!mounted || run != _run) return;
    _report(1);
    beuiPlaySound(context, BeuiSounds.success, enabled: widget.sound);
    setState(() => _phase = _DownloadPhase.done);
    _syncLoops();
    // Done: hold the badge, then open back into the button as the colour drains.
    _timers.add(
      Timer(const Duration(milliseconds: _doneMs), () {
        if (!mounted || run != _run) return;
        setState(() {
          _phase = _DownloadPhase.idle;
          _fillVisible = false;
        });
        _timers.add(
          Timer(const Duration(milliseconds: 300), () {
            if (!mounted || run != _run) return;
            setState(() {
              _run++;
              _target = 0;
              _percent = 0;
              _demo = false;
            });
          }),
        );
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = BeuiTranslator.of(
      context,
      'DownloadButton',
      beuiDownloadButtonMessages,
      widget.labels,
    );
    final reduce = MediaQuery.disableAnimationsOf(context);
    final colors = BeuiColors.resolve(context);
    final phase = _phase;
    final done = phase == _DownloadPhase.done;
    final downloading = phase == _DownloadPhase.downloading;
    final inherited = DefaultTextStyle.of(context).style;
    final label = t(switch (phase) {
      _DownloadPhase.idle => 'download',
      _DownloadPhase.downloading => 'downloading',
      _DownloadPhase.done => 'downloaded',
    });

    // The label and icon are drawn twice, identically: in ink on the button,
    // and in white on the fill, clipped to the progress.
    Widget content(Color ink, int percent) {
      // The label keeps its natural width; the pill clips it when it folds.
      return OverflowBox(
        minWidth: 0,
        maxWidth: double.infinity,
        minHeight: 0,
        maxHeight: double.infinity,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox.square(
              dimension: 16,
              // Clipped, as the source's svg is: the arrow drops in from above.
              child: ClipRect(
                child: Stack(
                  children: [
                    MicroGlyph(
                      paths: [microTray],
                      strokeColor: ink,
                      strokeWidth: 2,
                    ),
                    MicroTween(
                      target: downloading ? 1 : 0,
                      motion: _fillOn,
                      reduce: reduce,
                      builder: (context, _) => AnimatedBuilder(
                        animation: _drop,
                        builder: (context, _) {
                          final opacity = downloading && !reduce
                              ? _dropOpacity(_drop.value)
                              : 1.0;
                          final dy = downloading && !reduce
                              ? _dropOffset(_drop.value)
                              : 0.0;
                          // The drop is in 24-unit icon space; the glyph is 16px.
                          return Transform.translate(
                            offset: Offset(0, dy * 16 / 24),
                            child: Opacity(
                              opacity: opacity,
                              child: MicroGlyph(
                                paths: [microShaft, microHead],
                                strokeColor: ink,
                                strokeWidth: 2,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            BeuiTextMorph(label, style: TextStyle(color: ink)),
            // gap-1 between the label and the number, as in the source.
            if (downloading) ...[
              const SizedBox(width: 4),
              SizedBox(
                width: 36,
                child: Text(
                  '$percent%',
                  textAlign: TextAlign.left,
                  style: TextStyle(
                    color: ink,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }

    final pill = MicroTween(
      target: done ? _round : _wide,
      motion: beuiSpringSwap,
      reduce: reduce,
      builder: (context, width) => SizedBox(
        width: width,
        height: 40,
        // Clipped to the pill, as the source's overflow-hidden is, so the copy
        // folds away inside it.
        child: ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: MicroTween(
            target: done ? 0 : 1,
            motion: const CurvedMotion(
              Duration(milliseconds: 160),
              beuiEaseOut,
            ),
            delay: done ? Duration.zero : const Duration(milliseconds: 120),
            reduce: reduce,
            // One fade for both copies: the ink under the fill and the white
            // copy on it. Upstream fades the two together.
            builder: (context, fade) => Stack(
              alignment: Alignment.center,
              children: [
                // Both copies count from the same progress.
                Positioned.fill(
                  child: MicroTween(
                    restartKey: _run,
                    from: 0,
                    target: _demo ? 1 : _target,
                    motion: _demo ? _demoFill : beuiSpringGlide,
                    reduce: reduce,
                    builder: (context, progress) {
                      final p = progress.clamp(0.0, 1.0);
                      final shown = _demo ? (p * 100).round() : _percent;
                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          // The content in ink, under the fill.
                          Opacity(
                            opacity: fade,
                            child: Transform.scale(
                              scale: reduce ? 1 : 0.9 + 0.1 * fade,
                              child: content(colors.foreground, shown),
                            ),
                          ),
                          // The fill, clipped to the progress, with the
                          // contrasting copy on it.
                          MicroTween(
                            target: _fillVisible ? 1 : 0,
                            motion: _fillVisible ? _fillOn : _fillDrain,
                            reduce: reduce,
                            builder: (context, fillLevel) => Opacity(
                              opacity: fillLevel,
                              child: ClipRect(
                                clipper: _FillClipper(p),
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: colors.primary,
                                  ),
                                  child: Stack(
                                    children: [
                                      if (!reduce)
                                        Positioned.fill(
                                          child: Opacity(
                                            opacity: downloading ? 1 : 0,
                                            child: AnimatedBuilder(
                                              animation: _stripes,
                                              builder: (context, _) =>
                                                  CustomPaint(
                                                    painter: _StripePainter(
                                                      offset:
                                                          _stripes.value *
                                                          _stripe,
                                                      color: colors
                                                          .primaryForeground,
                                                    ),
                                                  ),
                                            ),
                                          ),
                                        ),
                                      // The bright leading edge rides the front of the fill.
                                      Positioned.fill(
                                        child: LayoutBuilder(
                                          builder: (context, box) => Stack(
                                            children: [
                                              Positioned(
                                                left: p * box.maxWidth - 40,
                                                top: 0,
                                                bottom: 0,
                                                width: 40,
                                                child: Opacity(
                                                  opacity: downloading ? 1 : 0,
                                                  child: DecoratedBox(
                                                    decoration:
                                                        const BoxDecoration(
                                                          gradient:
                                                              LinearGradient(
                                                                colors: [
                                                                  Color(
                                                                    0x00FFFFFF,
                                                                  ),
                                                                  Color(
                                                                    0x4DFFFFFF,
                                                                  ),
                                                                ],
                                                              ),
                                                        ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      Center(
                                        child: Opacity(
                                          opacity: fade,
                                          child: Transform.scale(
                                            scale: reduce
                                                ? 1
                                                : 0.9 + 0.1 * fade,
                                            child: content(
                                              colors.primaryForeground,
                                              shown,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                // The badge's check, popping in once the pill has folded.
                MicroTween(
                  target: done ? 1 : 0,
                  motion: done ? _checkPop : _checkOut,
                  delay: done
                      ? const Duration(milliseconds: 180)
                      : Duration.zero,
                  reduce: reduce,
                  builder: (context, pop) => Opacity(
                    opacity: pop.clamp(0.0, 1.0),
                    child: Transform.scale(
                      scale: reduce
                          ? 1
                          : done
                          ? 0.4 + 0.6 * pop
                          : 0.6 + 0.4 * pop,
                      child: MicroTween(
                        target: done ? 1 : 0,
                        motion: _checkDraw,
                        delay: done
                            ? const Duration(milliseconds: 220)
                            : Duration.zero,
                        reduce: reduce,
                        builder: (context, draw) => MicroGlyph(
                          paths: [microCheck],
                          strokeColor: colors.primaryForeground,
                          strokeWidth: 2.75,
                          progress: [draw],
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final button = MicroPressable(
      label: done
          ? t('downloaded')
          : downloading
          ? '${t('downloading')} $_percent%'
          : t('download'),
      enabled: !widget.disabled,
      pressScale: phase == _DownloadPhase.idle ? 0.96 : 1,
      borderRadius: BorderRadius.circular(999),
      onHoverChanged: (value) => setState(() => _hovered = value),
      onActivate: _start,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: _hovered && phase == _DownloadPhase.idle
              ? colors.muted.withValues(alpha: 0.6)
              : colors.background,
          border: Border.all(color: colors.border),
          borderRadius: BorderRadius.circular(999),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: DefaultTextStyle(
            style: inherited.copyWith(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: colors.foreground,
            ),
            child: pill,
          ),
        ),
      ),
    );

    return Stack(
      clipBehavior: Clip.none,
      children: [
        button,
        // Outside the button, so the announcement never joins its name.
        Positioned(
          left: 0,
          top: 0,
          width: 0,
          height: 0,
          child: BeuiAnnouncer(done ? t('downloaded') : ''),
        ),
      ],
    );
  }
}

/// The arrow drops into the tray: it fades in from above, lands, and fades out
/// below, on the keyframes 0, 0.6 and 1 of the source.
double _dropOffset(double t) {
  if (t < 0.6) return -12 + 12 * beuiEaseIn.transform(t / 0.6);
  return 3 * beuiEaseIn.transform((t - 0.6) / 0.4);
}

double _dropOpacity(double t) {
  if (t < 0.6) return beuiEaseIn.transform(t / 0.6);
  return 1 - beuiEaseIn.transform((t - 0.6) / 0.4);
}

/// Clips to the left [progress] of the box.
class _FillClipper extends CustomClipper<Rect> {
  const _FillClipper(this.progress);

  final double progress;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width * progress, size.height);

  @override
  bool shouldReclip(_FillClipper oldClipper) => oldClipper.progress != progress;
}

/// The source's `repeating-linear-gradient(-45deg, transparent 0 6px, 6px 8px)`:
/// stripes leaning right, 2px thick and 8px apart across the stripe, drifting
/// left by [offset].
class _StripePainter extends CustomPainter {
  const _StripePainter({required this.offset, required this.color});

  final double offset;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color.withValues(alpha: 0.12);
    const period = 8 * math.sqrt2;
    const thickness = 2 * math.sqrt2;
    final h = size.height;
    for (var x = -offset % period - period; x < size.width + h; x += period) {
      final path = Path()
        ..moveTo(x, 0)
        ..lineTo(x + thickness, 0)
        ..lineTo(x + thickness - h, h)
        ..lineTo(x - h, h)
        ..close();
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_StripePainter oldDelegate) =>
      oldDelegate.offset != offset || oldDelegate.color != color;
}
