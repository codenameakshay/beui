/// The morph popover's entrance, for a panel hosted in an overlay.
///
/// Package-internal. Not exported from `lib/beui.dart`.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../theme/beui_colors.dart';
import '../tokens/motion.dart';

/// How long the overlay takes to open and close around a [BeuiCornerMorph].
const Duration beuiCornerMorphIn = Duration(milliseconds: 260);

/// See [beuiCornerMorphIn].
const Duration beuiCornerMorphOut = Duration(milliseconds: 200);

// `MORPH_ENTER`: { duration: 0.26, bounce: 0 }, which findSpring solves to a
// critically damped spring at 35.513 rad/s.
const double _omega = 35.513;
// The share of the panel clipped away at the start (source `92%`).
const double _hidden = 0.92;
// The surface is solid after the first 15%.
const double _solidAt = 0.15;

/// A bordered panel that is unclipped from the corner by its trigger, as
/// `popover-morph.tsx` opens. [animation] is the overlay's, over
/// [beuiCornerMorphIn] and [beuiCornerMorphOut]. Reduced motion only fades.
class BeuiCornerMorph extends StatefulWidget {
  /// Creates the panel around [child].
  const BeuiCornerMorph({
    required this.animation,
    required this.child,
    this.corner = Alignment.topRight,
    this.radius = 16,
    this.shadow = true,
    this.clip = true,
    super.key,
  });

  /// The overlay's animation, 0 to 1 and back.
  final Animation<double> animation;

  /// The panel's content.
  final Widget child;

  /// The corner that touches the trigger.
  final Alignment corner;

  /// Corner radius in logical pixels.
  final double radius;

  /// Whether the panel casts a shadow.
  final bool shadow;

  /// Whether the panel grows from its corner. Without it the panel only fades.
  final bool clip;

  @override
  State<BeuiCornerMorph> createState() => _BeuiCornerMorphState();
}

class _BeuiCornerMorphState extends State<BeuiCornerMorph> {
  // The two directions run on different curves, so each starts from what the
  // other had shown. Otherwise a panel closed half-way open would jump shut.
  late bool _opening;
  late double _fromValue;
  late double _fromProgress;

  @override
  void initState() {
    super.initState();
    _attach();
  }

  void _attach() {
    widget.animation.addStatusListener(_onStatus);
    _opening = widget.animation.status != AnimationStatus.reverse;
    _fromValue = _fromProgress = _opening ? 0 : 1;
  }

  @override
  void didUpdateWidget(BeuiCornerMorph old) {
    super.didUpdateWidget(old);
    if (old.animation == widget.animation) return;
    old.animation.removeStatusListener(_onStatus);
    _attach();
  }

  @override
  void dispose() {
    widget.animation.removeStatusListener(_onStatus);
    super.dispose();
  }

  void _onStatus(AnimationStatus status) {
    if (!status.isAnimating) return;
    final opening = status == AnimationStatus.forward;
    if (opening == _opening) return;
    _fromProgress = _progress();
    _fromValue = widget.animation.value.clamp(0.0, 1.0);
    _opening = opening;
  }

  double _progress() {
    final v = widget.animation.value.clamp(0.0, 1.0);
    if (!_opening) {
      if (_fromValue <= 0) return 0;
      final left = (v / _fromValue).clamp(0.0, 1.0);
      return _fromProgress * (1 - beuiEaseOut.transform(1 - left));
    }
    if (v >= 1) return 1;
    final done = ((v - _fromValue) / (1 - _fromValue)).clamp(0.0, 1.0);
    final x = _omega * done * beuiCornerMorphIn.inMicroseconds / 1e6;
    return 1 - (1 - _fromProgress) * (1 + x) * math.exp(-x);
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: widget.animation,
      child: widget.child,
      builder: (context, child) {
        final p = _progress();
        final clip = _CornerClip(
          reduce || !widget.clip ? 1 : p,
          widget.corner,
          widget.radius,
        );
        final fade = reduce
            ? widget.animation.value.clamp(0.0, 1.0)
            : (p / _solidAt).clamp(0.0, 1.0);
        final panel = CustomPaint(
          painter: widget.shadow ? _CornerShadow(clip) : null,
          child: ClipRRect(
            clipper: clip,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: colors.background,
                borderRadius: BorderRadius.circular(widget.radius),
              ),
              position: DecorationPosition.background,
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  border: Border.all(color: colors.border),
                  borderRadius: BorderRadius.circular(widget.radius),
                ),
                child: child,
              ),
            ),
          ),
        );
        return Opacity(opacity: fade, child: panel);
      },
    );
  }
}

class _CornerClip extends CustomClipper<RRect> {
  const _CornerClip(this.progress, this.corner, this.radius);

  final double progress;
  final Alignment corner;
  final double radius;

  @override
  RRect getClip(Size size) {
    final cut = _hidden * (1 - progress);
    final dx = size.width * cut;
    final dy = size.height * cut;
    return RRect.fromLTRBR(
      corner.x > 0 ? dx : 0,
      corner.y > 0 ? dy : 0,
      size.width - (corner.x > 0 ? 0 : dx),
      size.height - (corner.y > 0 ? 0 : dy),
      Radius.circular(radius),
    );
  }

  @override
  bool shouldReclip(_CornerClip old) =>
      old.progress != progress || old.corner != corner || old.radius != radius;
}

/// `drop-shadow(0 10px 18px rgb(0 0 0 / 0.14))` under the clipped shape. A
/// drop shadow's blur is its standard deviation.
class _CornerShadow extends CustomPainter {
  const _CornerShadow(this.clip);

  final _CornerClip clip;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      clip.getClip(size).shift(const Offset(0, 10)),
      Paint()
        ..color = const Color(0x24000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
    );
  }

  @override
  bool shouldRepaint(_CornerShadow old) => old.clip.shouldReclip(clip);
}
