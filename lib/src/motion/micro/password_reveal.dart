import 'dart:async';
import 'dart:math' as math;

// TextField is the one Material widget the field is built on; the rest of
// the widgets come from widgets.dart.
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart' show TextField;
import 'package:flutter/widgets.dart';

import '../../locale/beui_locale.dart';
import '../../sound/sound_provider.dart';
import '../../sound/sounds.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/motion.dart';
import '../_engine.dart';
import '../_focus_ring.dart';
import '../tooltip.dart';
import '_micro_button.dart';

/// English strings for [BeuiPasswordReveal]. Override per instance with `labels`, or
/// app-wide with `BeuiLocaleProvider` under the `PasswordReveal` namespace.
const beuiPasswordRevealMessages = <String, String>{
  'password': 'Password',
  'show': 'Show password',
  'hide': 'Hide password',
};

const _fieldHeight = 36.0;
const _padLeft = 14.0;
const _padRight = 40.0;
const _fontSize = 14.0;

// The reveal walks left to right: each dot bursts and its letter drops in on
// a bouncy spring, the start times spread so the word lands within ~0.35s.
const _revealStep = 0.035;
const _revealSpan = 0.3;
// Hiding walks right to left and runs quicker, so masking never lags.
const _hideStep = 0.018;
const _hideSpan = 0.14;
// Letters land with a visible bounce: well under critical damping, so each
// one overshoots its line once and settles.
const _letterSpring = SpringMotion(
  SpringDescription(mass: 0.6, stiffness: 520, damping: 13),
);
// Dots pop back in with the same character, a touch stiffer so masking still
// reads as quick.
const _dotSpring = SpringMotion(
  SpringDescription(mass: 0.5, stiffness: 640, damping: 15),
);
const _burst = CurvedMotion(Duration(milliseconds: 200), beuiEaseOut);
const _quick = CurvedMotion(Duration(milliseconds: 120), beuiEaseOut);
// The lids morph between open and shut on an underdamped spring, so the eye
// snaps open with a little overshoot.
const _lidSpring = SpringMotion(
  SpringDescription(mass: 0.6, stiffness: 480, damping: 17),
);
const _pupilSpring = SpringMotion(
  SpringDescription(mass: 0.5, stiffness: 600, damping: 14),
);
// How far the pupil can look from centre, in units of the 24-unit icon: wider
// than tall, so it stays inside the almond. It reaches the edge once the
// pointer is [_lookReach] px away.
const _lookX = 2.8;
const _lookY = 1.6;
const _lookReach = 160.0;

/// Lucide-style eye, drawn exactly as the source's lids, pupil and lashes.
final _lashes = [
  (const Offset(6, 15.3), const Offset(4.6, 17.8)),
  (const Offset(12, 16.8), const Offset(12, 19.6)),
  (const Offset(18, 15.3), const Offset(19.4, 17.8)),
];

/// One run of the reveal or mask, started by a toggle and ended when it has
/// played out or the text changes.
class _Run {
  const _Run({required this.id, required this.reveal, required this.text});

  final int id;
  final bool reveal;
  final String text;
}

List<String> _glyphs(String text) => [
  for (final rune in text.runes) String.fromCharCode(rune),
];

/// A password field with a show and hide toggle. The eye morphs as it switches:
/// hiding drops the upper lid shut and fans out lashes, showing springs it open
/// and the pupil pops back and glances at the text. Revealing bursts each
/// masked dot and bounces its letter in, left to right; hiding squashes the
/// letters back into dots, right to left, a little faster.
///
/// It is a real text field, so selection, the caret, paste, autofill, IME input
/// and the obscured semantics all come from Flutter. The animation plays on a
/// layer above the field, which is transparent while it runs, and it never
/// moves the caret.
///
/// Controlled with [visible] and [onVisibleChange], or uncontrolled with
/// [defaultVisible]. The text is held in [controller], or in an internal one.
class BeuiPasswordReveal extends StatefulWidget {
  /// Creates a password field.
  const BeuiPasswordReveal({
    this.controller,
    this.focusNode,
    this.visible,
    this.defaultVisible = false,
    this.onVisibleChange,
    this.onChanged,
    this.autofillHints = const [AutofillHints.password],
    this.labels,
    this.sound = false,
    this.disabled = false,
    this.autofocus = false,
    super.key,
  });

  /// The text. Null uses an internal controller.
  final TextEditingController? controller;

  /// Focus for the field. Null uses an internal node.
  final FocusNode? focusNode;

  /// Whether the password shows as plain text, for controlled use. Null when
  /// uncontrolled.
  final bool? visible;

  /// Whether it starts shown when uncontrolled. Default: false.
  final bool defaultVisible;

  /// Called with the next state when the eye is pressed.
  final ValueChanged<bool>? onVisibleChange;

  /// Called with the text on every edit.
  final ValueChanged<String>? onChanged;

  /// Autofill hints for the field. Default: the password hint.
  final Iterable<String>? autofillHints;

  /// Overrides for built-in strings, keyed as in `PasswordReveal`.
  final Map<String, String>? labels;

  /// Plays a glassy reveal on show and a light tap on hide. Off by default.
  final bool sound;

  /// Blocks input and dims the field. Default: false.
  final bool disabled;

  /// Focuses the field when it first appears.
  final bool autofocus;

  @override
  State<BeuiPasswordReveal> createState() => _BeuiPasswordRevealState();
}

class _BeuiPasswordRevealState extends State<BeuiPasswordReveal>
    with TickerProviderStateMixin {
  TextEditingController? _ownText;
  FocusNode? _ownFocus;
  late TextEditingController _listened;
  late FocusNode _focusNode;
  late bool _visibleInternal = widget.defaultVisible;
  // The visibility the eye and the run were last set for.
  late bool _shown = widget.visible ?? _visibleInternal;
  bool _reduce = false;
  bool _focused = false;
  bool _hovered = false;
  _Run? _run;
  int _runId = 0;
  double _available = 0;
  int _token = 0;
  final List<Timer> _timers = [];
  final GlobalKey _eyeKey = GlobalKey();

  // Created in initState: a controller first read in dispose would build a
  // ticker on an unmounted element.
  late final SingleMotionController _lid;
  late final SingleMotionController _pupilScale;
  late final SingleMotionController _pupilOpacity;
  late final SingleMotionController _lookXc;
  late final SingleMotionController _lookYc;
  late final List<SingleMotionController> _lashP;
  late final List<SingleMotionController> _lashO;

  // Made on demand: an owner may take its controller back at any time.
  TextEditingController get _text => widget.controller ?? _ownText!;

  FocusNode get _focus => _focusNode;

  @override
  void initState() {
    super.initState();
    _lid = SingleMotionController(
      motion: _lidSpring,
      vsync: this,
      initialValue: _shown ? 1 : 0,
    );
    _pupilScale = SingleMotionController(
      motion: _pupilSpring,
      vsync: this,
      initialValue: _shown ? 1 : 0,
    );
    _pupilOpacity = SingleMotionController(
      motion: _quick,
      vsync: this,
      initialValue: _shown ? 1 : 0,
    );
    _lookXc = SingleMotionController(
      motion: beuiSpringMouse,
      vsync: this,
      initialValue: 0,
    );
    _lookYc = SingleMotionController(
      motion: beuiSpringMouse,
      vsync: this,
      initialValue: 0,
    );
    _lashP = [
      for (var i = 0; i < 3; i++)
        SingleMotionController(
          motion: _quick,
          vsync: this,
          initialValue: _shown ? 0 : 1,
        ),
    ];
    _lashO = [
      for (var i = 0; i < 3; i++)
        SingleMotionController(
          motion: _quick,
          vsync: this,
          initialValue: _shown ? 0 : 1,
        ),
    ];
    _ownText = widget.controller == null ? TextEditingController() : null;
    _listened = _text;
    _listened.addListener(_onTextChanged);
    _ownFocus = widget.focusNode == null ? FocusNode() : null;
    _focusNode = widget.focusNode ?? _ownFocus!;
    _focusNode.addListener(_onFocusChanged);
    // The pupil follows the pointer anywhere on the page, not only over the
    // field.
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
  }

  void _onPointer(PointerEvent event) {
    if (event is! PointerHoverEvent && event is! PointerMoveEvent) return;
    if (event.kind == PointerDeviceKind.touch) return;
    _lookAtPointer(event.position);
  }

  @override
  void didUpdateWidget(BeuiPasswordReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller == null) {
      _ownText ??= TextEditingController.fromValue(_listened.value);
    }
    if (!identical(_listened, _text)) {
      _listened.removeListener(_onTextChanged);
      _listened = _text;
      _listened.addListener(_onTextChanged);
    }
    if (!identical(oldWidget.focusNode, widget.focusNode)) {
      _focusNode.removeListener(_onFocusChanged);
      _focusNode = widget.focusNode ?? (_ownFocus ??= FocusNode());
      _focusNode.addListener(_onFocusChanged);
      _focused = _focusNode.hasFocus;
    }
    final visible = widget.visible;
    if (visible != null && visible != _shown) _applyVisible(visible);
  }

  @override
  void dispose() {
    _token++;
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    _listened.removeListener(_onTextChanged);
    _focusNode.removeListener(_onFocusChanged);
    for (final timer in _timers) {
      timer.cancel();
    }
    _ownText?.dispose();
    _ownFocus?.dispose();
    _lid.dispose();
    _pupilScale.dispose();
    _pupilOpacity.dispose();
    _lookXc.dispose();
    _lookYc.dispose();
    for (final controller in [..._lashP, ..._lashO]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _onTextChanged() {
    if (!mounted) return;
    if (_focus.hasFocus) _glanceAtCaret();
    // An edit ends the run for good, even if the same text is typed again.
    if (_run?.text != _text.text) _run = null;
    setState(() {});
  }

  void _onFocusChanged() {
    if (!mounted) return;
    setState(() => _focused = _focus.hasFocus);
  }

  Future<void> _sleep(Duration delay, int token, void Function() then) async {
    final done = Completer<void>();
    _timers.add(
      Timer(delay, () {
        if (!done.isCompleted) done.complete();
      }),
    );
    await done.future;
    if (mounted && token == _token) then();
  }

  /// Whether the eye follows the caret or the pointer right now.
  bool get _follow => _shown && !_reduce && !widget.disabled;

  void _glanceAtCaret() {
    if (!_follow) {
      unawaited(_lookXc.animateTo(0));
      unawaited(_lookYc.animateTo(0));
      return;
    }
    final length = _text.text.length;
    final selection = _text.selection;
    final ratio = length == 0
        ? 0.0
        : (selection.isValid ? selection.end : length) / length;
    // Along the text to the left: far left at the start, near centre at the end.
    final target = -_lookX + (_lookX - 0.6) * ratio;
    unawaited(_lookXc.animateTo(target));
    unawaited(_lookYc.animateTo(0));
  }

  void _lookAtPointer(Offset global) {
    if (!_follow) return;
    final box = _eyeKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final centre = box.localToGlobal(box.size.center(Offset.zero));
    final dx = global.dx - centre.dx;
    final dy = global.dy - centre.dy;
    final distance = Offset(dx, dy).distance;
    if (distance < 1) {
      unawaited(_lookXc.animateTo(0));
      unawaited(_lookYc.animateTo(0));
      return;
    }
    final reach = math.min(1.0, distance / _lookReach);
    unawaited(_lookXc.animateTo(dx / distance * _lookX * reach));
    unawaited(_lookYc.animateTo(dy / distance * _lookY * reach));
  }

  bool _fitsWidth(String text) {
    if (_available <= 0) return true;
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: _textStyle(BeuiColors.resolve(context)),
      ),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    return painter.width <= _available;
  }

  /// Plays the lids, pupil and lashes for [next], and starts a run over the
  /// letters where it can. Reduced motion jumps instead.
  void _applyVisible(bool next) {
    _shown = next;
    final token = ++_token;
    _reduce = MediaQuery.disableAnimationsOf(context);
    final text = _text.text;
    final glyphs = _glyphs(text);
    final plain =
        glyphs.isNotEmpty &&
        glyphs.every((c) => c.codeUnitAt(0) >= 0x20 && c.codeUnitAt(0) <= 0x7e);
    _run = !_reduce && plain && _fitsWidth(text)
        ? _Run(id: ++_runId, reveal: next, text: text)
        : null;

    if (_reduce) {
      _lid.value = next ? 1 : 0;
      _pupilScale.value = next ? 1 : 0;
      unawaited(_pupilOpacity.animateTo(next ? 1 : 0));
      for (var i = 0; i < 3; i++) {
        _lashP[i].value = next ? 0 : 1;
        _lashO[i].value = next ? 0 : 1;
      }
      unawaited(_lookXc.animateTo(0));
      unawaited(_lookYc.animateTo(0));
      return;
    }

    _lid.motion = _lidSpring;
    unawaited(_lid.animateTo(next ? 1 : 0));
    // Showing: the pupil pops back after the lid opens. Hiding: it shrinks as
    // the lid shuts.
    if (next) {
      _pupilScale.motion = _pupilSpring;
      _pupilOpacity.motion = _quick;
      unawaited(
        _sleep(const Duration(milliseconds: 80), token, () {
          unawaited(_pupilScale.animateTo(1));
          unawaited(_pupilOpacity.animateTo(1));
        }),
      );
    } else {
      _pupilScale.motion = _quick;
      _pupilOpacity.motion = _quick;
      unawaited(_pupilScale.animateTo(0));
      unawaited(_pupilOpacity.animateTo(0));
    }
    // Lashes fan out one by one once the lid has shut, and tuck away first on
    // the way open.
    for (var i = 0; i < 3; i++) {
      final delay = Duration(milliseconds: 100 + 40 * i);
      if (next) {
        _lashP[i].motion = _quick;
        _lashO[i].motion = _quick;
        unawaited(_lashP[i].animateTo(0));
        unawaited(_lashO[i].animateTo(0));
      } else {
        _lashP[i].motion = _burst;
        _lashO[i].motion = _quick;
        unawaited(
          _sleep(delay, token, () {
            unawaited(_lashP[i].animateTo(1));
            unawaited(_lashO[i].animateTo(1));
          }),
        );
      }
    }
  }

  void _toggle() {
    if (widget.disabled) return;
    final next = !(widget.visible ?? _visibleInternal);
    beuiPlaySound(
      context,
      next ? BeuiSounds.reveal : BeuiSounds.tap,
      enabled: widget.sound,
    );
    if (widget.visible == null) {
      setState(() => _visibleInternal = next);
      _applyVisible(next);
    }
    widget.onVisibleChange?.call(next);
  }

  TextStyle _textStyle(BeuiColors colors) => TextStyle(
    fontFamily: 'monospace',
    fontSize: _fontSize,
    height: 1.2,
    color: colors.foreground,
  );

  @override
  Widget build(BuildContext context) {
    final t = BeuiTranslator.of(
      context,
      'PasswordReveal',
      beuiPasswordRevealMessages,
      widget.labels,
    );
    _reduce = MediaQuery.disableAnimationsOf(context);
    final colors = BeuiColors.resolve(context);
    final disabled = widget.disabled;
    final visible = widget.visible ?? _visibleInternal;
    final baseStyle = _textStyle(colors);
    final text = _text.text;
    final run = _run;
    final active = run != null && run.text == text;

    final field = Semantics(
      label: t('password'),
      child: TextField(
        controller: _text,
        focusNode: _focus,
        enabled: !disabled,
        autofocus: widget.autofocus,
        obscureText: !visible,
        autofillHints: widget.autofillHints,
        enableSuggestions: false,
        autocorrect: false,
        smartDashesType: SmartDashesType.disabled,
        smartQuotesType: SmartQuotesType.disabled,
        textAlignVertical: TextAlignVertical.center,
        cursorColor: colors.foreground,
        style: active
            ? baseStyle.copyWith(color: const Color(0x00000000))
            : baseStyle,
        decoration: null,
        onChanged: widget.onChanged,
      ),
    );

    final eye = BeuiTooltip(
      content: Text(visible ? t('hide') : t('show')),
      child: MicroPressable(
        label: t('show'),
        toggled: visible,
        enabled: !disabled,
        dim: false,
        pressScale: 0.88,
        borderRadius: BorderRadius.circular(999),
        onHoverChanged: (value) => setState(() => _hovered = value),
        onActivate: _toggle,
        child: Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _hovered ? colors.muted.withValues(alpha: 0.6) : null,
          ),
          child: CustomPaint(
            key: _eyeKey,
            size: const Size.square(18),
            painter: _EyePainter(
              lid: _lid,
              pupilScale: _pupilScale,
              pupilOpacity: _pupilOpacity,
              lookX: _lookXc,
              lookY: _lookYc,
              lashP: _lashP,
              lashO: _lashO,
              color: _hovered ? colors.foreground : colors.mutedForeground,
            ),
          ),
        ),
      ),
    );

    return Opacity(
      opacity: disabled ? 0.5 : 1,
      child: LayoutBuilder(
        builder: (context, constraints) {
          _available =
              (constraints.hasBoundedWidth ? constraints.maxWidth : 240) -
              _padLeft -
              _padRight;
          return SizedBox(
            height: _fieldHeight,
            width: constraints.hasBoundedWidth ? constraints.maxWidth : 240,
            child: BeuiFocusRing(
              focused: _focused,
              borderRadius: BorderRadius.circular(999),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.background,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: colors.border),
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // A single line, centred vertically on the pill, and as
                    // wide as the text area. Obscured fields must be one line.
                    Positioned.fill(
                      left: _padLeft,
                      right: _padRight,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: SizedBox(width: double.infinity, child: field),
                      ),
                    ),
                    if (active)
                      Positioned.fill(
                        left: _padLeft,
                        right: _padRight,
                        child: IgnorePointer(
                          child: ExcludeSemantics(
                            child: _RunLayer(
                              key: ValueKey(run.id),
                              run: run,
                              style: baseStyle,
                              onDone: () {
                                if (mounted && _run?.id == run.id) {
                                  setState(() => _run = null);
                                }
                              },
                            ),
                          ),
                        ),
                      ),
                    Positioned(
                      right: 4,
                      top: 4,
                      bottom: 4,
                      child: Center(child: eye),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Draws the eye: two lids that morph point for point between open and shut,
/// the pupil, and three lashes that fan out as the lid closes.
class _EyePainter extends CustomPainter {
  _EyePainter({
    required this.lid,
    required this.pupilScale,
    required this.pupilOpacity,
    required this.lookX,
    required this.lookY,
    required this.lashP,
    required this.lashO,
    required this.color,
  }) : super(
         repaint: Listenable.merge([
           lid,
           pupilScale,
           pupilOpacity,
           lookX,
           lookY,
           ...lashP,
           ...lashO,
         ]),
       );

  final Animation<double> lid;
  final Animation<double> pupilScale;
  final Animation<double> pupilOpacity;
  final Animation<double> lookX;
  final Animation<double> lookY;
  final List<Animation<double>> lashP;
  final List<Animation<double>> lashO;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // The source's LID_*_OPEN and LID_SHUT, point for point: the control
    // heights move between them.
    final open = lid.value;
    double height(double openY, double shutY) => shutY + (openY - shutY) * open;
    final upper = Path()
      ..moveTo(1.5, 12)
      ..cubicTo(5, height(2.5, 17), 19, height(2.5, 17), 22.5, 12);
    final lower = Path()
      ..moveTo(1.5, 12)
      ..cubicTo(5, height(21.5, 17), 19, height(21.5, 17), 22.5, 12);
    canvas.drawPath(upper, stroke);
    canvas.drawPath(lower, stroke);

    // The pupil looks where it is told, and shrinks away as the lid shuts.
    final scale = pupilScale.value;
    if (pupilOpacity.value > 0 && scale > 0) {
      canvas.save();
      canvas.translate(12 + lookX.value, 12 + lookY.value);
      canvas.scale(scale);
      canvas.drawCircle(
        Offset.zero,
        3.4,
        Paint()
          ..color = color.withValues(
            alpha: color.a * pupilOpacity.value.clamp(0.0, 1.0),
          )
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      canvas.restore();
    }

    // Each lash grows from its root, and fades with its own progress.
    for (var i = 0; i < _lashes.length; i++) {
      final (from, to) = _lashes[i];
      final progress = lashP[i].value.clamp(0.0, 1.0);
      final opacity = lashO[i].value.clamp(0.0, 1.0);
      if (progress <= 0 || opacity <= 0) continue;
      canvas.drawLine(
        from,
        Offset.lerp(from, to, progress)!,
        Paint()
          ..color = color.withValues(alpha: color.a * opacity)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_EyePainter oldDelegate) => oldDelegate.color != color;
}

/// The reveal or mask, drawn letter by letter over the transparent field. Each
/// cell is as wide as its glyph, so the letters line up with the field's own
/// text. The layer moves glyphs only, never the caret.
class _RunLayer extends StatelessWidget {
  const _RunLayer({
    required this.run,
    required this.style,
    required this.onDone,
    super.key,
  });

  final _Run run;
  final TextStyle style;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final glyphs = _glyphs(run.text);
    final count = glyphs.length;
    final step = run.reveal
        ? math.min(_revealStep, _revealSpan / count)
        : math.min(_hideStep, _hideSpan / count);
    final lastIndex = run.reveal ? count - 1 : 0;
    final scaler = MediaQuery.textScalerOf(context);
    final painter = TextPainter(
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    );
    final height =
        (painter
              ..text = TextSpan(text: 'M', style: style)
              ..layout())
            .height;
    return ClipRect(
      child: Align(
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < count; i++)
              _RunCell(
                glyph: glyphs[i],
                scaler: scaler,
                style: style,
                height: height,
                reveal: run.reveal,
                // Characters run in order, so the cell index is a stable key.
                delay: Duration(
                  microseconds: ((run.reveal ? i : count - 1 - i) * step * 1e6)
                      .round(),
                ),
                onDone: i == lastIndex ? onDone : null,
              ),
          ],
        ),
      ),
    );
  }
}

/// One character of the run: its letter and its dot.
class _RunCell extends StatelessWidget {
  const _RunCell({
    required this.glyph,
    required this.scaler,
    required this.style,
    required this.height,
    required this.reveal,
    required this.delay,
    required this.onDone,
  });

  final String glyph;
  final TextScaler scaler;
  final TextStyle style;
  final double height;
  final bool reveal;
  final Duration delay;
  final VoidCallback? onDone;

  double _width(String text) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout();
    return painter.width;
  }

  @override
  Widget build(BuildContext context) {
    final cell = _width(glyph);
    final dot = _width('•');
    final width = math.max(cell, dot);
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          reveal
              // The letter drops in from above, small and soft, and bounces
              // onto its line. Blur and opacity run on short tweens so the
              // spring's overshoot never pushes them past their ends.
              ? MicroTween(
                  from: 0,
                  target: 1,
                  animateOnMount: true,
                  motion: _letterSpring,
                  delay: delay,
                  onSettled: onDone,
                  builder: (context, p) => MicroTween(
                    from: 0,
                    target: 1,
                    animateOnMount: true,
                    motion: _quick,
                    delay: delay,
                    builder: (context, opacity) => MicroTween(
                      from: 3,
                      target: 0,
                      animateOnMount: true,
                      motion: _burst,
                      delay: delay,
                      builder: (context, blur) => _Glyph(
                        glyph: glyph,
                        style: style,
                        width: width,
                        height: height,
                        scale: 0.4 + 0.6 * p,
                        dy: -7 * (1 - p),
                        opacity: opacity,
                        blur: blur,
                      ),
                    ),
                  ),
                )
              // Hiding squashes the letter flat into the baseline.
              : MicroTween(
                  from: 0,
                  target: 1,
                  animateOnMount: true,
                  motion: _quick,
                  delay: delay,
                  builder: (context, p) => _Glyph(
                    glyph: glyph,
                    style: style,
                    width: width,
                    height: height,
                    scaleY: 1 - 0.8 * p,
                    dy: 2 * p,
                    opacity: 1 - p,
                    blur: 2 * p,
                  ),
                ),
          reveal
              // The dot bursts outward as its letter lands.
              ? MicroTween(
                  from: 0,
                  target: 1,
                  animateOnMount: true,
                  motion: _burst,
                  delay: delay,
                  builder: (context, p) => _Dot(
                    style: style,
                    width: width,
                    height: height,
                    scale: 1 + 1.2 * p,
                    opacity: 1 - p,
                  ),
                )
              // The dot pops back in on a spring as the letter squashes away.
              : MicroTween(
                  from: 0,
                  target: 1,
                  animateOnMount: true,
                  motion: _dotSpring,
                  delay: delay + const Duration(milliseconds: 40),
                  onSettled: onDone,
                  builder: (context, p) => MicroTween(
                    from: 0,
                    target: 1,
                    animateOnMount: true,
                    motion: _quick,
                    delay: delay + const Duration(milliseconds: 40),
                    builder: (context, opacity) => _Dot(
                      style: style,
                      width: width,
                      height: height,
                      scale: p,
                      opacity: opacity,
                    ),
                  ),
                ),
        ],
      ),
    );
  }
}

/// A letter in its cell, scaled about its bottom centre, with its blur.
class _Glyph extends StatelessWidget {
  const _Glyph({
    required this.glyph,
    required this.style,
    required this.width,
    required this.height,
    required this.dy,
    required this.opacity,
    required this.blur,
    this.scale = 1,
    this.scaleY,
  });

  final String glyph;
  final TextStyle style;
  final double width;
  final double height;
  final double scale;
  final double? scaleY;
  final double dy;
  final double opacity;
  final double blur;

  @override
  Widget build(BuildContext context) {
    final sy = scaleY ?? scale;
    Widget child = Opacity(
      opacity: opacity.clamp(0.0, 1.0),
      child: Transform(
        alignment: Alignment.bottomCenter,
        transform: Matrix4.translationValues(0, dy, 0)
          ..scaleByDouble(scale, sy, 1, 1),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(glyph, style: style),
        ),
      ),
    );
    if (blur > 0.01) {
      child = ImageFiltered(imageFilter: microBlur(blur), child: child);
    }
    return SizedBox(width: width, height: height, child: child);
  }
}

/// The masking dot of a cell, centred in it.
class _Dot extends StatelessWidget {
  const _Dot({
    required this.style,
    required this.width,
    required this.height,
    required this.scale,
    required this.opacity,
  });

  final TextStyle style;
  final double width;
  final double height;
  final double scale;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: Center(
        child: Opacity(
          opacity: opacity.clamp(0.0, 1.0),
          child: Transform.scale(
            scale: scale,
            child: Text('•', style: style),
          ),
        ),
      ),
    );
  }
}
