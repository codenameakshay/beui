import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../locale/beui_locale.dart';
import '../../sound/sound_provider.dart';
import '../../sound/sounds.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/icons.dart';
import '../../tokens/motion.dart';
import '../_engine.dart';
import '../_focus_ring.dart';
import '../digit_swap.dart';
import '_micro_button.dart';

/// English strings for [BeuiReactionPicker]. Override per instance with `labels`, or
/// app-wide with `BeuiLocaleProvider` under the `ReactionPicker` namespace.
const beuiReactionPickerMessages = <String, String>{
  'react': 'Add reaction',
  'reacted': 'Reacted with {reaction}',
  'reactions': 'Reactions',
  'like': 'Like',
  'love': 'Love',
  'haha': 'Haha',
  'fire': 'Fire',
  'party': 'Party',
};

// The tray: 36px options, a 2px gap, 4px padding and a 1px border.
const _trayHeight = 46.0;
const _optionSize = 36.0;
const _optionSlot = 38.0;
const _trayInset = 5.0;
// The point the tray grows out of: the middle of the trigger's icon, 20px in
// and, past the 8px gap, half the trigger's height away.
const _trayOriginX = 20.0;
const _trayOriginGap = 26.0;

/// The tray's width around [count] options.
double _trayWidthFor(int count) =>
    2 * _trayInset + math.max(1, count) * _optionSlot - 2;
// The gap between the tray and the trigger, and the screen margin it keeps.
const _gap = 8.0;
const _margin = 8.0;
// Each option rises into the tray a beat after the one before it.
const _stagger = 0.035;
const _rise = 12.0;
// The catch: the icon lands squashed and wobbles back to shape.
const _landScale = 1.15;
const _squashX = 1.3;
const _squashY = 0.78;
const _liftScale = 1.25;
const _catchSeconds = 0.5;

const _riseSpring = SpringMotion(
  SpringDescription(mass: 0.6, stiffness: 520, damping: 22),
);
const _hoverSpring = SpringMotion(
  SpringDescription(mass: 0.5, stiffness: 600, damping: 26),
);
const _blobSpring = SpringMotion(
  SpringDescription(mass: 0.6, stiffness: 520, damping: 34),
);
const _revealSpring = SpringMotion(
  SpringDescription(mass: 0.8, stiffness: 340, damping: 32),
);
const _panelSpring = SpringMotion(
  SpringDescription(mass: 0.5, stiffness: 420, damping: 40),
);
const _jellySpring = SpringMotion(
  SpringDescription(mass: 0.6, stiffness: 620, damping: 14),
);
const _popInSpring = SpringMotion(
  SpringDescription(mass: 0.55, stiffness: 460, damping: 30),
);
const _out = CurvedMotion(Duration(milliseconds: 140), beuiEaseOut);
const _blobFade = CurvedMotion(Duration(milliseconds: 140), beuiEaseOut);
const _chipFade = CurvedMotion(Duration(milliseconds: 120), beuiEaseOut);
const _panelFadeIn = CurvedMotion(Duration(milliseconds: 120), beuiEaseOut);
const _optionFade = CurvedMotion(Duration(milliseconds: 120), beuiEaseOut);

/// One reaction: a choice in the tray, and how it looks when picked.
class BeuiReaction {
  /// Creates a reaction.
  const BeuiReaction({
    required this.id,
    required this.label,
    required this.icon,
    required this.color,
    this.tint,
  });

  /// Unique key, used as the picker's value.
  final String id;

  /// Name shown above the reaction on hover, and used as its accessible name.
  final String label;

  /// The icon in the tray. It flies to the trigger once picked. It takes its
  /// colour from [color] when it has none of its own.
  final Widget icon;

  /// The icon's colour, and the colour of the sparks.
  final Color color;

  /// The trigger's text colour while this reaction is picked. Defaults to
  /// [color].
  final Color? tint;
}

/// The sparks thrown from the trigger's icon on each catch. Eight of them,
/// alternating far and near, as the source.
class _Spark {
  const _Spark(this.x, this.y, this.size, this.delay);

  final double x;
  final double y;
  final double size;
  final double delay;
}

final List<_Spark> _sparks = [
  for (var i = 0; i < 8; i++)
    () {
      final angle = (i / 8) * math.pi * 2;
      final far = i.isEven;
      final distance = far ? 18.0 : 13.0;
      return _Spark(
        math.cos(angle) * distance,
        math.sin(angle) * distance,
        far ? 4 : 3,
        far ? 0 : 0.04,
      );
    }(),
];

class _SparkPainter extends CustomPainter {
  _SparkPainter(this.progress, this.color) : super(repaint: progress);

  final Animation<double> progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    if (t >= 1) return;
    final centre = size.center(Offset.zero);
    for (final spark in _sparks) {
      // [t] is the burst's progress; each spark runs its own span from its
      // delay.
      final local = (t - spark.delay / _catchSeconds).clamp(0.0, 1.0);
      final eased = beuiEaseOut.transform(local);
      final opacity = microKeyframe(local, const [0, 1, 0]);
      canvas.drawCircle(
        centre + Offset(spark.x * eased, spark.y * eased),
        spark.size / 2,
        Paint()..color = color.withValues(alpha: color.a * opacity),
      );
    }
  }

  @override
  bool shouldRepaint(_SparkPainter oldDelegate) => oldDelegate.color != color;
}

/// The tray's clip: it opens from a circle over the icon to the full pill.
class _RevealClipper extends CustomClipper<Path> {
  const _RevealClipper(this.reveal);

  /// 1 is a circle over the icon, 0 is the full tray.
  final double reveal;

  @override
  Path getClip(Size size) {
    final width =
        size.width - (size.width - _trayHeight) * reveal.clamp(0.0, 1.0);
    return Path()..addRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, width, _trayHeight),
        const Radius.circular(_trayHeight / 2),
      ),
    );
  }

  @override
  bool shouldReclip(_RevealClipper oldClipper) => oldClipper.reveal != reveal;
}

/// A reaction in the air, and what the trigger showed before it was picked.
class _Flight {
  const _Flight({
    required this.reaction,
    required this.previous,
    required this.from,
    required this.to,
    required this.scale,
  });

  final BeuiReaction reaction;
  final BeuiReaction? previous;

  /// Centre of the picked option and of the trigger's icon, in tray space.
  final Offset from;
  final Offset to;

  /// 1.25 if the option was lifted when picked, otherwise 1.
  final double scale;
}

/// A reaction picker: a trigger that opens a tray of reactions. Hovering a
/// reaction lifts it and names it. The one picked arcs down onto the trigger,
/// which catches it with a pop and a burst of sparks in its colour.
///
/// The tray opens on hover and on long press, as well as on a tap or Enter.
/// Arrow keys move between reactions; Escape or a tap outside closes it. The
/// tray sits above the trigger, or below it when there is no room, and stays
/// inside the screen.
///
/// Controlled with [value] and [onValueChange], or uncontrolled with
/// [defaultValue]. Pass `controlled: true` when a null [value] means "no
/// reaction yet" rather than "uncontrolled".
class BeuiReactionPicker extends StatefulWidget {
  /// Creates a reaction picker.
  const BeuiReactionPicker({
    this.reactions,
    this.value,
    bool? controlled,
    this.defaultValue,
    this.onValueChange,
    this.count = 0,
    this.labels,
    this.sound = false,
    super.key,
  }) : controlled = controlled ?? value != null;

  /// The choices, in order. Null uses like, love, haha, fire and party.
  final List<BeuiReaction>? reactions;

  /// The viewer's reaction id, or null for none. See [controlled].
  final String? value;

  /// Whether [value] is the whole truth, null included. Defaults to true when
  /// [value] is given; otherwise the picker keeps its own from [defaultValue].
  final bool controlled;

  /// The initial reaction id when uncontrolled. Default: null.
  final String? defaultValue;

  /// Called with the picked reaction id, or null when the same one is picked
  /// again.
  final ValueChanged<String?>? onValueChange;

  /// Reactions from everyone else. The viewer's own is added on top.
  final int count;

  /// Overrides for built-in strings, keyed as in `ReactionPicker`.
  final Map<String, String>? labels;

  /// Plays open and close swishes for the tray and a select on a pick. Off by
  /// default.
  final bool sound;

  @override
  State<BeuiReactionPicker> createState() => _BeuiReactionPickerState();
}

class _OpenIntent extends Intent {
  const _OpenIntent();
}

class _PressIntent extends Intent {
  const _PressIntent();
}

class _DismissIntent extends Intent {
  const _DismissIntent();
}

class _BeuiReactionPickerState extends State<BeuiReactionPicker>
    with TickerProviderStateMixin {
  final Object _group = Object();
  final LayerLink _link = LayerLink();
  final OverlayPortalController _portal = OverlayPortalController(
    debugLabel: 'BeuiReactionPicker',
  );
  final GlobalKey _triggerKey = GlobalKey();
  final GlobalKey _trayKey = GlobalKey();
  final GlobalKey _triggerIconKey = GlobalKey();
  final Map<String, GlobalKey> _optionIconKeys = {};
  final Map<String, FocusNode> _optionFocus = {};
  final FocusNode _triggerFocus = FocusNode(debugLabel: 'reaction trigger');
  String? _internal;
  // The reactions last built, the built-in ones included.
  List<BeuiReaction> _shown = const [];
  bool _closing = false;
  String? _active;
  _Flight? _flight;
  int _catches = 0;
  bool _trayMounted = false;
  bool _trayBelow = false;
  bool _hovered = false;
  // What the last frame showed as lifted. A move from one option to the next
  // reports the exit before the enter, so [_active] is already null by then.
  String? _shownActive;
  bool _openedByHover = false;
  bool _focusOnOpen = false;
  bool _reduce = false;
  Offset _trayOffset = Offset.zero;
  Timer? _hoverClose;

  // Created in initState: a controller first read in dispose would build a
  // ticker on an unmounted element.
  // The tray's reveal: 1 is a circle over the icon, 0 is open.
  late final SingleMotionController _reveal;
  // The tray's entrance, 0 to 1: scale and rise on a spring.
  late final SingleMotionController _panel;
  late final SingleMotionController _panelFade;
  // The hover blob glides between reactions, stretching with its speed.
  late final SingleMotionController _blob;
  late final AnimationController _flightTime;
  late final AnimationController _catchTime;

  String? get _value => widget.controlled ? widget.value : _internal;

  @override
  void initState() {
    super.initState();
    _reveal = SingleMotionController(
      motion: _out,
      vsync: this,
      initialValue: 1,
    );
    _panel = SingleMotionController(
      motion: _panelSpring,
      vsync: this,
      initialValue: 0,
    );
    _panelFade = SingleMotionController(
      motion: _panelFadeIn,
      vsync: this,
      initialValue: 0,
    );
    _blob = SingleMotionController(
      motion: _blobSpring,
      vsync: this,
      initialValue: 0,
    );
    _flightTime = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 460),
      value: 1,
    );
    _catchTime = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
      value: 1,
    );
    _internal = widget.defaultValue;
    _flightTime.addStatusListener((status) {
      if (status != AnimationStatus.completed || !mounted) return;
      setState(() => _flight = null);
      if (!_trayMounted) _portal.hide();
      _bumpCatch();
    });
  }

  @override
  void dispose() {
    _hoverClose?.cancel();
    _reveal.dispose();
    _panel.dispose();
    _panelFade.dispose();
    _blob.dispose();
    _flightTime.dispose();
    _catchTime.dispose();
    _triggerFocus.dispose();
    for (final node in _optionFocus.values) {
      node.dispose();
    }
    super.dispose();
  }

  static BeuiReaction? _find(List<BeuiReaction> reactions, String? id) {
    if (id == null) return null;
    for (final reaction in reactions) {
      if (reaction.id == id) return reaction;
    }
    return null;
  }

  FocusNode _nodeFor(String id) =>
      _optionFocus.putIfAbsent(id, () => FocusNode(debugLabel: id));

  GlobalKey _iconKeyFor(String id) =>
      _optionIconKeys.putIfAbsent(id, GlobalKey.new);

  int _indexOf(List<BeuiReaction> reactions, String? id) =>
      reactions.indexWhere((r) => r.id == id);

  int _startIndex(List<BeuiReaction> reactions) {
    final index = _indexOf(reactions, _value);
    return index < 0 ? 0 : index;
  }

  /// Places the tray above the trigger, or below it when there is no room, and
  /// slides it sideways so it stays inside the screen.
  void _placeTray() {
    final box = _triggerKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final origin = box.localToGlobal(Offset.zero);
    final screen = MediaQuery.sizeOf(context);
    final width = _trayWidthFor(_shown.length);
    var left = origin.dx;
    if (left + width > screen.width - _margin) {
      left = screen.width - _margin - width;
    }
    if (left < _margin) left = _margin;
    final above = origin.dy - _gap - _trayHeight >= _margin;
    _trayBelow = !above;
    final top = above
        ? origin.dy - _gap - _trayHeight
        : origin.dy + box.size.height + _gap;
    _trayOffset = Offset(left - origin.dx, top - origin.dy);
  }

  /// Open, and not on its way out: a tray that is closing can open again.
  bool get _isOpen => _trayMounted && !_closing;

  void _open({bool byHover = false, bool byKeyboard = false}) {
    if (_isOpen) return;
    final reopening = _trayMounted;
    if (!reopening) _placeTray();
    _reduce = MediaQuery.disableAnimationsOf(context);
    beuiPlaySound(context, BeuiSounds.open, enabled: widget.sound);
    _portal.show();
    setState(() {
      _trayMounted = true;
      _closing = false;
      _openedByHover = byHover;
      _focusOnOpen = byKeyboard;
    });
    if (_reduce) {
      _reveal.value = 0;
      _panel.value = 1;
      _panelFade.value = 1;
    } else {
      _reveal.motion = _revealSpring;
      unawaited(_reveal.animateTo(0));
      _panel.motion = _panelSpring;
      if (!reopening) _panel.value = 0;
      unawaited(_panel.animateTo(1));
      _panelFade.motion = _panelFadeIn;
      if (!reopening) _panelFade.value = 0;
      unawaited(_panelFade.animateTo(1));
    }
    if (byKeyboard) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_focusOnOpen) return;
        _focusOnOpen = false;
        final reactions = _shown;
        if (reactions.isEmpty) return;
        _nodeFor(reactions[_startIndex(reactions)].id).requestFocus();
      });
    }
  }

  void _close({bool focusTrigger = false, bool silent = false}) {
    if (!_isOpen) return;
    final focusWasInTray = _optionFocus.values.any((node) => node.hasFocus);
    if (!silent) {
      beuiPlaySound(context, BeuiSounds.close, enabled: widget.sound);
    }
    setState(() {
      _active = null;
      _closing = true;
    });
    if (focusTrigger || focusWasInTray) _triggerFocus.requestFocus();
    _reduce = MediaQuery.disableAnimationsOf(context);
    if (_reduce) {
      _reveal.value = 1;
      _panel.value = 0;
      _panelFade.value = 0;
      _finishClose();
      return;
    }
    _reveal.motion = _out;
    unawaited(_reveal.animateTo(1));
    _panel.motion = _out;
    unawaited(_panel.animateTo(0).then((_) => _finishClose(), onError: (_) {}));
    _panelFade.motion = _out;
    unawaited(_panelFade.animateTo(0));
  }

  /// Removes the tray once it has closed, unless it was reopened meanwhile.
  void _finishClose() {
    if (!mounted || !_closing || _panel.value > 0.001) return;
    setState(() => _trayMounted = false);
    if (_flight == null) _portal.hide();
  }

  void _dismiss() {
    _hoverClose?.cancel();
    _close();
  }

  void _onTapOutside() {
    if (_isOpen) _dismiss();
  }

  void _hoverEnterTrigger() {
    _hoverClose?.cancel();
    if (!_isOpen) _open(byHover: true);
  }

  void _hoverExit() {
    if (_active != null) setState(() => _active = null);
    if (!_isOpen || !_openedByHover) return;
    _hoverClose?.cancel();
    _hoverClose = Timer(const Duration(milliseconds: 150), () {
      if (mounted && _openedByHover) _close();
    });
  }

  void _onTrigger() {
    // A press focuses the trigger, as a button does, so Escape reaches it.
    _triggerFocus.requestFocus();
    if (_isOpen) {
      // A tap after a hover-open keeps the tray open rather than closing it.
      if (_openedByHover) {
        setState(() => _openedByHover = false);
      } else {
        _dismiss();
      }
      return;
    }
    _open();
  }

  void _hover(String id, List<BeuiReaction> reactions) {
    final index = _indexOf(reactions, id);
    if (_reduce || _shownActive == null) {
      _blob.value = index * _optionSlot;
    } else {
      unawaited(_blob.animateTo(index * _optionSlot));
    }
    setState(() => _active = id);
  }

  void _unhover(String id) {
    if (_active != id) return;
    setState(() => _active = null);
  }

  void _pick(BeuiReaction reaction, List<BeuiReaction> reactions) {
    final previous = _value;
    final next = reaction.id == previous ? null : reaction.id;
    beuiPlaySound(
      context,
      BeuiSounds.select,
      enabled: widget.sound,
      pitch: next == null ? 0.85 : 1.1,
    );
    _reduce = MediaQuery.disableAnimationsOf(context);
    // Measure both ends now, while the tray is still laid out.
    final path = next == null || _reduce ? null : _measureFlight(reaction);
    if (path != null) {
      _portal.show();
      setState(() {
        _flight = _Flight(
          reaction: reaction,
          previous: _find(reactions, previous),
          from: path.$1,
          to: path.$2,
          scale: _active == reaction.id ? _liftScale : 1,
        );
      });
      _flightTime.forward(from: 0);
    } else if (next != null) {
      _bumpCatch();
    }
    if (!widget.controlled) setState(() => _internal = next);
    widget.onValueChange?.call(next);
    _close(focusTrigger: true, silent: true);
  }

  /// The option's icon and the trigger's icon, as centres in tray space.
  (Offset, Offset)? _measureFlight(BeuiReaction reaction) {
    final tray = _trayKey.currentContext?.findRenderObject();
    final source = _optionIconKeys[reaction.id]?.currentContext
        ?.findRenderObject();
    final target = _triggerIconKey.currentContext?.findRenderObject();
    if (tray is! RenderBox || source is! RenderBox || target is! RenderBox) {
      return null;
    }
    final origin = tray.localToGlobal(Offset.zero);
    final from = source.localToGlobal(source.size.center(Offset.zero)) - origin;
    final to = target.localToGlobal(target.size.center(Offset.zero)) - origin;
    return (from, to);
  }

  /// A catch: the trigger pops, and the sparks fly unless motion is reduced.
  void _bumpCatch() {
    setState(() => _catches++);
    if (!_reduce) _catchTime.forward(from: 0);
  }

  KeyEventResult _onTrayKey(KeyEvent event, List<BeuiReaction> reactions) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      _dismiss();
      return KeyEventResult.handled;
    }
    String? focused;
    for (final entry in _optionFocus.entries) {
      if (entry.value.hasFocus) focused = entry.key;
    }
    final index = _indexOf(reactions, focused);
    if (index < 0) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter ||
        event.logicalKey == LogicalKeyboardKey.space) {
      _pick(reactions[index], reactions);
      return KeyEventResult.handled;
    }
    final step = event.logicalKey == LogicalKeyboardKey.arrowRight
        ? 1
        : event.logicalKey == LogicalKeyboardKey.arrowLeft
        ? -1
        : 0;
    if (step == 0) return KeyEventResult.ignored;
    final next =
        reactions[(index + step + reactions.length) % reactions.length];
    _nodeFor(next.id).requestFocus();
    return KeyEventResult.handled;
  }

  List<BeuiReaction> _defaultReactions(BuildContext context, BeuiTranslator t) {
    // The picked text is 600 on light and 400 on dark, as the source's tints.
    final dark =
        BeuiColors.resolve(context).background.computeLuminance() < 0.5;
    Color tint(Color light, Color darkColor) => dark ? darkColor : light;
    return [
      BeuiReaction(
        id: 'like',
        label: t('like'),
        icon: const Icon(LucideIcons.thumbs_up, size: 20),
        color: const Color(0xFF0EA5E9),
        tint: tint(const Color(0xFF0284C7), const Color(0xFF38BDF8)),
      ),
      BeuiReaction(
        id: 'love',
        label: t('love'),
        icon: const Icon(LucideIcons.heart, size: 20),
        color: const Color(0xFFF43F5E),
        tint: tint(const Color(0xFFE11D48), const Color(0xFFFB7185)),
      ),
      BeuiReaction(
        id: 'haha',
        label: t('haha'),
        // The closest face glyph in flutter_lucide 1.63, which has no `laugh`.
        icon: const Icon(LucideIcons.face_grinning, size: 20),
        color: const Color(0xFFF59E0B),
        tint: tint(const Color(0xFFD97706), const Color(0xFFFBBF24)),
      ),
      BeuiReaction(
        id: 'fire',
        label: t('fire'),
        icon: const Icon(LucideIcons.flame, size: 20),
        color: const Color(0xFFF97316),
        tint: tint(const Color(0xFFEA580C), const Color(0xFFFB923C)),
      ),
      BeuiReaction(
        id: 'party',
        label: t('party'),
        icon: const Icon(LucideIcons.party_popper, size: 20),
        color: const Color(0xFF10B981),
        tint: tint(const Color(0xFF059669), const Color(0xFF34D399)),
      ),
    ];
  }

  /// The icon in the trigger: a caught reaction lands squashed and wobbles
  /// back; the empty smiley settles in from above.
  Widget _iconFace(BeuiReaction? reaction, double progress, bool reduce) {
    if (reaction == null) {
      return Opacity(
        opacity: progress.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, -6 * (1 - progress)),
          child: Transform.scale(
            scale: 0.5 + 0.5 * progress,
            child: const Icon(LucideIcons.face_slightly_smiling_plus, size: 20),
          ),
        ),
      );
    }
    final squashX = _landScale * _squashX;
    final squashY = _landScale * _squashY;
    return Opacity(
      opacity: reduce ? progress.clamp(0.0, 1.0) : 1,
      child: Transform.scale(
        scaleX: reduce ? 1 : squashX + (1 - squashX) * progress,
        scaleY: reduce ? 1 : squashY + (1 - squashY) * progress,
        child: IconTheme.merge(
          data: IconThemeData(color: reaction.color, size: 20),
          child: reaction.icon,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = BeuiTranslator.of(
      context,
      'ReactionPicker',
      beuiReactionPickerMessages,
      widget.labels,
    );
    _reduce = MediaQuery.disableAnimationsOf(context);
    final colors = BeuiColors.resolve(context);
    final reactions = _shown =
        widget.reactions ?? _defaultReactions(context, t);
    _shownActive = _active;
    final value = _value;
    final chosen = _find(reactions, value);
    // While a reaction is in the air, the trigger still shows what it had.
    final flight = _flight;
    final shown = flight != null ? flight.previous : chosen;
    final total = widget.count + (value != null ? 1 : 0);

    final trigger = MicroPressable(
      label: chosen != null
          ? t('reacted', {'reaction': chosen.label})
          : t('react'),
      pressScale: 0.94,
      focusNode: _triggerFocus,
      borderRadius: BorderRadius.circular(999),
      onHoverChanged: (hovered) {
        setState(() => _hovered = hovered);
        if (hovered) {
          _hoverEnterTrigger();
        } else {
          _hoverExit();
        }
      },
      onActivate: _onTrigger,
      extraShortcuts: const {
        SingleActivator(LogicalKeyboardKey.arrowUp): _OpenIntent(),
        // Pressing by key also moves focus in, which a tap does not.
        SingleActivator(LogicalKeyboardKey.enter): _PressIntent(),
        SingleActivator(LogicalKeyboardKey.space): _PressIntent(),
        SingleActivator(LogicalKeyboardKey.escape): _DismissIntent(),
      },
      extraActions: {
        _OpenIntent: CallbackAction<Intent>(
          onInvoke: (_) {
            if (!_isOpen) _open(byKeyboard: true);
            return null;
          },
        ),
        _PressIntent: CallbackAction<Intent>(
          onInvoke: (_) {
            if (_isOpen) {
              _onTrigger();
            } else {
              _open(byKeyboard: true);
            }
            return null;
          },
        ),
        // Escape closes an open tray even while focus is still on the trigger.
        _DismissIntent: CallbackAction<Intent>(
          onInvoke: (_) {
            if (_isOpen) _dismiss();
            return null;
          },
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onLongPress: () {
          if (!_isOpen) _open();
        },
        child: Container(
          key: _triggerKey,
          height: 36,
          padding: const EdgeInsets.only(left: 10, right: 14),
          decoration: BoxDecoration(
            color: shown == null
                ? (_hovered ? colors.muted.withValues(alpha: 0.6) : null)
                : shown.color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: shown == null
                  ? colors.border
                  : shown.color.withValues(alpha: 0.3),
            ),
          ),
          child: DefaultTextStyle.merge(
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: shown == null
                  ? (_hovered ? colors.foreground : colors.mutedForeground)
                  : (shown.tint ?? shown.color),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox.square(
                  key: _triggerIconKey,
                  dimension: 20,
                  child: Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.center,
                    children: [
                      if (_catches > 0 && !_reduce && chosen != null)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: AnimatedBuilder(
                              animation: _catchTime,
                              builder: (context, _) => CustomPaint(
                                painter: _SparkPainter(
                                  _catchTime,
                                  chosen.color,
                                ),
                              ),
                            ),
                          ),
                        ),
                      MicroSwitch(
                        id:
                            '${shown?.id ?? 'none'}-'
                            '${shown != null ? _catches : 0}',
                        enter: shown != null ? _jellySpring : _popInSpring,
                        exit: _out,
                        face: (p) => _iconFace(shown, p, _reduce),
                        leave: (p) => Opacity(
                          opacity: p.clamp(0.0, 1.0),
                          child: Transform.translate(
                            offset: Offset(0, 6 * (1 - p)),
                            child: Transform.scale(
                              scale: 0.8 + 0.2 * p,
                              child: shown == null
                                  ? const SizedBox.shrink()
                                  : IconTheme.merge(
                                      data: IconThemeData(
                                        color: shown.color,
                                        size: 20,
                                      ),
                                      child: shown.icon,
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (total > 0) ...[
                  const SizedBox(width: 6),
                  BeuiDigitSwap(
                    value: total,
                    direction: value != null
                        ? BeuiDigitSwapDirection.up
                        : BeuiDigitSwapDirection.down,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );

    return OverlayPortal(
      controller: _portal,
      overlayChildBuilder: (context) => _buildOverlay(
        reactions: reactions,
        value: value,
        colors: colors,
        t: t,
      ),
      child: CompositedTransformTarget(
        link: _link,
        child: TapRegion(
          groupId: _group,
          onTapOutside: (_) => _onTapOutside(),
          child: trigger,
        ),
      ),
    );
  }

  Widget _buildOverlay({
    required List<BeuiReaction> reactions,
    required String? value,
    required BeuiColors colors,
    required BeuiTranslator t,
  }) {
    final flight = _flight;
    final width = _trayWidthFor(reactions.length);
    return CompositedTransformFollower(
      link: _link,
      showWhenUnlinked: false,
      offset: _trayOffset,
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: width,
          height: _trayHeight,
          child: TapRegion(
            groupId: _group,
            child: MouseRegion(
              onEnter: (_) => _hoverClose?.cancel(),
              onExit: (_) => _hoverExit(),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  if (_trayMounted)
                    Focus(
                      canRequestFocus: false,
                      skipTraversal: true,
                      onKeyEvent: (node, event) => _onTrayKey(event, reactions),
                      child: Semantics(
                        container: true,
                        label: t('reactions'),
                        child: _TrayBody(
                          key: _trayKey,
                          reactions: reactions,
                          value: value,
                          colors: colors,
                          reduce: _reduce,
                          reveal: _reveal,
                          panel: _panel,
                          panelFade: _panelFade,
                          blob: _blob,
                          active: _active,
                          startIndex: _startIndex(reactions),
                          closing: _closing,
                          width: width,
                          below: _trayBelow,
                          flying: flight?.reaction.id,
                          focusFor: _nodeFor,
                          iconKeyFor: _iconKeyFor,
                          onHover: (id) => _hover(id, reactions),
                          onBlur: _unhover,
                          onPick: (reaction) => _pick(reaction, reactions),
                        ),
                      ),
                    ),
                  if (flight != null)
                    _FlightView(
                      key: ValueKey(flight.reaction.id),
                      flight: flight,
                      time: _flightTime,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The tray's body: the reveal-clipped pill with the blob and the options, and
/// the name chips above the lifted option.
class _TrayBody extends StatelessWidget {
  const _TrayBody({
    required this.reactions,
    required this.value,
    required this.colors,
    required this.reduce,
    required this.reveal,
    required this.panel,
    required this.panelFade,
    required this.blob,
    required this.active,
    required this.startIndex,
    required this.closing,
    required this.width,
    required this.below,
    required this.flying,
    required this.focusFor,
    required this.iconKeyFor,
    required this.onHover,
    required this.onBlur,
    required this.onPick,
    super.key,
  });

  final List<BeuiReaction> reactions;
  final String? value;
  final BeuiColors colors;
  final bool reduce;
  final SingleMotionController reveal;
  final SingleMotionController panel;
  final SingleMotionController panelFade;
  final SingleMotionController blob;
  final String? active;
  final int startIndex;
  final bool closing;
  final double width;

  /// Whether the tray hangs under the trigger, for want of room above it.
  final bool below;

  /// The reaction in the air, whose place in the tray is empty meanwhile.
  final String? flying;
  final FocusNode Function(String id) focusFor;
  final GlobalKey Function(String id) iconKeyFor;
  final ValueChanged<String> onHover;
  final ValueChanged<String> onBlur;
  final ValueChanged<BeuiReaction> onPick;

  @override
  Widget build(BuildContext context) {
    final activeIndex = reactions.indexWhere((r) => r.id == active);
    return AnimatedBuilder(
      animation: Listenable.merge([reveal, panel, panelFade, blob]),
      builder: (context, _) {
        final entrance = panel.value;
        final body = SizedBox(
          width: width,
          height: _trayHeight,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // The pill: it opens from a circle over the icon.
              ClipPath(
                clipper: _RevealClipper(reveal.value),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.background,
                    border: Border.all(color: colors.border),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      _Blob(
                        x: blob.value,
                        visible: active != null,
                        colors: colors,
                        velocity: blob.velocity,
                        reduce: reduce,
                      ),
                      Positioned(
                        left: _trayInset,
                        top: _trayInset,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var i = 0; i < reactions.length; i++) ...[
                              if (i > 0) const SizedBox(width: 2),
                              _Option(
                                index: i,
                                reaction: reactions[i],
                                picked: reactions[i].id == value,
                                lifted: active == reactions[i].id && !reduce,
                                near:
                                    !reduce &&
                                    activeIndex != -1 &&
                                    (i - activeIndex).abs() == 1,
                                reduce: reduce,
                                focus: focusFor(reactions[i].id),
                                iconKey: iconKeyFor(reactions[i].id),
                                onHover: () => onHover(reactions[i].id),
                                flying: reactions[i].id == flying,
                                onBlur: () => onBlur(reactions[i].id),
                                onPick: () => onPick(reactions[i]),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // The name rides above the lifted reaction, outside the pill.
              for (var i = 0; i < reactions.length; i++)
                _Chip(
                  left: _trayInset + i * _optionSlot,
                  label: reactions[i].label,
                  // The source clips the chip with the tray until it is open.
                  lifted:
                      active == reactions[i].id &&
                      !reduce &&
                      reveal.value < 0.02,
                ),
            ],
          ),
        );
        // The tray scales and rises in on its spring, and fades on its curve.
        return Opacity(
          opacity: panelFade.value.clamp(0.0, 1.0),
          child: Transform.translate(
            // In from 8px, out to 6px, as the source does.
            offset: Offset(0, reduce ? 0 : (closing ? 6 : 8) * (1 - entrance)),
            child: Transform.scale(
              scale: reduce ? 1 : 0.85 + 0.15 * entrance,
              // Out of the button's icon, and back into it.
              alignment: Alignment.topLeft,
              origin: Offset(
                _trayOriginX,
                below ? -_trayOriginGap : _trayHeight + _trayOriginGap,
              ),
              child: body,
            ),
          ),
        );
      },
    );
  }
}

/// The hover blob, gliding under the lifted reaction and stretching with its
/// speed.
class _Blob extends StatelessWidget {
  const _Blob({
    required this.x,
    required this.visible,
    required this.colors,
    required this.velocity,
    required this.reduce,
  });

  final double x;
  final bool visible;
  final BeuiColors colors;
  final double velocity;
  final bool reduce;

  @override
  Widget build(BuildContext context) {
    final stretch = reduce
        ? 1.0
        : 1.0 + math.min<double>(velocity.abs() / 2200, 0.45);
    final squash = 1 - (stretch - 1) * 0.35;
    return Positioned(
      left: _trayInset + x,
      top: _trayInset,
      child: IgnorePointer(
        child: MicroTween(
          target: visible ? 1 : 0,
          motion: _blobFade,
          builder: (context, opacity) => Opacity(
            opacity: opacity.clamp(0.0, 1.0),
            child: Transform(
              alignment: Alignment.center,
              transform: Matrix4.diagonal3Values(stretch, squash, 1.0),
              child: SizedBox.square(
                dimension: _optionSize,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.muted,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The name above the lifted reaction, fading and rising with it.
class _Chip extends StatelessWidget {
  const _Chip({required this.left, required this.label, required this.lifted});

  final double left;
  final String label;
  final bool lifted;

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    return Positioned(
      left: left,
      top: -25,
      width: _optionSize,
      height: 20,
      // The option already says its name. Without this the chip's text joins the
      // tray's own label.
      child: ExcludeSemantics(
        child: IgnorePointer(
          child: MicroTween(
            target: lifted ? 1 : 0,
            motion: lifted ? _hoverSpring : _chipFade,
            builder: (context, v) => Opacity(
              opacity: v.clamp(0.0, 1.0),
              child: Transform.translate(
                offset: Offset(0, 4 * (1 - v)),
                child: OverflowBox(
                  maxWidth: 160,
                  child: Center(
                    child: Container(
                      height: 20,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      decoration: BoxDecoration(
                        color: colors.background,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: colors.border),
                      ),
                      // A width factor, not an alignment, which would stretch it.
                      child: Center(
                        widthFactor: 1,
                        child: Text(
                          label,
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: colors.foreground,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One reaction in the tray. It rises in with a stagger, lifts and grows under
/// the pointer, and leans its neighbours in a little, as a dock does.
class _Option extends StatelessWidget {
  const _Option({
    required this.index,
    required this.reaction,
    required this.picked,
    required this.lifted,
    required this.near,
    required this.reduce,
    required this.focus,
    required this.iconKey,
    required this.flying,
    required this.onHover,
    required this.onBlur,
    required this.onPick,
  });

  final int index;
  final BeuiReaction reaction;
  final bool picked;
  final bool lifted;
  final bool near;
  final bool reduce;
  final FocusNode focus;
  final GlobalKey iconKey;
  final bool flying;
  final VoidCallback onHover;
  final VoidCallback onBlur;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final delay = reduce
        ? Duration.zero
        : Duration(microseconds: (index * _stagger * 1e6).round());
    // The icon's targets: lifted by 6 and grown to 1.25; leaning in as a
    // neighbour, 2 and 1.08; at rest, neither.
    final lift = lifted ? -6.0 : (near ? -2.0 : 0.0);
    final grow = lifted ? _liftScale : (near ? 1.08 : 1.0);

    final icon = MicroTween(
      target: lift,
      motion: _hoverSpring,
      reduce: reduce,
      builder: (context, dy) => MicroTween(
        target: grow,
        motion: _hoverSpring,
        reduce: reduce,
        builder: (context, scale) => KeyedSubtree(
          key: iconKey,
          child: Transform.translate(
            offset: Offset(0, dy),
            child: Transform.scale(
              scale: scale,
              child: SizedBox.square(
                dimension: 20,
                child: IconTheme.merge(
                  data: IconThemeData(color: reaction.color, size: 20),
                  child: reaction.icon,
                ),
              ),
            ),
          ),
        ),
      ),
    );

    return MouseRegion(
      onEnter: (_) => onHover(),
      child: Focus(
        focusNode: focus,
        onFocusChange: (hasFocus) {
          if (hasFocus) {
            onHover();
          } else {
            onBlur();
          }
        },
        child: Semantics(
          button: true,
          label: reaction.label,
          enabled: true,
          toggled: picked,
          onTap: onPick,
          // The tap is described here, so the gesture adds no second action.
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onPick,
            child: SizedBox(
              width: _optionSize,
              height: _optionSize,
              child: MicroTween(
                from: 0,
                target: 1,
                animateOnMount: true,
                motion: _optionFade,
                delay: delay,
                builder: (context, opacity) => MicroTween(
                  from: _rise,
                  target: 0,
                  animateOnMount: true,
                  motion: _riseSpring,
                  delay: delay,
                  builder: (context, offsetY) => Opacity(
                    opacity: opacity.clamp(0.0, 1.0),
                    child: Transform.translate(
                      offset: Offset(0, offsetY),
                      child: BeuiFocusRing(
                        focused: focus.hasFocus,
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: picked ? colors.muted : null,
                          ),
                          // The copy in the air takes over from it.
                          child: Visibility.maintain(
                            visible: !flying,
                            child: icon,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The picked reaction arcing down onto the trigger: across on one curve, up
/// and then down on another, tipping back on the way up.
class _FlightView extends StatelessWidget {
  const _FlightView({required this.flight, required this.time, super.key});

  final _Flight flight;
  final AnimationController time;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: time,
      builder: (context, _) {
        final t = time.value;
        final x = ui.lerpDouble(
          flight.from.dx,
          flight.to.dx,
          beuiEaseInOut.transform(t),
        )!;
        final peak = math.min(flight.from.dy, flight.to.dy) - 18;
        final y = microKeyframe(
          t,
          [flight.from.dy, peak, flight.to.dy],
          times: const [0, 0.4, 1],
          curves: const [beuiEaseOut, beuiEaseIn],
        );
        final scale = microKeyframe(
          t,
          [flight.scale, 1.4, _landScale],
          times: const [0, 0.4, 1],
          curves: const [beuiEaseOut, beuiEaseIn],
        );
        final turn = microKeyframe(
          t,
          [0, -12, 0],
          times: const [0, 0.4, 1],
          curves: const [beuiEaseOut, beuiEaseInOut],
        );
        return Positioned(
          left: x - _optionSize / 2,
          top: y - _optionSize / 2,
          child: IgnorePointer(
            child: Transform.rotate(
              angle: turn * math.pi / 180,
              child: Transform.scale(
                scale: scale,
                child: SizedBox.square(
                  dimension: _optionSize,
                  child: Center(
                    child: IconTheme.merge(
                      data: IconThemeData(
                        color: flight.reaction.color,
                        size: 20,
                      ),
                      child: flight.reaction.icon,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
