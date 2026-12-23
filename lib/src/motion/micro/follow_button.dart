import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../locale/beui_locale.dart';
import '../../sound/sound_provider.dart';
import '../../sound/sounds.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/motion.dart';
import '../_engine.dart';
import '../text_morph.dart';
import '_micro_button.dart';

/// English strings for [BeuiFollowButton]. Override per instance with `labels`, or
/// app-wide with `BeuiLocaleProvider` under the `FollowButton` namespace.
const beuiFollowButtonMessages = <String, String>{
  'follow': 'Follow',
  'following': 'Following',
  'unfollow': 'Unfollow',
  'followName': 'Follow {name}',
};

/// The circle spins for a beat, as if the follow is being sent, then holds its
/// check just long enough to read before it opens into Following.
const _loadingMs = 700;
const _confirmMs = 480;

const _drawMotion = CurvedMotion(Duration(milliseconds: 260), beuiEaseOut);

/// Every glyph is two strokes with the same commands, so any one morphs into
/// any other: plus, then check on follow, and check, then cross on unfollow.
const _glyphs = <List<List<Offset>>>[
  [
    [Offset(12, 5), Offset(12, 19)],
    [Offset(5, 12), Offset(19, 12)],
  ],
  [
    [Offset(5, 12.5), Offset(9.5, 17)],
    [Offset(9.5, 17), Offset(19, 7)],
  ],
  [
    [Offset(7, 7), Offset(17, 17)],
    [Offset(17, 7), Offset(7, 17)],
  ],
];

enum _FollowPhase { loading, confirm }

enum _FollowFace { follow, following, unfollow, loading, confirm }

/// A follow toggle told in three beats: the label folds away and the pill
/// closes into a circle with a spinner, the spinner gives way to a check that
/// draws itself, then the circle opens into an outlined Following pill. On
/// pointers that hover, Following turns into Unfollow under the cursor.
class BeuiFollowButton extends StatefulWidget {
  /// Creates a follow toggle.
  const BeuiFollowButton({
    this.following,
    this.defaultFollowing = false,
    this.onFollowingChange,
    this.name,
    this.labels,
    this.sound = false,
    this.disabled = false,
    super.key,
  });

  /// Whether the user is following. Null when uncontrolled.
  final bool? following;

  /// Whether it starts following when uncontrolled. Default: false.
  final bool defaultFollowing;

  /// Called with the new state when the button is pressed.
  final ValueChanged<bool>? onFollowingChange;

  /// Who is being followed, for the accessible name ("Follow {name}").
  final String? name;

  /// Overrides for built-in strings, keyed as in `FollowButton`.
  final Map<String, String>? labels;

  /// Plays a crisp select on follow, lower on unfollow. Off by default.
  final bool sound;

  /// Blocks input and dims the button. Default: false.
  final bool disabled;

  @override
  State<BeuiFollowButton> createState() => _BeuiFollowButtonState();
}

class _BeuiFollowButtonState extends State<BeuiFollowButton> {
  late bool _internal = widget.defaultFollowing;
  bool _hovered = false;

  /// A fresh follow reads Following until the pointer leaves, so the click
  /// that followed never shows Unfollow under the cursor.
  bool _armed = true;

  _FollowPhase? _phase;
  final List<Timer> _timers = [];

  bool get _following => widget.following ?? _internal;

  @override
  void didUpdateWidget(BeuiFollowButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Any follow plays the beats, whether it came from a press or a parent.
    final controlled = widget.following;
    if (controlled != null && controlled != oldWidget.following) {
      _beginPhase(controlled, MediaQuery.disableAnimationsOf(context));
    }
  }

  @override
  void dispose() {
    _cancelTimers();
    super.dispose();
  }

  void _cancelTimers() {
    for (final timer in _timers) {
      timer.cancel();
    }
    _timers.clear();
  }

  /// Sets the beat for [following]. Callers change state; the timers only
  /// call setState once they fire.
  void _beginPhase(bool following, bool reduce) {
    _cancelTimers();
    _phase = following && !reduce ? _FollowPhase.loading : null;
    if (!following || reduce) return;
    _timers
      ..add(
        Timer(const Duration(milliseconds: _loadingMs), () {
          if (mounted && _phase == _FollowPhase.loading) {
            setState(() => _phase = _FollowPhase.confirm);
          }
        }),
      )
      ..add(
        Timer(const Duration(milliseconds: _loadingMs + _confirmMs), () {
          if (mounted) setState(() => _phase = null);
        }),
      );
  }

  void _toggle() {
    final next = !_following;
    beuiPlaySound(
      context,
      BeuiSounds.select,
      enabled: widget.sound,
      pitch: next ? 1 : 0.8,
    );
    final reduce = MediaQuery.disableAnimationsOf(context);
    setState(() {
      if (widget.following == null) {
        _internal = next;
        _beginPhase(next, reduce);
      }
      if (next) _armed = false;
    });
    widget.onFollowingChange?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    final t = BeuiTranslator.of(
      context,
      'FollowButton',
      beuiFollowButtonMessages,
      widget.labels,
    );
    final reduce = MediaQuery.disableAnimationsOf(context);
    final colors = BeuiColors.resolve(context);
    final following = _following;
    final phase = following ? _phase : null;
    final face = switch (phase) {
      _FollowPhase.loading => _FollowFace.loading,
      _FollowPhase.confirm => _FollowFace.confirm,
      null when !following => _FollowFace.follow,
      null when _hovered && _armed => _FollowFace.unfollow,
      null => _FollowFace.following,
    };
    final primary =
        face == _FollowFace.follow ||
        face == _FollowFace.loading ||
        face == _FollowFace.confirm;
    final ink = primary
        ? colors.primaryForeground
        : face == _FollowFace.unfollow
        ? colors.destructive
        : colors.foreground;
    final inherited = DefaultTextStyle.of(context).style;
    final glyphIndex = switch (face) {
      _FollowFace.follow => 0.0,
      _FollowFace.confirm || _FollowFace.following => 1.0,
      _FollowFace.unfollow => 2.0,
      _FollowFace.loading => 0.0,
    };

    final glyph = SizedBox.square(
      dimension: 16,
      child: MicroSwitch(
        id: face == _FollowFace.loading ? 'spinner' : 'mark',
        face: (progress) {
          final inner = face == _FollowFace.loading
              ? MicroSpinner(color: ink, size: 16)
              : MicroTween(
                  target: glyphIndex,
                  motion: beuiSpringSwap,
                  reduce: reduce,
                  // The check draws itself in when it comes out of the spinner.
                  // Each stroke has its own clock: source `DRAW.delay` is 40ms,
                  // and the second stroke starts 80ms after the first.
                  builder: (context, index) => MicroTween(
                    from: 0,
                    target: 1,
                    animateOnMount: face == _FollowFace.confirm,
                    delay: const Duration(milliseconds: 40),
                    motion: _drawMotion,
                    reduce: reduce,
                    builder: (context, first) => MicroTween(
                      from: 0,
                      target: 1,
                      animateOnMount: face == _FollowFace.confirm,
                      delay: const Duration(milliseconds: 120),
                      motion: _drawMotion,
                      reduce: reduce,
                      builder: (context, second) => MicroGlyph(
                        paths: _morph(index),
                        strokeColor: ink,
                        strokeWidth: 2.5,
                        progress: [first, second],
                      ),
                    ),
                  ),
                );
          return _glyphSwap(progress, reduce, inner);
        },
      ),
    );

    final labelKey = switch (face) {
      _FollowFace.follow => 'follow',
      _FollowFace.following => 'following',
      _FollowFace.unfollow => 'unfollow',
      _FollowFace.loading || _FollowFace.confirm => null,
    };
    // The label is padded with spaces, so the gap morphs with the letters, and
    // an empty label folds the pill into a true circle.
    final label = labelKey == null ? '' : ' ${t(labelKey)} ';

    final name = widget.name;
    return MicroPressable(
      label: name == null ? t('follow') : t('followName', {'name': name}),
      toggled: following,
      enabled: !widget.disabled,
      borderRadius: BorderRadius.circular(999),
      pressScale: 0.95,
      onHoverChanged: (value) => setState(() {
        _hovered = value;
        if (!value) _armed = true;
      }),
      onActivate: _toggle,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.ease,
        height: 32,
        // Constant 8px padding: with the label folded away, the pill is a 32px
        // circle around the 16px glyph.
        // No alignment: it would stretch to a loose parent's full width.
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: primary
              ? (_hovered
                    ? colors.primary.withValues(alpha: 0.9)
                    : colors.primary)
              : face == _FollowFace.unfollow
              ? colors.destructive.withValues(alpha: 0.05)
              : null,
          border: Border.all(
            color: primary
                ? colors.primary
                : face == _FollowFace.unfollow
                ? colors.destructive.withValues(alpha: 0.4)
                : colors.border,
          ),
          borderRadius: BorderRadius.circular(999),
        ),
        child: AnimatedDefaultTextStyle(
          duration: const Duration(milliseconds: 200),
          curve: Curves.ease,
          style: inherited.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: ink,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [glyph, BeuiTextMorph(label)],
          ),
        ),
      ),
    );
  }
}

/// The two strokes of the glyph at [index] (0 to 2), interpolated point by
/// point, as paths.
List<Path> _morph(double index) {
  final clamped = index.clamp(0.0, 2.0);
  final from = clamped.floor().clamp(0, 1);
  final fraction = clamped - from;
  final start = _glyphs[from];
  final end = _glyphs[from + 1];
  return [
    for (var stroke = 0; stroke < 2; stroke++)
      microLine([
        for (var point = 0; point < 2; point++)
          Offset.lerp(start[stroke][point], end[stroke][point], fraction)!,
      ]),
  ];
}

/// The glyph swap: in from 0.6 and blurred, out the same way.
Widget _glyphSwap(double progress, bool reduce, Widget child) {
  final p = progress.clamp(0.0, 1.0);
  final scale = reduce ? 1.0 : 0.6 + 0.4 * p;
  // Always wrapped, with a zero blur once settled: a wrapper that comes and
  // goes would remount the glyph, and with it any stroke that is drawing.
  final swapped = ImageFiltered(
    imageFilter: microBlur(reduce ? 0 : 3 * (1 - p)),
    child: Transform.scale(scale: scale, child: child),
  );
  return Opacity(
    opacity: p,
    child: Center(child: swapped),
  );
}
