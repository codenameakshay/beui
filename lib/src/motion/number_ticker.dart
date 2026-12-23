import 'dart:async';
import 'dart:ui' show FontFeature, ImageFilter;

import 'package:flutter/widgets.dart';

import '../locale/beui_locale.dart';
import '../tokens/motion.dart';
import '_engine.dart';
import '_number_ticker_format.dart';
import '_scroll_geometry.dart';

/// A slot-machine number — the Flutter port of beUI's `number-ticker`.
///
/// Each digit is its own column holding the glyphs 0–9 stacked vertically and
/// clipped to one digit's height; the column rolls vertically to the target
/// digit like an odometer. The clip/slot mechanic mirrors
/// `lib/src/motion/text_cascade.dart`.
///
/// The roll rides an [EASE_OUT][beuiEaseOut] curve over [duration] (source
/// default `0.9s`), driven through `motor` — matching the source's
/// `transition: { duration, ease: EASE_OUT }` exactly, not a spring overshoot
/// (an odometer must never bounce past its number). Every column starts at `0`
/// (the source's `initial: y 0`) and holds there until the ticker **arms**: on
/// mount, or — with [startOnView] (the source default) — once 60% of the
/// widget is visible in the nearest enclosing scrollable. On arming the digits
/// roll in staggered left-to-right by [stagger]; once that reveal has played,
/// live value changes roll every digit immediately (a per-digit delay on live
/// updates reads as lag — the source's `entered` gate).
///
/// With [blur] true, each roll carries a fixed-window blur — `blur(10px) →
/// blur(0)` over `min(duration × 0.75, 320ms)`, the source's transition — so
/// the sharpening is time-based, not tied to how far the column happens to
/// travel.
///
/// Reduced motion snaps every digit straight to its target with no roll or
/// blur.
class BeuiNumberTicker extends StatefulWidget {
  /// Creates a number ticker. Changing [value] rolls the affected digits.
  const BeuiNumberTicker({
    required this.value,
    this.pad,
    this.duration = const Duration(milliseconds: 900),
    this.stagger = const Duration(milliseconds: 40),
    this.prefix,
    this.suffix,
    this.blur = false,
    this.locale = false,
    this.startOnView = true,
    this.animateOnMount = true,
    this.decimals = 0,
    this.format,
    this.formatNumber,
    this.style,
    super.key,
  }) : assert(
         locale is bool || locale is String,
         'locale is a bool or a BCP 47 tag',
       );

  /// The current value, rounded to [decimals] places before display.
  final num value;

  /// Fractional places retained by the built-in formatter (default `0`).
  /// Negative values use zero places. Built-in formatting supports 0–100;
  /// custom [formatNumber] callbacks are not subject to that output limit.
  final int decimals;

  /// Left-pad the formatted digits to this width with leading zeros.
  final int? pad;

  /// Per-digit roll duration (source `duration`, default `0.9s`).
  final Duration duration;

  /// Entrance stagger between digits (source `stagger`, default `0.04s`).
  final Duration stagger;

  /// Optional leading text (e.g. a currency symbol). Not animated.
  final String? prefix;

  /// Optional trailing text. Not animated.
  final String? suffix;

  /// Add a small blur during digit rolls (source `blur`).
  final bool blur;

  /// Insert locale group separators (thousands commas). `true` uses the
  /// [BeuiLocaleProvider]'s `formatNumber` when one is set, and en-US grouping
  /// otherwise. A BCP 47 tag, such as `'de-DE'`, pins the locale. Flutter core
  /// has no locale-aware grouping, so a tag is honoured through [formatNumber]
  /// and otherwise groups the en-US way.
  ///
  /// Source `locale: boolean | string`. Must be a `bool` or a `String`.
  final Object locale;

  /// Hold the entrance until 60% of the ticker is visible in the nearest
  /// enclosing scrollable (source `startOnView`, default true; `amount: 0.6`,
  /// once only). Without an enclosing scrollable the ticker counts as visible
  /// and arms on the first layout.
  final bool startOnView;

  /// Play the roll on first mount (source `animateOnMount`, default true). Set
  /// false to show the first value as it is and roll only on later changes,
  /// such as a slider-driven price.
  final bool animateOnMount;

  /// Legacy integer formatter, retained for compatibility.
  ///
  /// It takes precedence over built-in formatting and deliberately ignores
  /// [decimals]. When both custom formatters are provided, [formatNumber] wins.
  /// Non-finite values throw [ArgumentError] on this integer-only path.
  final String Function(int value)? format;

  /// Custom formatter receiving the value rounded with the source's
  /// multiply/`Math.round`/divide rule. Takes precedence over [format] and
  /// built-in locale/fixed formatting.
  /// NaN and infinities pass through this callback. Very large [decimals]
  /// can overflow the source rounding factor and supply NaN.
  final String Function(num roundedValue)? formatNumber;

  /// Text style. Falls back to the ambient [DefaultTextStyle].
  final TextStyle? style;

  @override
  State<BeuiNumberTicker> createState() => _BeuiNumberTickerState();
}

class _BeuiNumberTickerState extends State<BeuiNumberTicker>
    with ScrollGeometryMixin {
  // Source `useInView(..., { amount: 0.6 })`.
  static const double _inViewAmount = 0.6;

  // Whether the entrance has been triggered (mount, or in-view arming). Until
  // then every digit column holds at 0 — the source's gated `animate`. Without
  // animateOnMount the digits are armed from the start and show their value.
  late bool _armed = !widget.startOnView || !widget.animateOnMount;

  // Whether the staggered entrance reveal has already played. After it has,
  // live value changes roll every digit with no per-digit delay (source).
  late bool _entered = !widget.animateOnMount;
  Timer? _enterTimer;

  // The locale provider's number formatter, read in didChangeDependencies so
  // the formatting path never touches a context (the arming callbacks run
  // outside build).
  BeuiNumberFormatter? _localeFormat;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _localeFormat = BeuiLocaleProvider.maybeOf(context)?.formatNumber;
    // The reveal window needs the formatted text, so it starts here rather
    // than in initState.
    if (_armed && !_entered) _startEnterWindow();
    // startOnView needs an enclosing scrollable to measure against; without
    // one the widget counts as fully visible — arm on the first layout.
    if (!_armed && Scrollable.maybeOf(context) == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _arm();
      });
    }
  }

  @override
  void onScrollGeometryChanged() {
    if (_armed) return;
    if ((visibleFraction ?? 0) >= _inViewAmount) _arm();
  }

  void _arm() {
    if (_armed) return;
    setState(() => _armed = true);
    _startEnterWindow();
  }

  /// The stagger is a one-shot entrance flourish; a single timer drops the
  /// per-digit delay once the reveal window has passed.
  void _startEnterWindow() {
    if (_entered || _enterTimer != null) return;
    final String text;
    try {
      text = _format();
    } catch (_) {
      // Invalid input: build reports it. Nothing to time here.
      return;
    }
    final total = widget.duration + widget.stagger * (text.length - 1);
    _enterTimer = Timer(total, () {
      if (mounted) setState(() => _entered = true);
    });
  }

  @override
  void dispose() {
    _enterTimer?.cancel();
    super.dispose();
  }

  String _format() {
    final s = beuiFormatTickerNumber(
      value: widget.value,
      decimals: widget.decimals,
      locale: widget.locale,
      legacyFormat: widget.format,
      formatNumber: widget.formatNumber,
      contextFormat: _localeFormat,
    );
    final pad = widget.pad;
    return pad != null ? s.padLeft(pad, '0') : s;
  }

  @override
  Widget build(BuildContext context) {
    final resolved = DefaultTextStyle.of(context).style.merge(widget.style);
    final features = resolved.fontFeatures ?? const <FontFeature>[];
    final style = resolved.copyWith(
      fontFeatures: [
        if (!features.any((feature) => feature.feature == 'tnum'))
          const FontFeature.tabularFigures(),
        ...features,
      ],
    );
    final reduce = MediaQuery.disableAnimationsOf(context);
    final text = _format();

    final children = <Widget>[];
    if (widget.prefix != null) {
      children.add(Text(widget.prefix!, style: style));
    }

    // Key each digit slot by place value (position from the right) so a
    // changing digit keeps its identity and rolls to the new value instead of
    // remounting from 0 — the source's `g-${len-1-i}` keying.
    final chars = text.characters.toList();
    for (var i = 0; i < chars.length; i++) {
      final char = chars[i];
      final place = chars.length - 1 - i;
      final digit = int.tryParse(char);
      if (digit == null) {
        // Non-digit (comma, sign, decimal): render statically.
        children.add(
          Text(char, key: ValueKey('sep-$place-$char'), style: style),
        );
      } else {
        children.add(
          _Digit(
            key: ValueKey('d-$place'),
            digit: digit,
            // Entrance only: `delay = entered ? 0 : i * stagger` (source).
            delay: (reduce || _entered) ? Duration.zero : widget.stagger * i,
            duration: widget.duration,
            blur: widget.blur,
            reduce: reduce,
            armed: reduce || _armed,
            animateOnMount: widget.animateOnMount,
            style: style,
          ),
        );
      }
    }

    if (widget.suffix != null) {
      children.add(Text(widget.suffix!, style: style));
    }

    return Semantics(
      label: '${widget.prefix ?? ''}$text${widget.suffix ?? ''}',
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          // A number reads left to right in every language.
          textDirection: TextDirection.ltr,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: children,
        ),
      ),
    );
  }
}

/// One digit column: glyphs 0–9 stacked vertically, clipped to a single digit's
/// height, translated to bring the target digit into the window.
///
/// The column rests at `0` (source `initial`) until [armed], then rolls to
/// [digit] once its entrance [delay] has elapsed — the source's per-digit
/// `delay: i * stagger`, wired into a release [Timer] here because motor
/// motions carry no delay of their own. Each roll (re)starts the fixed
/// blur window.
class _Digit extends StatefulWidget {
  const _Digit({
    required this.digit,
    required this.delay,
    required this.duration,
    required this.blur,
    required this.reduce,
    required this.armed,
    required this.animateOnMount,
    required this.style,
    super.key,
  });

  final int digit;
  final Duration delay;
  final Duration duration;
  final bool blur;
  final bool reduce;
  final bool armed;
  final bool animateOnMount;
  final TextStyle style;

  @override
  State<_Digit> createState() => _DigitState();
}

class _DigitState extends State<_Digit> {
  // Source DIGIT_HEIGHT_EM 1.1 — the slot is 1.1× the font size tall.
  static const double _heightEm = 1.1;
  // Source `blur(10px)`; also the library's motion-blur budget cap.
  static final double _maxBlurSigma = beuiBlurSigma(10);

  Timer? _releaseTimer;

  // Whether the entrance delay has elapsed and the column may leave 0.
  late bool _released = widget.armed && widget.delay == Duration.zero;

  // Roll bookkeeping for the blur window: [_prevTarget] is where the column
  // was last told to sit; each change is a new roll and bumps [_rollGen],
  // which re-keys (restarts) the blur's fixed time window.
  // Without animateOnMount a digit starts on its own value: no roll, no blur.
  late int _prevTarget = widget.animateOnMount ? 0 : widget.digit;
  int _rollGen = 0;

  // The blur comes, restarts and goes around the roll. The key keeps the roll
  // itself running, or each of those would start it over from 0.
  final GlobalKey _rollKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _scheduleRelease();
  }

  @override
  void didUpdateWidget(_Digit old) {
    super.didUpdateWidget(old);
    if (widget.armed && !old.armed) _scheduleRelease();
  }

  void _scheduleRelease() {
    if (!widget.armed || _released) return;
    if (widget.delay == Duration.zero) {
      _released = true;
      return;
    }
    _releaseTimer?.cancel();
    _releaseTimer = Timer(widget.delay, () {
      if (mounted) setState(() => _released = true);
    });
  }

  @override
  void dispose() {
    _releaseTimer?.cancel();
    super.dispose();
  }

  /// The fixed blur window — the source's dedicated filter transition:
  /// `duration: min(duration * 0.75, 0.32)`.
  Duration get _blurWindow {
    final ms = (widget.duration.inMilliseconds * 0.75).round();
    return Duration(milliseconds: ms < 320 ? ms : 320);
  }

  @override
  Widget build(BuildContext context) {
    final fontSize = widget.style.fontSize ?? 14;
    final scaler = MediaQuery.textScalerOf(context);
    final slot = scaler.scale(fontSize) * _heightEm;
    final digitStyle = widget.style.copyWith(
      height: 1,
      leadingDistribution: TextLeadingDistribution.even,
    );
    final zero = TextPainter(
      text: TextSpan(text: '0', style: digitStyle),
      textDirection: Directionality.of(context),
      textScaler: scaler,
      locale: Localizations.maybeLocaleOf(context),
    )..layout();
    final width = zero.width;
    zero.dispose();

    Widget column(double y) {
      return Transform.translate(
        offset: Offset(0, -y * slot),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var n = 0; n < 10; n++)
              SizedBox(
                height: slot,
                child: Center(
                  child: Text(
                    '$n',
                    style: digitStyle,
                    maxLines: 1,
                    softWrap: false,
                  ),
                ),
              ),
          ],
        ),
      );
    }

    Widget slotBox(Widget child) => SizedBox(
      width: width,
      height: slot,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Source's invisible in-flow digit supplies the baseline independently
          // of the translated column. Even leading matches CSS line boxes.
          Opacity(
            opacity: 0,
            child: Text(
              '${widget.digit}',
              style: digitStyle.copyWith(height: _heightEm),
              maxLines: 1,
              softWrap: false,
            ),
          ),
          Positioned.fill(
            child: ClipRect(
              child: OverflowBox(
                alignment: Alignment.topCenter,
                maxHeight: double.infinity,
                child: Align(alignment: Alignment.topCenter, child: child),
              ),
            ),
          ),
        ],
      ),
    );

    // Reduced motion: jump straight to the target digit, no roll, no blur.
    if (widget.reduce) {
      return slotBox(column(widget.digit.toDouble()));
    }

    // Where the column should sit: held at 0 until released (source
    // `initial: y 0` + gated animate), then the live digit.
    final target = _released ? widget.digit : 0;
    if (target != _prevTarget) {
      // A new roll starts this frame — restart the blur window. (Derived
      // bookkeeping on this State, not a setState: the build consuming it is
      // already running.)
      _prevTarget = target;
      _rollGen++;
    }

    // The roll: an EASE_OUT curve over `duration`, driven through motor. Spring
    // tokens would overshoot — an odometer must settle exactly on its number —
    // so this mirrors the source's `{ duration, ease: EASE_OUT }` tween.
    Widget digitRoll = SingleMotionBuilder(
      key: _rollKey,
      value: target.toDouble(),
      from: widget.animateOnMount ? 0 : widget.digit.toDouble(),
      motion: motionFor(
        context,
        CurvedMotion(widget.duration, beuiEaseOut),
        isMovement: true,
      ),
      builder: (context, y, _) => slotBox(column(y)),
    );

    if (widget.blur && _rollGen > 0) {
      // Fixed-window blur riding the roll: sigma 5 → 0 over the window, eased
      // like the roll; re-keyed per roll so a live update re-blurs.
      digitRoll = TweenAnimationBuilder<double>(
        key: ValueKey(_rollGen),
        tween: Tween(begin: 1.0, end: 0.0),
        duration: _blurWindow,
        curve: beuiEaseOut,
        child: digitRoll,
        builder: (context, t, child) {
          final sigma = t * _maxBlurSigma;
          if (sigma <= 0.05) return child!;
          return ImageFiltered(
            imageFilter: ImageFilter.blur(
              sigmaX: sigma,
              sigmaY: sigma,
              tileMode: TileMode.decal,
            ),
            child: child,
          );
        },
      );
    }

    return digitRoll;
  }
}
