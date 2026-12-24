import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';

import '../../locale/beui_locale.dart';
import '../../sound/sound_provider.dart';
import '../../sound/sounds.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/motion.dart';
import '../_engine.dart';
import '../_svg_path.dart';
import '../tooltip.dart';
import '_micro_button.dart';

/// English strings for [BeuiBackToTop]. Override per instance with `labels`, or
/// app-wide with `BeuiLocaleProvider` under the `BackToTop` namespace.
const beuiBackToTopMessages = <String, String>{'backToTop': 'Back to top'};

// The button springs up this far into place as it appears, and sinks back on
// exit.
const _riseDistance = 14.0;
// The entrance lands with a small bounce; looser than the shared springs so
// the overshoot reads on a 14px rise.
const _popSpring = SpringMotion(
  SpringDescription(mass: 0.7, stiffness: 420, damping: 15),
);
const _fadeIn = CurvedMotion(Duration(milliseconds: 180), beuiEaseOut);
const _exit = CurvedMotion(Duration(milliseconds: 150), beuiEaseOut);
// Pressing launches the arrow up and out, then a fresh one springs up from
// below into place.
const _launch = CurvedMotion(Duration(milliseconds: 160), beuiEaseIn);
const _refill = SpringMotion(
  SpringDescription(mass: 0.6, stiffness: 520, damping: 14),
);
const _hopMs = 360;
// Once the ring is this full, it counts as complete and the arrow hops.
const _doneAt = 0.995;
const _ringRadius = 19.0;

/// Lucide `arrow-up`, exact.
final _arrowPaths = [beuiSvgPath('m5 12 7-7 7 7'), beuiSvgPath('M12 19V5')];

/// The ring: a track and the progress arc from the top, clockwise.
class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.progress,
    required this.track,
    required this.color,
  }) : super(repaint: progress);

  final ValueListenable<double> progress;
  final Color track;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // The source's 40 by 40 view box, scaled to the box.
    final scale = size.width / 40;
    final centre = Offset(size.width / 2, size.height / 2);
    final radius = _ringRadius * scale;
    final stroke = 2 * scale;
    canvas.drawCircle(
      centre,
      radius,
      Paint()
        ..color = track
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    final sweep = 2 * math.pi * progress.value.clamp(0.0, 1.0);
    if (sweep <= 0) return;
    canvas.drawArc(
      Rect.fromCircle(center: centre, radius: radius),
      -math.pi / 2,
      sweep,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      oldDelegate.track != track || oldDelegate.color != color;
}

/// A round back-to-top button with a progress ring that fills as the scroll
/// position moves. It fades and rises in once scrolled past [threshold] and
/// leaves below it. Pressing it launches the arrow and scrolls smoothly to the
/// top.
///
/// It is not fixed in place: put it in a `Stack` and position it yourself.
/// Scrolling is driven by [controller], or by the nearest
/// `PrimaryScrollController` when that is null. The ring and the visibility
/// listen to the controller directly, so the button rebuilds only when it
/// shows or hides, never on each pixel.
class BeuiBackToTop extends StatefulWidget {
  /// Creates a back-to-top button.
  const BeuiBackToTop({
    this.controller,
    this.threshold = 300,
    this.labels,
    this.sound = false,
    super.key,
  });

  /// The scroll view to watch and scroll. Null uses the nearest
  /// `PrimaryScrollController`; with neither, the button stays hidden.
  final ScrollController? controller;

  /// How far the content must scroll before the button shows, in logical
  /// pixels. Default: 300.
  final double threshold;

  /// Overrides for built-in strings, keyed as in `BackToTop`.
  final Map<String, String>? labels;

  /// Plays a rising lift when pressed. Off by default.
  final bool sound;

  @override
  State<BeuiBackToTop> createState() => _BeuiBackToTopState();
}

class _BeuiBackToTopState extends State<BeuiBackToTop>
    with TickerProviderStateMixin {
  ScrollController? _attached;
  // The ring fills from scroll progress; repaints only the ring.
  final ValueNotifier<double> _progress = ValueNotifier<double>(0);
  final ValueNotifier<bool> _done = ValueNotifier<bool>(false);
  bool _visible = false;
  bool _mounted = false;
  bool _reduce = false;
  bool _hovered = false;
  // Apart: scrolling to the top hides the button while the arrow is still on
  // its way out, and that must not strand the arrow there.
  int _token = 0;
  int _launchToken = 0;

  // Created in initState: a controller first read in dispose would build a
  // ticker on an unmounted element.
  late final SingleMotionController _rise;
  late final SingleMotionController _fade;
  late final SingleMotionController _arrowY;
  late final SingleMotionController _arrowOpacity;
  late final AnimationController _hop;

  @override
  void initState() {
    super.initState();
    _rise = SingleMotionController(
      motion: _popSpring,
      vsync: this,
      initialValue: 0,
    );
    _fade = SingleMotionController(
      motion: _fadeIn,
      vsync: this,
      initialValue: 0,
    );
    _arrowY = SingleMotionController(
      motion: _refill,
      vsync: this,
      initialValue: 0,
    );
    _arrowOpacity = SingleMotionController(
      motion: _fadeIn,
      vsync: this,
      initialValue: 1,
    );
    _hop = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: _hopMs),
      value: 1,
    );
    // Pick up a position the page already had on mount (a reload mid page).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _onScroll();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _attach(widget.controller ?? PrimaryScrollController.maybeOf(context));
  }

  @override
  void didUpdateWidget(BeuiBackToTop oldWidget) {
    super.didUpdateWidget(oldWidget);
    _attach(widget.controller ?? PrimaryScrollController.maybeOf(context));
    if (widget.threshold != oldWidget.threshold) _onScroll();
  }

  void _attach(ScrollController? next) {
    if (identical(next, _attached)) return;
    _attached?.removeListener(_onScroll);
    _attached = next;
    next?.addListener(_onScroll);
    // Read after the frame: the position may not have laid out yet.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _onScroll();
    });
  }

  /// Reads the position and updates the ring. It sets state only when the
  /// button shows or hides, or when it completes.
  void _onScroll() {
    if (!mounted) return;
    final controller = _attached;
    var offset = 0.0;
    var extent = 0.0;
    // A controller without clients, or a position that has not laid out, has
    // nothing scrolled yet.
    if (controller != null &&
        // One position only: with several, there is no single offset to read.
        controller.positions.length == 1 &&
        controller.position.hasPixels) {
      offset = controller.offset;
      if (controller.position.hasContentDimensions) {
        extent = controller.position.maxScrollExtent;
      }
    }
    final progress = extent <= 0 ? 0.0 : (offset / extent).clamp(0.0, 1.0);
    _progress.value = progress;
    final done = progress >= _doneAt;
    if (done != _done.value) {
      _done.value = done;
      if (done && !_reduce) _hop.forward(from: 0);
    }
    final visible = offset > widget.threshold;
    if (visible != _visible) _setVisible(visible);
  }

  void _setVisible(bool visible) {
    _visible = visible;
    final token = ++_token;
    // `_reduce` was read at build time; a scroll listener must not look up
    // the tree, since it can fire while this element is being unmounted.
    if (visible) {
      setState(() => _mounted = true);
      if (_reduce) {
        _rise.value = 1;
        _fade.value = 0;
        unawaited(_fade.animateTo(1));
      } else {
        _rise.value = 0;
        _rise.motion = _popSpring;
        _fade.motion = _fadeIn;
        unawaited(_rise.animateTo(1));
        unawaited(_fade.animateTo(1));
      }
    } else {
      _rise.motion = _exit;
      _fade.motion = _exit;
      final out = Future.wait([_rise.animateTo(0), _fade.animateTo(0)]);
      unawaited(
        out.then((_) {
          if (mounted && token == _token && !_visible) {
            setState(() => _mounted = false);
          }
        }, onError: (_) {}),
      );
    }
  }

  /// Launches the arrow up and out, then springs a fresh one up from below.
  Future<void> _launchArrow(int token) async {
    await Future.wait([_arrowY.animateTo(-22), _arrowOpacity.animateTo(0)]);
    if (!mounted || token != _launchToken) return;
    _arrowY.value = 14;
    _arrowOpacity.motion = _fadeIn;
    _arrowY.motion = _refill;
    unawaited(_arrowOpacity.animateTo(1));
    await _arrowY.animateTo(0);
  }

  void _onPressed() {
    beuiPlaySound(context, BeuiSounds.lift, enabled: widget.sound);
    final controller = _attached;
    if (!_reduce) {
      _arrowY.motion = _launch;
      _arrowOpacity.motion = _launch;
      unawaited(_launchArrow(++_launchToken));
    }
    if (controller == null || !controller.hasClients) return;
    if (_reduce) {
      controller.jumpTo(0);
    } else {
      unawaited(
        controller.animateTo(
          0,
          duration: const Duration(milliseconds: 500),
          curve: beuiEaseOut,
        ),
      );
    }
  }

  @override
  void dispose() {
    _token++;
    _attached?.removeListener(_onScroll);
    _rise.dispose();
    _fade.dispose();
    _arrowY.dispose();
    _arrowOpacity.dispose();
    _hop.dispose();
    _progress.dispose();
    _done.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = BeuiTranslator.of(
      context,
      'BackToTop',
      beuiBackToTopMessages,
      widget.labels,
    );
    _reduce = MediaQuery.disableAnimationsOf(context);
    if (!_mounted) return const SizedBox.shrink();
    final colors = BeuiColors.resolve(context);
    final label = t('backToTop');

    final button = MicroPressable(
      label: label,
      pressScale: 0.92,
      borderRadius: BorderRadius.circular(999),
      onHoverChanged: (value) => setState(() => _hovered = value),
      onActivate: _onPressed,
      child: SizedBox.square(
        dimension: 40,
        child: Container(
          decoration: BoxDecoration(
            color: colors.background,
            shape: BoxShape.circle,
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _RingPainter(
                    progress: _progress,
                    track: colors.border,
                    color: colors.primary,
                  ),
                ),
              ),
              // Clipped inside the ring, so the launched arrow leaves through
              // the top of the button rather than over the page.
              Positioned.fill(
                left: 3,
                top: 3,
                right: 3,
                bottom: 3,
                child: ClipOval(
                  child: ValueListenableBuilder<bool>(
                    valueListenable: _done,
                    builder: (context, done, _) {
                      final ink = done
                          ? colors.primary
                          : (_hovered
                                ? colors.foreground
                                : colors.mutedForeground);
                      return AnimatedBuilder(
                        animation: Listenable.merge([
                          _arrowY,
                          _arrowOpacity,
                          _hop,
                        ]),
                        builder: (context, _) {
                          final hop = _reduce
                              ? 0.0
                              : microKeyframe(
                                  _hop.value,
                                  [0, -4, 0],
                                  times: const [0, 0.4, 1],
                                  curves: const [beuiEaseOut],
                                );
                          return Center(
                            child: Opacity(
                              opacity: _arrowOpacity.value.clamp(0.0, 1.0),
                              child: Transform.translate(
                                offset: Offset(0, _arrowY.value + hop),
                                child: MicroGlyph(
                                  paths: _arrowPaths,
                                  strokeColor: ink,
                                  strokeWidth: 2.25,
                                  size: 16,
                                ),
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return AnimatedBuilder(
      animation: Listenable.merge([_rise, _fade]),
      builder: (context, child) {
        final lift = _reduce ? 0.0 : _riseOffset(_rise.value);
        return Opacity(
          opacity: _fade.value.clamp(0.0, 1.0),
          child: Transform.translate(offset: Offset(0, lift), child: child),
        );
      },
      child: IgnorePointer(
        ignoring: !_visible,
        child: BeuiTooltip(
          content: Text(label),
          side: BeuiTooltipSide.left,
          child: button,
        ),
      ),
    );
  }
}

/// How far below its rest the button sits for a rise value of [value]: 14px
/// at 0 and 0 at 1.
double _riseOffset(double value) => _riseDistance * (1 - value);
