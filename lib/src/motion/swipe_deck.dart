/// A stack of cards to swipe left or right, like a discovery app.
///
/// Port of `components/motion/swipe-deck.tsx`. The top card follows a sideways
/// drag and tilts from where it was grabbed; past [BeuiSwipeDeck.threshold],
/// or on a fast flick, it flies off with its release speed. The cards behind
/// lean forward as the drag goes and glide into place once it leaves. Undo
/// brings the last card back in from the side it left.
///
/// Only sideways drags reach the deck. A vertical drag belongs to the page the
/// deck sits in, so the card does not lift or rubber-band vertically.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter/widgets.dart';

import '../locale/beui_locale.dart';
import '../sound/sound_provider.dart';
import '../sound/sounds.dart';
import '../theme/beui_colors.dart';
import '../tokens/icons.dart';
import '../tokens/motion.dart';
import '_announcer.dart';
import '_engine.dart';
import 'micro/_micro_button.dart';
import 'tooltip.dart';

/// English strings for [BeuiSwipeDeck]. Override any of them with `labels`.
///
/// `{label}`, `{index}` and `{count}` are filled in.
const Map<String, String> beuiSwipeDeckMessages = {
  'label': 'Card deck',
  'card': 'Card {index} of {count}',
  'left': 'Pass',
  'right': 'Like',
  'undo': 'Undo',
  'swipedLeft': 'Passed on {label}',
  'swipedRight': 'Liked {label}',
  'restored': 'Brought back {label}',
  'empty': 'No more cards',
};

/// The side a card was swiped to.
enum BeuiSwipeDirection {
  /// Swiped to the left: passed.
  left,

  /// Swiped to the right: liked.
  right,
}

/// One card in a [BeuiSwipeDeck].
abstract interface class BeuiSwipeDeckItem {
  /// Unique key for the card, also used in [BeuiSwipeDecision.id].
  String get id;

  /// Accessible name for the card, used in announcements such as "Liked {label}".
  String get label;
}

/// A swipe that was made: which card, and the side it went to.
@immutable
class BeuiSwipeDecision {
  /// Creates a decision for the card [id].
  const BeuiSwipeDecision({required this.id, required this.direction});

  /// The [BeuiSwipeDeckItem.id] of the swiped card.
  final String id;

  /// Which way the card was swiped.
  final BeuiSwipeDirection direction;

  @override
  bool operator ==(Object other) =>
      other is BeuiSwipeDecision &&
      other.id == id &&
      other.direction == direction;

  @override
  int get hashCode => Object.hash(id, direction);

  @override
  String toString() => 'BeuiSwipeDecision($id, ${direction.name})';
}

// Each card behind the top one sits this much smaller and lower, so its
// bottom edge peeks out under the card in front.
const double _depthScale = 0.05;
const double _depthOffset = 12;
// The tilt follows the drag, about 7 degrees per 100px, up to a cap.
const double _rotatePerPx = 0.07;
const double _maxRotate = 20;
// A flick counts as a swipe once it is this fast (px/s) and has moved this far
// (px), so a fast drag across a short distance still throws the card.
const double _flickVelocity = 600;
const double _flickDistance = 30;
// Far enough out that an undone card enters from beyond the deck's edge.
const double _offscreen = 1.4;
// A thrown card travels this far, in widths: the source's OFFSCREEN * 1.5.
const double _flingWidths = 2.1;
// Speed (px/s) a button press throws at, which has no release speed.
const double _buttonThrowSpeed = 900;
// Drag speed (px/s) that reaches the full shear, and the shear there (deg).
const double _shearSpeed = 1800;
const double _maxShear = 7;
// A thrown card holds fully opaque, then fades out before it could settle.
const Duration _exitHold = Duration(milliseconds: 150);
const Duration _exitFadeTime = Duration(milliseconds: 150);

// A thrown card keeps its release speed on a soft, overdamped spring.
const SpringMotion _flingSpring = SpringMotion(
  SpringDescription(mass: 0.6, stiffness: 180, damping: 30),
);
// The card body is elastic: the tilt and the shear trail the drag on an
// underdamped spring, so the card wobbles when the pointer stops or turns.
const SpringMotion _wobbleSpring = SpringMotion(
  SpringDescription(mass: 0.6, stiffness: 260, damping: 12),
);
// A card let go early, or undone, springs home and overshoots once.
const SpringMotion _springBack = SpringMotion(
  SpringDescription(mass: 0.8, stiffness: 320, damping: 16),
);
const CurvedMotion _enterFade = CurvedMotion(
  Duration(milliseconds: 260),
  beuiEaseOut,
);
const CurvedMotion _mountFade = CurvedMotion(
  Duration(milliseconds: 200),
  beuiEaseOut,
);
const CurvedMotion _exitFadeMotion = CurvedMotion(_exitFadeTime, beuiEaseOut);

/// A stack of cards to swipe left or right.
///
/// Hugs its content up to 240px wide and fills a narrower parent. The top card
/// takes sideways drags. The pass, undo and like buttons under it do the same
/// job from the keyboard: Tab to a button, press Enter or Space, and the card
/// goes that way. Every swipe is announced to screen readers.
///
/// Controlled when [value] is set: the parent stores the decisions and updates
/// them from [onValueChanged]. Otherwise [defaultValue] seeds the deck and the
/// widget keeps the decisions itself.
///
/// ```dart
/// BeuiSwipeDeck<Stay>(
///   items: stays,
///   cardBuilder: (context, stay) => Text(stay.label),
///   onSwipe: (stay, direction) => debugPrint('${stay.label} $direction'),
/// )
/// ```
class BeuiSwipeDeck<T extends BeuiSwipeDeckItem> extends StatefulWidget {
  /// Creates a deck over [items], top of the deck first.
  const BeuiSwipeDeck({
    required this.items,
    required this.cardBuilder,
    this.value,
    this.defaultValue = const <BeuiSwipeDecision>[],
    this.onValueChanged,
    this.onSwipe,
    this.onUndo,
    this.threshold = 110,
    this.visible = 3,
    this.controls = true,
    this.leftIcon,
    this.rightIcon,
    this.empty,
    this.sound = false,
    this.semanticLabel,
    this.labels,
    super.key,
  });

  /// Every card, top of the deck first. Swiped cards stay in the list and are
  /// skipped.
  final List<T> items;

  /// Builds the card's content. It fills the card frame.
  final Widget Function(BuildContext context, T item) cardBuilder;

  /// Swipes made so far, oldest first, for controlled use. Null when
  /// uncontrolled.
  final List<BeuiSwipeDecision>? value;

  /// Swipes already made when uncontrolled. Default: none.
  final List<BeuiSwipeDecision> defaultValue;

  /// Called with every swipe made so far after a swipe or an undo.
  final ValueChanged<List<BeuiSwipeDecision>>? onValueChanged;

  /// Called with the card and the direction when a card is swiped away.
  final void Function(T item, BeuiSwipeDirection direction)? onSwipe;

  /// Called with the card and the direction it had left in when an undo brings
  /// it back.
  final void Function(T item, BeuiSwipeDirection direction)? onUndo;

  /// Drag distance that swipes a card away on release, in logical pixels. A
  /// fast flick needs less. Default: 110.
  final double threshold;

  /// Cards drawn in the stack, the top card included. Default: 3.
  final int visible;

  /// Shows the pass, undo and like buttons under the deck. Default: true.
  final bool controls;

  /// Icon for the pass button. Default: an X.
  final Widget? leftIcon;

  /// Icon for the like button. Default: a heart.
  final Widget? rightIcon;

  /// Shown once every card is swiped. Default: the "No more cards" message.
  final Widget? empty;

  /// Plays a whoosh on each swipe and a lift on undo. Default: false.
  final bool sound;

  /// Accessible name for the deck. Default: "Card deck".
  final String? semanticLabel;

  /// Overrides for any string in [beuiSwipeDeckMessages].
  final Map<String, String>? labels;

  @override
  State<BeuiSwipeDeck<T>> createState() => _BeuiSwipeDeckState<T>();
}

class _BeuiSwipeDeckState<T extends BeuiSwipeDeckItem>
    extends State<BeuiSwipeDeck<T>>
    with TickerProviderStateMixin {
  late List<BeuiSwipeDecision> _uncontrolled;
  // How far the top card has been dragged toward a swipe, 0 to 1. The cards
  // behind move forward by it.
  late final SingleMotionController _lean;
  // Depth the stack still has to travel after a swipe, eased back to 0, so the
  // cards behind glide forward instead of jumping a slot.
  late final SingleMotionController _catchUp;
  final Map<String, _Exit> _exits = {};
  final List<T> _leaving = [];
  BeuiSwipeDecision? _restoring;
  String _announcement = '';
  // Cards that mount after the first frame fade in at the back of the stack.
  bool _ready = false;

  bool get _controlled => widget.value != null;
  List<BeuiSwipeDecision> get _decisions => widget.value ?? _uncontrolled;

  BeuiTranslator _translator(BuildContext context) => BeuiTranslator.of(
    context,
    'swipeDeck',
    beuiSwipeDeckMessages,
    widget.labels,
  );

  @override
  void initState() {
    super.initState();
    _uncontrolled = [...widget.defaultValue];
    _lean = SingleMotionController(motion: beuiSpringLayout, vsync: this);
    _catchUp = SingleMotionController(motion: beuiSpringLayout, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _ready = true);
    });
  }

  @override
  void dispose() {
    _lean.dispose();
    _catchUp.dispose();
    super.dispose();
  }

  T? _topOf(List<BeuiSwipeDecision> decisions) {
    final decided = {for (final decision in decisions) decision.id};
    for (final item in widget.items) {
      if (!decided.contains(item.id)) return item;
    }
    return null;
  }

  void _swipe(BeuiSwipeDirection direction, double velocity) {
    final decisions = _decisions;
    final top = _topOf(decisions);
    if (top == null) return;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final leaned = _lean.value;
    _exits[top.id] = _Exit(direction, velocity);
    // Every card moved up a slot: start them where they were drawn.
    _lean.value = 0;
    _catchUp.value = math.max(
      _catchUp.value + leaned - 1,
      -widget.visible.toDouble(),
    );
    if (reduce) {
      _catchUp.value = 0;
    } else {
      _catchUp.animateTo(0);
    }
    final next = [
      ...decisions,
      BeuiSwipeDecision(id: top.id, direction: direction),
    ];
    final t = _translator(context);
    setState(() {
      _leaving.add(top);
      _restoring = null;
      if (!_controlled) _uncontrolled = next;
      _announcement = t(
        direction == BeuiSwipeDirection.left ? 'swipedLeft' : 'swipedRight',
        {'label': top.label},
      );
    });
    widget.onValueChanged?.call(next);
    beuiPlaySound(context, BeuiSounds.swipe, enabled: widget.sound);
    widget.onSwipe?.call(top, direction);
  }

  void _undo() {
    final decisions = _decisions;
    if (decisions.isEmpty) return;
    final last = decisions.last;
    final next = decisions.sublist(0, decisions.length - 1);
    T? item;
    for (final candidate in widget.items) {
      if (candidate.id == last.id) item = candidate;
    }
    final t = _translator(context);
    _exits.remove(last.id);
    setState(() {
      _leaving.removeWhere((candidate) => candidate.id == last.id);
      _restoring = last;
      if (!_controlled) _uncontrolled = next;
      if (item != null) _announcement = t('restored', {'label': item.label});
    });
    widget.onValueChanged?.call(next);
    if (item != null) widget.onUndo?.call(item, last.direction);
    beuiPlaySound(context, BeuiSounds.lift, enabled: widget.sound);
  }

  void _exited(String id) {
    if (!mounted) return;
    _exits.remove(id);
    setState(() => _leaving.removeWhere((candidate) => candidate.id == id));
  }

  @override
  Widget build(BuildContext context) {
    final t = _translator(context);
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final decisions = _decisions;
    final decided = {for (final decision in decisions) decision.id};
    final remaining = widget.items
        .where((item) => !decided.contains(item.id))
        .toList();
    final visible = math.max(1, widget.visible);
    final shown = remaining.take(visible).toList();
    final shownIds = {for (final item in shown) item.id};
    final flying = _leaving
        .where((item) => !shownIds.contains(item.id))
        .toList();
    final top = shown.isEmpty ? null : shown.first;
    final last = decisions.isEmpty ? null : decisions.last;
    final position = decisions.length + 1;

    // Keys sit on the Positioned, the direct child of the Stack, so a card keeps
    // its state when it moves from the stack to the leaving layer.
    Widget cardFor(T item, int depth, {required bool leaving}) {
      final isTop = depth == 0 && !leaving;
      return Positioned.fill(
        key: ValueKey(item.id),
        child: _DeckCard(
          id: item.id,
          depth: depth,
          exit: _exits[item.id],
          enterFrom: _restoring?.id == item.id ? _restoring!.direction : null,
          fadeIn: _ready,
          lean: _lean,
          catchUp: _catchUp,
          threshold: widget.threshold,
          reduce: reduce,
          label: isTop
              ? t('card', {'index': position, 'count': widget.items.length})
              : null,
          leftLabel: t('left'),
          rightLabel: t('right'),
          onRelease: _swipe,
          onExited: _exited,
          child: widget.cardBuilder(context, item),
        ),
      );
    }

    final cards = <Widget>[
      // Back of the stack first, so the top card paints last.
      for (var depth = shown.length - 1; depth >= 0; depth--)
        cardFor(shown[depth], depth, leaving: false),
      for (final item in flying) cardFor(item, 0, leaving: true),
    ];

    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: widget.semanticLabel ?? t('label'),
      // Hugs the card width of 240 in a loose parent. In a parent that forces a
      // width, the deck keeps 240 and sits at the start, as a block does.
      child: Align(
        alignment: AlignmentDirectional.topStart,
        widthFactor: 1,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 240),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: EdgeInsets.only(bottom: _depthOffset * (visible - 1)),
                child: AspectRatio(
                  aspectRatio: 3 / 4,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Positioned.fill(
                        child: ExcludeSemantics(
                          excluding: top != null,
                          child: CustomPaint(
                            painter: _DashedRoundedPainter(
                              color: colors.border,
                              radius: 16,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Center(
                                child:
                                    widget.empty ??
                                    Text(
                                      t('empty'),
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 14,
                                        color: colors.mutedForeground,
                                      ),
                                    ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      ...cards,
                    ],
                  ),
                ),
              ),
              if (widget.controls)
                Padding(
                  padding: const EdgeInsets.only(top: 20),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _DeckButton(
                        label: t('left'),
                        size: 48,
                        iconSize: 20,
                        hoverColor: colors.destructive,
                        restColor: colors.mutedForeground,
                        background: colors.background,
                        border: colors.border,
                        enabled: top != null,
                        reduce: reduce,
                        onPressed: () => _swipe(BeuiSwipeDirection.left, 0),
                        child: widget.leftIcon ?? const Icon(LucideIcons.x),
                      ),
                      const SizedBox(width: 12),
                      _DeckButton(
                        label: t('undo'),
                        size: 36,
                        iconSize: 16,
                        hoverColor: colors.foreground,
                        restColor: colors.mutedForeground,
                        background: colors.background,
                        border: colors.border,
                        enabled: last != null,
                        reduce: reduce,
                        onPressed: _undo,
                        child: Icon(LucideIcons.rotate_ccw),
                      ),
                      const SizedBox(width: 12),
                      _DeckButton(
                        label: t('right'),
                        size: 48,
                        iconSize: 20,
                        hoverColor: colors.success,
                        restColor: colors.mutedForeground,
                        background: colors.background,
                        border: colors.border,
                        enabled: top != null,
                        reduce: reduce,
                        onPressed: () => _swipe(BeuiSwipeDirection.right, 0),
                        child:
                            widget.rightIcon ?? const Icon(LucideIcons.heart),
                      ),
                    ],
                  ),
                ),
              BeuiAnnouncer(_announcement),
            ],
          ),
        ),
      ),
    );
  }
}

/// How a swiped card leaves: its direction and the release speed (px/s).
class _Exit {
  const _Exit(this.direction, this.velocity);

  final BeuiSwipeDirection direction;
  final double velocity;
}

class _DeckCard extends StatefulWidget {
  const _DeckCard({
    required this.id,
    required this.depth,
    required this.exit,
    required this.enterFrom,
    required this.fadeIn,
    required this.lean,
    required this.catchUp,
    required this.threshold,
    required this.reduce,
    required this.label,
    required this.leftLabel,
    required this.rightLabel,
    required this.onRelease,
    required this.onExited,
    required this.child,
  });

  final String id;
  final int depth;
  final _Exit? exit;
  final BeuiSwipeDirection? enterFrom;
  final bool fadeIn;
  final SingleMotionController lean;
  final SingleMotionController catchUp;
  final double threshold;
  final bool reduce;
  final String? label;
  final String leftLabel;
  final String rightLabel;
  final void Function(BeuiSwipeDirection direction, double velocity) onRelease;
  final void Function(String id) onExited;
  final Widget child;

  @override
  State<_DeckCard> createState() => _DeckCardState();
}

class _DeckCardState extends State<_DeckCard> with TickerProviderStateMixin {
  late final SingleMotionController _x;
  // The raw vertical pull. It is drawn rubber-banded.
  late final SingleMotionController _y;
  double _startY = 0;
  late final SingleMotionController _rotate;
  late final SingleMotionController _skew;
  late final SingleMotionController _opacity;
  // +1 when grabbed on the top half, -1 on the bottom, so the card swings
  // around the pointer like a held card instead of always the same way.
  double _grab = 1;
  final Stopwatch _clock = clock.stopwatch()..start();
  int _lastMicros = 0;
  double _dragVelocity = 0;
  // Whether the finger has gone anywhere. A tap reports a drag too when nothing
  // else wants it, and must not swipe a card that is still on its way back.
  bool _moved = false;
  Timer? _hold;
  int _exitToken = 0;

  bool get _active => widget.depth == 0 && widget.exit == null;

  @override
  void initState() {
    super.initState();
    _x = SingleMotionController(motion: _springBack, vsync: this);
    _y = SingleMotionController(motion: _springBack, vsync: this);
    _rotate = SingleMotionController(motion: _wobbleSpring, vsync: this);
    _skew = SingleMotionController(motion: _wobbleSpring, vsync: this);
    _opacity = SingleMotionController(
      motion: _mountFade,
      vsync: this,
      initialValue: widget.enterFrom != null || widget.fadeIn ? 0 : 1,
    );
    _x.addListener(_onX);
    // Starts after the first frame, so the card is laid out and can read its
    // own width for the entrance.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _enter();
    });
  }

  // Entrance, once: an undone card flies back in from its side, and a card
  // joining the back of the stack fades in.
  void _enter() {
    final from = widget.enterFrom;
    if (from != null && !widget.reduce) {
      final width = context.size?.width ?? 240;
      final sign = from == BeuiSwipeDirection.right ? 1 : -1;
      _x.value = sign * width * _offscreen;
      if (widget.depth == 0) widget.lean.value = 1;
      _x.motion = _springBack;
      _x.animateTo(0);
      _opacity.motion = _enterFade;
      _opacity.animateTo(1);
    } else if (from != null || widget.fadeIn) {
      _opacity.value = 0;
      _opacity.motion = _mountFade;
      _opacity.animateTo(1);
    }
  }

  @override
  void didUpdateWidget(covariant _DeckCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A card held when another lands on top of it gets no release: send it home.
    if (widget.exit == null && widget.depth > 0 && oldWidget.depth == 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.exit == null && widget.depth > 0) _goHome(0);
      });
    }
    if (identical(widget.exit, oldWidget.exit)) return;
    // Starting an animation notifies listeners, which may be mid-build here,
    // so the change plays after this frame, as the source's effect does.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final exit = widget.exit;
      if (exit != null) {
        _playExit(exit);
      } else {
        _unwindExit();
      }
    });
  }

  @override
  void dispose() {
    _hold?.cancel();
    _x.removeListener(_onX);
    _x.dispose();
    _y.dispose();
    _rotate.dispose();
    _skew.dispose();
    _opacity.dispose();
    super.dispose();
  }

  // The top card drives the lean of the cards behind, and its tilt trails x on
  // an elastic spring, whether a finger, a release or a throw moves it.
  void _onX() {
    if (_active) {
      widget.lean.value = (_x.value.abs() / widget.threshold).clamp(0.0, 1.0);
    }
    if (widget.reduce) return;
    final tilt = (_x.value * _rotatePerPx * _grab).clamp(
      -_maxRotate,
      _maxRotate,
    );
    _rotate.animateTo(tilt.toDouble(), withVelocity: _rotate.velocity);
  }

  void _playExit(_Exit exit) {
    final token = ++_exitToken;
    _hold?.cancel();
    if (widget.reduce) {
      _opacity.motion = _exitFadeMotion;
      _opacity.animateTo(0).then((_) => _finishExit(token));
      return;
    }
    final sign = exit.direction == BeuiSwipeDirection.right ? 1 : -1;
    final span = context.size?.width ?? 300;
    // A button press has no release speed: throw at a flick's speed, as a
    // flicked card would leave.
    _x.motion = _flingSpring;
    _x.animateTo(
      sign * span * _flingWidths,
      withVelocity: exit.velocity != 0
          ? exit.velocity
          : sign * _buttonThrowSpeed,
    );
    // With a little lift, as a flicked card would leave.
    _y.motion = _flingSpring;
    _y.animateTo(_y.value - span * 0.08);
    _skew.motion = _wobbleSpring;
    _skew.animateTo(0);
    _hold = Timer(_exitHold, () {
      if (!mounted || token != _exitToken) return;
      _opacity.motion = _exitFadeMotion;
      _opacity.animateTo(0).then((_) => _finishExit(token));
    });
  }

  void _finishExit(int token) {
    if (!mounted || token != _exitToken || widget.exit == null) return;
    widget.onExited(widget.id);
  }

  void _unwindExit() {
    _exitToken++;
    _hold?.cancel();
    if (widget.reduce) {
      _x.value = 0;
      _y.value = 0;
    } else {
      _x.motion = _springBack;
      _x.animateTo(0);
      _y.motion = _springBack;
      _y.animateTo(0);
    }
    _opacity.motion = _mountFade;
    _opacity.animateTo(1);
  }

  void _onDragDown(DragDownDetails details) {
    final height = context.size?.height ?? 320;
    _grab = details.localPosition.dy < height / 2 ? 1 : -1;
  }

  void _onDragStart(DragStartDetails details) {
    // Assigning the value stops any motion in flight and keeps where it is.
    _x.value = _x.value;
    _y.value = _y.value;
    _startY = details.globalPosition.dy - _y.value;
    _skew.value = _skew.value;
    _lastMicros = _clock.elapsedMicroseconds;
    _dragVelocity = 0;
    _moved = false;
  }

  void _onDragUpdate(DragUpdateDetails details) {
    final now = _clock.elapsedMicroseconds;
    final seconds = math.max((now - _lastMicros) / 1e6, 1 / 120);
    _lastMicros = now;
    final delta = details.primaryDelta ?? 0;
    if (delta != 0) _moved = true;
    _dragVelocity = delta / seconds;
    _x.value = _x.value + delta;
    // Once a sideways drag is under way the card follows the finger freely.
    _y.value = details.globalPosition.dy - _startY;
    if (widget.reduce) return;
    final pull = (_dragVelocity / _shearSpeed).clamp(-1.0, 1.0);
    _skew.animateTo(-pull * _maxShear * _grab, withVelocity: _skew.velocity);
  }

  void _onDragEnd(DragEndDetails details) =>
      _moved ? _release(details.primaryVelocity ?? 0) : _goHome(0);

  void _release(double velocity) {
    final dx = _x.value;
    final threshold = widget.threshold;
    final direction =
        dx > threshold || (velocity > _flickVelocity && dx > _flickDistance)
        ? BeuiSwipeDirection.right
        : dx < -threshold ||
              (velocity < -_flickVelocity && dx < -_flickDistance)
        ? BeuiSwipeDirection.left
        : null;
    if (direction != null) {
      widget.onRelease(direction, velocity);
      return;
    }
    _goHome(velocity);
  }

  void _goHome(double velocity) {
    if (widget.reduce) {
      _x.value = 0;
      _y.value = 0;
      _skew.value = 0;
      return;
    }
    _skew.motion = _wobbleSpring;
    _skew.animateTo(0);
    _x.motion = _springBack;
    _x.animateTo(0, withVelocity: velocity);
    _y.motion = _springBack;
    _y.animateTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final active = _active;
    final threshold = widget.threshold;
    final frame = ExcludeSemantics(
      excluding: !active,
      child: IgnorePointer(
        ignoring: !active,
        child: Semantics(
          container: true,
          explicitChildNodes: true,
          label: widget.label,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            // The Semantics above describes the card; the drag adds nothing.
            excludeFromSemantics: true,
            onHorizontalDragDown: active ? _onDragDown : null,
            onHorizontalDragStart: active ? _onDragStart : null,
            onHorizontalDragUpdate: active ? _onDragUpdate : null,
            onHorizontalDragEnd: active ? _onDragEnd : null,
            child: Container(
              decoration: BoxDecoration(
                color: colors.card,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: colors.border),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(15),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    widget.child,
                    // Pass stamp, top left: shows as the card is pulled right.
                    _stamp(
                      left: 16,
                      right: null,
                      text: widget.rightLabel,
                      color: colors.success,
                      angle: -12,
                      background: colors.background,
                      visibleFor: (x) =>
                          _interpolate(x, threshold * 0.25, threshold, 0, 1),
                    ),
                    // Like stamp, top right: shows as the card is pulled left.
                    _stamp(
                      left: null,
                      right: 16,
                      text: widget.leftLabel,
                      color: colors.destructive,
                      angle: 12,
                      background: colors.background,
                      visibleFor: (x) =>
                          _interpolate(x, -threshold, -threshold * 0.25, 1, 0),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    // The inner layer: the drag's position, the elastic tilt and shear, and the
    // fade. Only the transform repaints per frame; the card is not rebuilt.
    final body = AnimatedBuilder(
      animation: Listenable.merge([_x, _y, _rotate, _skew, _opacity]),
      child: frame,
      builder: (context, child) => Opacity(
        opacity: _opacity.value.clamp(0.0, 1.0),
        child: Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..translateByDouble(
              _x.value,
              widget.reduce ? _y.value : _rubber(_y.value),
              0,
              1,
            )
            ..rotateZ(_rotate.value * math.pi / 180)
            // A horizontal skew: x' = x + tan(angle) * y, as CSS skewX.
            ..multiply(Matrix4.skewX(_skew.value * math.pi / 180)),
          child: child,
        ),
      ),
    );

    // The outer layer: the stack's depth pose, origin at the bottom edge.
    return AnimatedBuilder(
      animation: Listenable.merge([widget.lean, widget.catchUp]),
      child: body,
      builder: (context, child) {
        final effective = widget.exit != null
            ? 0.0
            : math.max(
                0.0,
                widget.depth - widget.lean.value - widget.catchUp.value,
              );
        return Transform(
          alignment: Alignment.bottomCenter,
          transform: Matrix4.identity()
            ..translateByDouble(0, effective * _depthOffset, 0, 1)
            ..scaleByDouble(
              1 - effective * _depthScale,
              1 - effective * _depthScale,
              1,
              1,
            ),
          child: child,
        );
      },
    );
  }

  Widget _stamp({
    required double? left,
    required double? right,
    required String text,
    required Color color,
    required double angle,
    required Color background,
    required double Function(double x) visibleFor,
  }) {
    return Positioned(
      left: left,
      right: right,
      top: 16,
      child: ExcludeSemantics(
        child: IgnorePointer(
          child: AnimatedBuilder(
            animation: _x,
            builder: (context, child) => Opacity(
              opacity: visibleFor(_x.value).clamp(0.0, 1.0),
              child: child,
            ),
            child: Transform.rotate(
              angle: angle * math.pi / 180,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: background.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: color, width: 2),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 2,
                  ),
                  child: Text(
                    text.toUpperCase(),
                    style: TextStyle(
                      fontSize: 12,
                      height: 16 / 12,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.3,
                      color: color,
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

// Vertical drag rubber-bands: the card gives less the further it is pulled, and
// never travels more than this, in px.
const double _maxLift = 90;

double _rubber(double value) =>
    value.sign * _maxLift * (1 - 1 / (1 + value.abs() * 0.55 / _maxLift));

/// Linear interpolation of [x] from [inFrom]..[inTo] onto [outFrom]..[outTo],
/// clamped at both ends.
double _interpolate(
  double x,
  double inFrom,
  double inTo,
  double outFrom,
  double outTo,
) {
  final t = ((x - inFrom) / (inTo - inFrom)).clamp(0.0, 1.0);
  return outFrom + (outTo - outFrom) * t;
}

/// A rounded border drawn as dashes, for the empty deck.
class _DashedRoundedPainter extends CustomPainter {
  const _DashedRoundedPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(0.5);
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final end = math.min(distance + 4, metric.length);
        canvas.drawPath(metric.extractPath(distance, end), paint);
        distance += 7;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRoundedPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}

/// A round control under the deck: pass, undo or like.
///
/// Built on [MicroPressable], so Enter and Space work and the press springs.
/// Disabled fades to 40%, as the source's `opacity-40`, and stops responding.
class _DeckButton extends StatefulWidget {
  const _DeckButton({
    required this.label,
    required this.size,
    required this.iconSize,
    required this.hoverColor,
    required this.restColor,
    required this.background,
    required this.border,
    required this.enabled,
    required this.reduce,
    required this.onPressed,
    required this.child,
  });

  final String label;
  final double size;
  final double iconSize;
  final Color hoverColor;
  final Color restColor;
  final Color background;
  final Color border;
  final bool enabled;
  final bool reduce;
  final VoidCallback onPressed;
  final Widget child;

  @override
  State<_DeckButton> createState() => _DeckButtonState();
}

class _DeckButtonState extends State<_DeckButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final lit = widget.enabled && _hovered;
    return BeuiTooltip(
      content: Text(widget.label),
      side: BeuiTooltipSide.bottom,
      child: Opacity(
        opacity: widget.enabled ? 1 : 0.4,
        child: MicroPressable(
          label: widget.label,
          available: widget.enabled,
          pressScale: widget.reduce ? 1 : 0.92,
          borderRadius: BorderRadius.circular(999),
          onHoverChanged: (hovered) {
            if (mounted) setState(() => _hovered = hovered);
          },
          onActivate: widget.onPressed,
          child: Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.background,
              border: Border.all(color: widget.border),
            ),
            child: Center(
              child: IconTheme(
                data: IconThemeData(
                  size: widget.iconSize,
                  color: lit ? widget.hoverColor : widget.restColor,
                ),
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
