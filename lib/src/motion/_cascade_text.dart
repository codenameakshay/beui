/// Per-letter slot cascade shared by the action-swap `cascade` variant and
/// `StatefulButton`'s label roll (source `CASCADE_LETTER_VARIANTS`).
library;

import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../tokens/motion.dart';
import '_engine.dart';

/// Where a letter is: how far below its place, in rolls, how opaque, and how
/// much of the full blur it has.
typedef _Pose = ({double y, double opacity, double blur});

const _Pose _below = (y: 1, opacity: 0, blur: 1);
const _Pose _rest = (y: 0, opacity: 1, blur: 0);
const _Pose _above = (y: -1, opacity: 0, blur: 1);

_Pose _lerpPose(_Pose a, _Pose b, double t) => (
  y: a.y + (b.y - a.y) * t,
  opacity: (a.opacity + (b.opacity - a.opacity) * t).clamp(0.0, 1.0),
  blur: math.max(0, a.blur + (b.blur - a.blur) * t),
);

/// Cascades [text] letter-by-letter on change: the old letters roll up and
/// out (blurring) while the new letters roll up from below into place,
/// staggered left-to-right and clipped to one line.
///
/// The enter rides the [beuiSpringSwap] token (source `SPRING_SWAP`),
/// released staggered left-to-right; the exit is a ~160ms [beuiEaseOut]
/// tween at half the stagger (source `delay * 0.5`). Reduced motion drops to
/// plain crisp text.
class BeuiCascadeText extends StatefulWidget {
  /// Creates a cascade text.
  const BeuiCascadeText(this.text, {this.style, this.blur = 3, super.key});

  /// The text to show.
  final String text;

  /// Text style; null uses the ambient [DefaultTextStyle].
  final TextStyle? style;

  /// How far each letter blurs as it rolls, in the source's CSS pixels.
  final double blur;

  @override
  State<BeuiCascadeText> createState() => _BeuiCascadeTextState();
}

class _BeuiCascadeTextState extends State<BeuiCascadeText>
    with SingleTickerProviderStateMixin {
  static const int _staggerMs = 25; // source CASCADE_STAGGER 0.025s
  static const int _enterMs = 360; // covers the SPRING_SWAP settle
  static const int _exitMs = 160; // source exit 0.16s
  double get _blur => beuiBlurSigma(widget.blur);

  late final AnimationController _controller;
  late String _current = widget.text;
  String? _previous;
  int _swap = 0;
  // Where each letter set out from, and where it is now.
  List<_Pose> _enterFrom = const [];
  List<_Pose> _enterNow = const [];
  List<_Pose> _exitFrom = const [];
  List<_Pose> _exitNow = const [];

  int _durationMs(String t) =>
      _enterMs + _staggerMs * (t.characters.length - 1).clamp(0, 80);

  @override
  void initState() {
    super.initState();
    _controller =
        AnimationController(
          vsync: this,
          duration: Duration(milliseconds: _durationMs(_current)),
          value: 1,
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed && _previous != null) {
            setState(() => _previous = null);
          }
        });
  }

  @override
  void didUpdateWidget(BeuiCascadeText old) {
    super.didUpdateWidget(old);
    if (widget.text != _current) {
      // The letters go on from where they are: the ones on their way in turn
      // round, and a label that comes straight back returns from its exit.
      List<_Pose> all(String text, _Pose pose) =>
          List.filled(text.characters.length, pose);
      final swapping = _previous != null;
      // One that has left altogether comes in from below, like any other.
      final leaving = swapping && _exitNow.any((pose) => pose.opacity > 0);
      final enter = leaving && widget.text == _previous
          ? _exitNow
          : all(widget.text, _below);
      _exitFrom = swapping ? _enterNow : all(_current, _rest);
      _exitNow = List.of(_exitFrom);
      _enterFrom = enter;
      _enterNow = List.of(enter);
      _previous = _current;
      _current = widget.text;
      _swap++;
      _controller
        ..duration = Duration(milliseconds: _durationMs(_current))
        ..forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style ?? DefaultTextStyle.of(context).style;
    final reduce = MediaQuery.disableAnimationsOf(context);

    // At rest (or reduced motion): plain crisp text, no per-letter overhead.
    if (reduce || _previous == null) {
      return Text(_current, style: style, maxLines: 1, softWrap: false);
    }

    return ClipRect(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value;
          final totalMs = _controller.duration!.inMilliseconds;
          final roll = (style.fontSize ?? 14) * 1.15; // ~105% of a line
          return Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.centerLeft,
            children: [
              // Exiting text — positioned, so it doesn't drive the slot width.
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                child: _letters(
                  _previous!,
                  t,
                  totalMs,
                  roll,
                  style,
                  exiting: true,
                ),
              ),
              // Entering text — sizes the slot to the new label immediately.
              _letters(_current, t, totalMs, roll, style, exiting: false),
            ],
          );
        },
      ),
    );
  }

  Widget _letters(
    String text,
    double t,
    int totalMs,
    double roll,
    TextStyle style, {
    required bool exiting,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, glyph) in text.characters.indexed)
          _letter(glyph, i, t, totalMs, roll, style, exiting: exiting),
      ],
    );
  }

  Widget _letter(
    String char,
    int i,
    double t,
    int totalMs,
    double roll,
    TextStyle style, {
    required bool exiting,
  }) {
    if (exiting) {
      // Exit: 160ms EASE_OUT tween at half the enter stagger (source
      // `delay * 0.5`) — rolls up and out, fading and blurring.
      final start = (i * _staggerMs * 0.5) / totalMs;
      final p = ((t - start) / (_exitMs / totalMs)).clamp(0.0, 1.0);
      final pose = _lerpPose(_exitFrom[i], _above, beuiEaseOut.transform(p));
      _exitNow[i] = pose;
      return _glyph(char, style, pose, roll);
    }

    // Enter: the SPRING_SWAP token (source CASCADE_LETTER_VARIANTS), released
    // once the shared clock crosses the letter's `index × 25ms` stagger. Keyed
    // by swap, so every swap starts the letters' springs again.
    final released = t * totalMs >= i * _staggerMs;
    return SingleMotionBuilder(
      key: ValueKey<String>('in-$_swap-$i'),
      value: released ? 1.0 : 0.0,
      from: 0,
      motion: beuiSpringSwap,
      builder: (context, progress, _) {
        final pose = _lerpPose(_enterFrom[i], _rest, progress);
        _enterNow[i] = pose;
        return _glyph(char, style, pose, roll);
      },
    );
  }

  Widget _glyph(String char, TextStyle style, _Pose pose, double roll) {
    Widget glyph = Text(char, style: style, maxLines: 1, softWrap: false);
    final blur = pose.blur * _blur;
    if (blur > 0.05) {
      glyph = ImageFiltered(
        imageFilter: ImageFilter.blur(
          sigmaX: blur,
          sigmaY: blur,
          tileMode: TileMode.decal,
        ),
        child: glyph,
      );
    }
    return Opacity(
      opacity: pose.opacity,
      child: Transform.translate(
        offset: Offset(0, pose.y * roll),
        child: glyph,
      ),
    );
  }
}
