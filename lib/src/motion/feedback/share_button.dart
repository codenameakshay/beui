import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../locale/beui_locale.dart';
import '../../sound/sound_provider.dart';
import '../../sound/sounds.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/icons.dart';
import '../../tokens/motion.dart';
import '../_engine.dart';
import '../_input_modality.dart';
import '_feedback_button.dart';

/// English strings for [BeuiShareButton]. Override per instance with `labels`, or
/// app-wide with `BeuiLocaleProvider` under the `ShareButton` namespace.
const beuiShareButtonMessages = <String, String>{
  'share': 'Share',
  'close': 'Close',
  'copy': 'Copy link',
  'copied': 'Copied',
  'email': 'Email',
  'message': 'Message',
};

// The fan: actions sit on an arc above the button, from upper left to upper right.
const _radius = 62.0;
const _arcFrom = 158.0;
const _arcTo = 22.0;
// Each action leaves a beat after the one before; they come home faster.
const _staggerOutMs = 40;
const _staggerInMs = 25;
const _doneMs = 1000;
// Looser than SPRING_SWAP on purpose, so each bubble lands with a small settle.
const _springFan = SpringMotion(
  SpringDescription(mass: 0.6, stiffness: 480, damping: 24),
);
const _springHover = SpringMotion(
  SpringDescription(mass: 0.5, stiffness: 600, damping: 26),
);
// Going home is a 180ms ease-out tween, not a spring.
const _homeMs = 180;
const _home = CurvedMotion(Duration(milliseconds: _homeMs), beuiEaseOut);

// The trigger is the only thing in the layout: 40x40.
const _triggerSize = 40.0;
// The fan is drawn in an overlay, in a box of this size whose bottom centre is
// the trigger's bottom centre. A child outside its parent's box cannot be hit,
// so every bubble has to sit inside this box.
const _fanWidth = 160.0;
const _fanHeight = 104.0;
// Where the trigger sits inside the fan box.
const _triggerLeft = (_fanWidth - _triggerSize) / 2;
const _triggerTop = _fanHeight - _triggerSize;

/// One choice in a [BeuiShareButton]'s fan.
class BeuiShareAction {
  /// Creates a share choice.
  const BeuiShareAction({
    required this.id,
    required this.label,
    required this.icon,
    this.doneLabel,
  });

  /// Unique key, passed to `onAction` when the bubble is pressed.
  final String id;

  /// Bubble name, shown beside it on hover or focus and read as its label.
  final String label;

  /// The icon in the bubble. It swaps for a check once the action is done.
  final Widget icon;

  /// Shown on the label once the action is done, for example "Copied".
  final String? doneLabel;
}

/// Where action [index] of [count] sits on the arc, from the button's centre.
Offset _spot(int index, int count) {
  final angle = count == 1
      ? 90.0
      : _arcFrom - ((_arcFrom - _arcTo) * index) / (count - 1);
  final radians = angle * math.pi / 180;
  return Offset(math.cos(radians) * _radius, -math.sin(radians) * _radius);
}

/// Which side a bubble's name sits on: away from the fan, so it never lands on
/// a neighbour.
enum _LabelSide { left, right, top }

_LabelSide _sideOf(double x) {
  if (x < -_radius / 3) return _LabelSide.left;
  if (x > _radius / 3) return _LabelSide.right;
  return _LabelSide.top;
}

/// A share button that fans out. Pressing it turns the share icon into a close
/// mark and springs the actions out of it on an arc, one after another; hovering
/// one lifts it and shows its name. Choosing one turns its bubble into a check,
/// then the fan folds back into the button.
///
/// The button shares nothing itself. [onAction] receives the chosen id, and is
/// where you copy the link, open a composer or call your API. Return a future to
/// show the check once it completes. If it throws, the fan stays open.
///
/// The button is 40x40 in the layout. The fan is drawn in an overlay above the
/// page, centred on the trigger, so it takes no room. Arrow keys walk the fan,
/// and Escape or a tap outside closes it.
class BeuiShareButton extends StatefulWidget {
  /// Creates a share button.
  const BeuiShareButton({
    this.actions,
    this.onAction,
    this.labels,
    this.sound = false,
    super.key,
  });

  /// The choices in the fan. Null uses copy link, email and message.
  final List<BeuiShareAction>? actions;

  /// Called with the chosen action's id. Return a future to show the check once
  /// it completes.
  final Future<void> Function(String id)? onAction;

  /// Overrides for any built-in string, for example translations. Keys are
  /// `share`, `close`, `copy`, `copied`, `email` and `message`.
  final Map<String, String>? labels;

  /// Plays open and close swishes for the fan and a success chime when an action
  /// is done. Off by default. A `BeuiSoundProvider` can mute it app-wide.
  final bool sound;

  @override
  State<BeuiShareButton> createState() => _BeuiShareButtonState();
}

class _BeuiShareButtonState extends State<BeuiShareButton>
    with BeuiInputModalityAware {
  bool _open = false;
  String? _active;
  String? _done;
  Timer? _doneTimer;
  Timer? _hideTimer;
  // An action still being carried out: its bubble takes no second press.
  String? _running;
  // Counts openings, so an action that finishes after its fan was put away
  // does not close the next one.
  int _opening = 0;
  final List<FocusNode> _nodes = [];
  final FocusNode _triggerFocus = FocusNode(debugLabel: 'share trigger');
  // The fan is in an overlay, shown while it is open and while its bubbles fly
  // home.
  final OverlayPortalController _portal = OverlayPortalController();
  final LayerLink _link = LayerLink();
  // The trigger and the fan share a tap region, so a tap on either is not an
  // outside tap.
  final Object _group = Object();

  int get _count => widget.actions?.length ?? 3;

  @override
  void dispose() {
    _doneTimer?.cancel();
    _hideTimer?.cancel();
    for (final node in _nodes) {
      node.dispose();
    }
    _triggerFocus.dispose();
    super.dispose();
  }

  FocusNode _node(int index) {
    while (_nodes.length <= index) {
      _nodes.add(FocusNode());
    }
    return _nodes[index];
  }

  void _close({bool quiet = false}) {
    _doneTimer?.cancel();
    if (!quiet) beuiPlaySound(context, BeuiSounds.close, enabled: widget.sound);
    // Focus goes home with the bubbles, or the keyboard would lose its place.
    if (_nodes.any((node) => node.hasFocus)) _triggerFocus.requestFocus();
    setState(() {
      _open = false;
      _active = null;
      _done = null;
      _running = null;
    });
    // Keep the fan up until the last bubble has flown home, then take it down.
    _hideTimer?.cancel();
    final homeMs = _homeMs + (_count - 1) * _staggerInMs;
    _hideTimer = Timer(Duration(milliseconds: homeMs), () {
      if (mounted && !_open) _portal.hide();
    });
  }

  void _toggle() {
    if (_open) {
      _close();
      return;
    }
    beuiPlaySound(context, BeuiSounds.open, enabled: widget.sound);
    _hideTimer?.cancel();
    _portal.show();
    _opening++;
    setState(() => _open = true);
    // Opened from the keyboard, the first action takes the focus.
    if (_triggerFocus.hasFocus && focusFromKeyboard && _count > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _open) _node(0).requestFocus();
      });
    }
  }

  Future<void> _run(String id) async {
    // One at a time: a second press while the first is under way, or while its
    // check shows, would share twice.
    if (_running != null || _done != null) return;
    _running = id;
    final opening = _opening;
    try {
      await widget.onAction?.call(id);
    } catch (_) {
      if (opening == _opening) _running = null;
      return;
    }
    // Closed meanwhile: there is no bubble left to turn into a check.
    if (!mounted || !_open || opening != _opening) return;
    _running = null;
    beuiPlaySound(context, BeuiSounds.success, enabled: widget.sound);
    setState(() {
      _done = id;
      _active = id;
    });
    _doneTimer?.cancel();
    _doneTimer = Timer(const Duration(milliseconds: _doneMs), () {
      if (mounted) _close(quiet: true);
    });
  }

  /// Arrow keys walk the fan, wrapping at either end.
  KeyEventResult _onKey(int index, int count, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final step = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowRight => 1,
      LogicalKeyboardKey.arrowLeft => -1,
      LogicalKeyboardKey.escape => 0,
      _ => null,
    };
    if (step == null) return KeyEventResult.ignored;
    if (step == 0) {
      _close();
      return KeyEventResult.handled;
    }
    _node((index + step + count) % count).requestFocus();
    return KeyEventResult.handled;
  }

  /// Escape closes the fan from anywhere in it, or from the trigger.
  KeyEventResult _onEscape(KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape &&
        _open) {
      _close();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final t = BeuiTranslator.of(
      context,
      'ShareButton',
      beuiShareButtonMessages,
      widget.labels,
    );
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final actions =
        widget.actions ??
        [
          BeuiShareAction(
            id: 'copy',
            label: t('copy'),
            doneLabel: t('copied'),
            icon: Icon(LucideIcons.link, size: 16, color: colors.foreground),
          ),
          BeuiShareAction(
            id: 'email',
            label: t('email'),
            icon: Icon(LucideIcons.mail, size: 16, color: colors.foreground),
          ),
          BeuiShareAction(
            id: 'message',
            label: t('message'),
            icon: Icon(
              LucideIcons.message_circle,
              size: 16,
              color: colors.foreground,
            ),
          ),
        ];
    final count = actions.length;

    final bubbles = <Widget>[
      for (var index = 0; index < count; index++)
        _bubble(
          index: index,
          count: count,
          action: actions[index],
          reduce: reduce,
          colors: colors,
        ),
    ];

    return OverlayPortal(
      controller: _portal,
      overlayChildBuilder: (context) => Align(
        alignment: Alignment.topLeft,
        child: CompositedTransformFollower(
          link: _link,
          targetAnchor: Alignment.bottomCenter,
          followerAnchor: Alignment.bottomCenter,
          child: TapRegion(
            groupId: _group,
            onTapOutside: (_) {
              if (_open) _close();
            },
            child: Focus(
              canRequestFocus: false,
              skipTraversal: true,
              onKeyEvent: (node, event) => _onEscape(event),
              child: SizedBox(
                width: _fanWidth,
                height: _fanHeight,
                child: Stack(clipBehavior: Clip.none, children: bubbles),
              ),
            ),
          ),
        ),
      ),
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: (node, event) => _onEscape(event),
        child: TapRegion(
          groupId: _group,
          child: SizedBox(
            width: _triggerSize,
            height: _triggerSize,
            child: CompositedTransformTarget(
              link: _link,
              child: FeedbackButtonShell(
                key: const ValueKey('share-trigger'),
                focusNode: _triggerFocus,
                label: _open ? t('close') : t('share'),
                onActivate: _toggle,
                pressScale: 0.92,
                focusRadius: BorderRadius.circular(999),
                builder: (context, state) {
                  return Container(
                    width: _triggerSize,
                    height: _triggerSize,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _open ? colors.muted : colors.primary,
                      border: Border.all(
                        color: _open ? colors.border : colors.primary,
                      ),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: FeedbackSwapIcon(
                      shown: _open,
                      reduce: reduce,
                      open: Icon(
                        LucideIcons.x,
                        size: 16,
                        color: _open
                            ? colors.foreground
                            : colors.primaryForeground,
                      ),
                      closed: Icon(
                        LucideIcons.share_2,
                        size: 16,
                        color: colors.primaryForeground,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// One action bubble. It springs out of the trigger on its arc, and flies home
  /// on a 180ms tween.
  Widget _bubble({
    required int index,
    required int count,
    required BeuiShareAction action,
    required bool reduce,
    required BeuiColors colors,
  }) {
    final spot = _spot(index, count);
    final lifted = _active == action.id;
    final finished = _done == action.id;
    final side = _sideOf(spot.dx);
    final name = finished && action.doneLabel != null
        ? action.doneLabel!
        : action.label;
    // Out, each bubble a beat after the last; in, the last comes home first.
    final delay = _open
        ? Duration(milliseconds: reduce ? 0 : index * _staggerOutMs)
        : Duration(
            milliseconds: reduce ? 0 : (count - 1 - index) * _staggerInMs,
          );

    // Laid out where the bubble rests, so it hit-tests there; the motion is a
    // translation back to the trigger that is the identity once it has landed.
    return Positioned(
      left: _triggerLeft + spot.dx,
      top: _triggerTop + spot.dy,
      width: _triggerSize,
      height: _triggerSize,
      child: ExcludeFocus(
        excluding: !_open,
        child: IgnorePointer(
          ignoring: !_open,
          child: FeedbackDelayedValue<double>(
            value: _open ? 1 : 0,
            // The fan mounts as it opens, so it starts folded.
            from: 0,
            delay: delay,
            builder: (context, open) => FeedbackSpring(
              value: open,
              motion: _open ? _springFan : _home,
              fades: true,
              builder: (context, p) => FeedbackSpring(
                value: lifted ? 1 : 0,
                motion: _springHover,
                builder: (context, hover) {
                  final h = reduce ? 0.0 : hover;
                  return Transform.translate(
                    // Reduced motion fades it in where it rests.
                    offset: reduce
                        ? Offset.zero
                        : Offset(spot.dx * (p - 1), spot.dy * (p - 1) - 3 * h),
                    child: Transform.scale(
                      scale: reduce ? 1 : (0.3 + 0.7 * p) * (1 + 0.1 * h),
                      child: Opacity(
                        opacity: p.clamp(0.0, 1.0),
                        child: _bubbleBody(
                          index: index,
                          count: count,
                          action: action,
                          finished: finished,
                          name: name,
                          lifted: lifted,
                          side: side,
                          reduce: reduce,
                          colors: colors,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _bubbleBody({
    required int index,
    required int count,
    required BeuiShareAction action,
    required bool finished,
    required String name,
    required bool lifted,
    required _LabelSide side,
    required bool reduce,
    required BeuiColors colors,
  }) {
    // Arrow keys reach this Focus from the bubble's own focus node, so it wraps
    // the button rather than sitting inside it.
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: (node, event) => _onKey(index, count, event),
      child: FeedbackButtonShell(
        label: name,
        focusNode: _node(index),
        onActivate: () => _run(action.id),
        focusRadius: BorderRadius.circular(999),
        onFocusChange: (focused) {
          if (focused) {
            setState(() => _active = action.id);
          } else if (_done != action.id && _active == action.id) {
            setState(() => _active = null);
          }
        },
        onHoverChange: (hovered) {
          if (hovered) {
            setState(() => _active = action.id);
          } else if (_done != action.id) {
            setState(() => _active = null);
          }
        },
        builder: (context, state) {
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: finished ? colors.primary : colors.background,
                  border: Border.all(
                    color: finished
                        ? colors.primary.withValues(alpha: 0.30)
                        : colors.border,
                  ),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: FeedbackSwapIcon(
                  shown: finished,
                  reduce: reduce,
                  open: IconTheme.merge(
                    data: IconThemeData(
                      color: finished
                          ? colors.primaryForeground
                          : colors.foreground,
                    ),
                    child: Icon(LucideIcons.check, size: 16),
                  ),
                  closed: IconTheme.merge(
                    data: IconThemeData(color: colors.foreground),
                    child: action.icon,
                  ),
                ),
              ),
              // The name, on the outer side of the bubble you are on.
              _nameLabel(
                name: name,
                lifted: lifted,
                side: side,
                reduce: reduce,
                colors: colors,
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _nameLabel({
    required String name,
    required bool lifted,
    required _LabelSide side,
    required bool reduce,
    required BeuiColors colors,
  }) {
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: colors.background,
        border: Border.all(color: colors.border),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        name,
        maxLines: 1,
        softWrap: false,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w500,
          color: colors.foreground,
        ),
      ),
    );
    return FeedbackSpring(
      value: lifted ? 1 : 0,
      motion: _springHover,
      fades: true,
      builder: (context, v) {
        final p = v.clamp(0.0, 1.0);
        // The name slides out from its bubble as it shows.
        final slide = reduce ? 0.0 : (1 - p) * 4;
        final Offset from;
        switch (side) {
          case _LabelSide.left:
            from = Offset(slide, 0);
          case _LabelSide.right:
            from = Offset(-slide, 0);
          case _LabelSide.top:
            from = Offset(0, slide);
        }
        // Eight pixels clear of the 40px bubble on the side it sits on.
        final placed = switch (side) {
          _LabelSide.left => Positioned(
            top: 0,
            bottom: 0,
            right: 48,
            child: Align(alignment: Alignment.centerRight, child: pill),
          ),
          _LabelSide.right => Positioned(
            top: 0,
            bottom: 0,
            left: 48,
            child: Align(alignment: Alignment.centerLeft, child: pill),
          ),
          _LabelSide.top => Positioned(
            left: 0,
            right: 0,
            bottom: 48,
            child: Align(alignment: Alignment.bottomCenter, child: pill),
          ),
        };
        return IgnorePointer(
          child: Opacity(
            opacity: p,
            child: Transform.translate(
              offset: from,
              child: Stack(clipBehavior: Clip.none, children: [placed]),
            ),
          ),
        );
      },
    );
  }
}

/// Crossfades two icons, with the shown one turned up to full size and the other
/// quarter-turned away. Reduced motion keeps the fade only.
class FeedbackSwapIcon extends StatelessWidget {
  /// Creates a swap between [closed] and [open].
  const FeedbackSwapIcon({
    required this.shown,
    required this.reduce,
    required this.open,
    required this.closed,
    super.key,
  });

  /// Whether the [open] icon is showing.
  final bool shown;

  /// Reduced motion: the icons fade, with no scale.
  final bool reduce;

  /// The icon shown when [shown] is true.
  final Widget open;

  /// The icon shown when [shown] is false.
  final Widget closed;

  @override
  Widget build(BuildContext context) {
    return FeedbackSpring(
      value: shown ? 1 : 0,
      motion: beuiSpringPress,
      fades: true,
      builder: (context, p) {
        final v = p.clamp(0.0, 1.0);
        return Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            Opacity(
              opacity: 1 - v,
              child: Transform.scale(
                scale: reduce ? 1 : 1 - 0.4 * v,
                child: closed,
              ),
            ),
            Opacity(
              opacity: v,
              child: Transform.scale(
                scale: reduce ? 1 : 0.6 + 0.4 * v,
                child: open,
              ),
            ),
          ],
        );
      },
    );
  }
}
