/// A round trigger that opens a stack of action pills, each budding off the
/// trigger as a drop of liquid.
///
/// Port of `components/motion/liquid-action-menu.tsx`. Each pill's drop rises
/// off the trigger, spreads into its place and wobbles there before its label
/// fades in. Closing pulls them back the same way. The goo between the drops is
/// a blur and then an alpha threshold, as the source's SVG filter.
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../locale/beui_locale.dart';
import '../overlay/beui_overlay.dart';
import '../theme/beui_colors.dart';
import '../tokens/icons.dart';
import '../tokens/motion.dart';
import '_engine.dart';
import '_focus_ring.dart';
import '_focusable_detector.dart';

/// English strings for [BeuiLiquidActionMenu]. Override with `labels`.
const Map<String, String> beuiLiquidActionMenuMessages = {'trigger': 'Actions'};

/// Which side of the trigger the pills rise toward.
enum BeuiLiquidActionSide {
  /// The pills stack above the trigger.
  top,

  /// The pills stack below the trigger.
  bottom,
}

/// How the pills line up against the trigger.
enum BeuiLiquidActionAlign {
  /// Pills share the trigger's leading edge.
  start,

  /// Pills are centred on the trigger.
  center,

  /// Pills share the trigger's trailing edge.
  end,
}

/// One action in a [BeuiLiquidActionMenu].
@immutable
class BeuiLiquidActionItem {
  /// Creates an action with a stable [id].
  const BeuiLiquidActionItem({
    required this.id,
    required this.label,
    this.icon,
    this.onSelect,
    this.disabled = false,
  });

  /// Stable key for the action.
  final String id;

  /// Text shown in the pill.
  final String label;

  /// Icon shown before the label, about 16px.
  final Widget? icon;

  /// Called when the action is picked.
  final VoidCallback? onSelect;

  /// Shows the action but blocks picking it. Default: false.
  final bool disabled;
}

// Each drop's progress runs linearly in time (seconds). The phases below carry
// their own easing. Closing plays the same path backwards at the same pace.
const double _duration = 0.65;
const double _reducedDuration = 0.15;
// Drops pinch off one at a time, this far apart (seconds), farthest first.
const double _stagger = 0.05;
// Blur of the goo, as a standard deviation. At rest the 10px gap stays clear;
// while drops move it thickens, so drops stay joined by threads.
const double _gooBlur = 5;
const double _gooBlurActive = 7.5;
// The alpha threshold: alpha * 20 - 9, the source's `values` row, with the
// offset scaled to Flutter's 0 to 255.
const List<double> _gooMatrix = [
  1, 0, 0, 0, 0, //
  0, 1, 0, 0, 0, //
  0, 0, 1, 0, 0, //
  0, 0, 0, 20, -2295, //
];
// The trigger's liquid swells by this share while a drop tears off it.
const double _swell = 0.1;
const double _neck = 0.35;
// A drop is a small capsule, this share of the trigger's width and height.
const double _dropW = 0.42;
const double _dropH = 0.62;
const double _rise = 0.36;
const double _spread = 0.32;
const double _spreadEnd = 0.53;
// Elastic landing: the drop rises past its row by up to _bounce px and back.
const double _bounce = 7;
const double _bounceFrom = 0.29;
const double _bounceTo = 0.52;
// The pill swings wider and flatter by up to _jelly of its size and back.
const double _jelly = 0.17;
const double _jellySwings = 1.5;
const double _jellyFrom = 0.5;
const double _jellySquash = 0.7;
// Pressing a pill squashes its surface, which springs back wobbling.
const SpringMotion _jellyPress = SpringMotion(
  SpringDescription(mass: 0.6, stiffness: 650, damping: 13),
);
// The rise is held back at first, as if the drop is on a neck, then snaps free.
const Cubic _riseEase = Cubic(0.5, 0, 0.15, 1);
// Px a drop stretches at full speed, and px it flattens as it lands.
const double _stretch = 9;
const double _land = 3;
// Pill reveal, as shares of progress: the outline, then the icon, then the label.
const double _revealAt = 0.51;
const double _surfaceAt = 0.58;
const Interval _iconIn = Interval(0.53, 0.65);
const Interval _labelIn = Interval(0.56, 0.7);
// Content blur clears from this many CSS px.
const double _contentBlurPx = 4;
const Duration _triggerTurn = Duration(milliseconds: 300);

double _clamp01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);

double _easeOutCubic(double v) => 1 - math.pow(1 - v, 3).toDouble();

({double rise, double spread}) _phases(double p) => (
  rise: _riseEase.transform(_clamp01(p / _rise)),
  spread: _easeOutCubic(_clamp01((p - _spread) / (_spreadEnd - _spread))),
);

double _bounceAt(double p) =>
    _bounce *
    math.sin(math.pi * _clamp01((p - _bounceFrom) / (_bounceTo - _bounceFrom)));

double _jellyAt(double p) {
  final x = _clamp01((p - _jellyFrom) / (1 - _jellyFrom));
  return _jelly *
      math.sin(2 * _jellySwings * math.pi * x) *
      math.pow(1 - x, 1.6);
}

double _riseSpeed(double p) {
  final x = _clamp01(p / _rise);
  final slope =
      (_riseEase.transform(math.min(1, x + 0.02)) -
          _riseEase.transform(math.max(0, x - 0.02))) /
      0.04;
  return _clamp01(slope / 2.4);
}

/// The outline of a drop at progress [p], between the trigger [t] and the pill
/// [target], both in the menu's coordinates.
RRect _dropShape(Rect t, Rect target, double p) {
  final ph = _phases(p);
  final fromX = t.center.dx;
  final fromY = t.center.dy;
  final toY = target.center.dy;
  final cx = fromX + (target.center.dx - fromX) * ph.spread;
  final cy =
      fromY + (toY - fromY) * ph.rise + (toY - fromY).sign * _bounceAt(p);
  final jelly = _jellyAt(p);
  final dropW = t.width * _dropW;
  final dropH = t.height * _dropH;
  final stretch = _stretch * _riseSpeed(p) * (1 - ph.spread);
  final land =
      _land *
      math.sin(math.pi * _clamp01((p - (_rise - 0.1)) / 0.22)) *
      (1 - ph.spread);
  final w =
      (dropW + (target.width - dropW) * ph.spread - stretch * 0.3 + land) *
      (1 + jelly);
  final h =
      (dropH + (target.height - dropH) * ph.spread + stretch - land) *
      (1 - jelly * _jellySquash);
  return RRect.fromRectAndRadius(
    Rect.fromCenter(center: Offset(cx, cy), width: w, height: h),
    Radius.circular(math.min(w, h) / 2),
  );
}

/// How much the goo is thick and how much the trigger swells right now.
({double moving, double leaving}) _gooState(List<double> progress) {
  var moving = 0.0;
  var leaving = 0.0;
  for (final p in progress) {
    moving = math.max(moving, math.sin(math.pi * _clamp01(p)));
    final rise = _phases(p).rise;
    if (p > 0.001 && rise < _neck) {
      leaving = math.max(leaving, math.sin(math.pi * rise / _neck));
    }
  }
  return (moving: moving, leaving: leaving);
}

// Without a tile mode the blur smears its edge pixels outward, and the threshold
// turns the smear into hard corners.
ui.ImageFilter _gooFilter(double sigma) =>
    ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma, tileMode: TileMode.decal);

/// Draws the trigger's copy and every drop, in the goo layer.
class _GooPainter extends CustomPainter {
  _GooPainter({
    required this.rootKey,
    required this.triggerKey,
    required this.pillKeys,
    required this.progress,
    required this.primary,
    required this.background,
  }) : super(repaint: Listenable.merge(progress));

  final GlobalKey rootKey;
  final GlobalKey triggerKey;
  final List<GlobalKey> pillKeys;
  final List<Animation<double>> progress;
  final Color primary;
  final Color background;

  static Rect? _rectOf(GlobalKey key, RenderBox root) {
    final box = key.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize || !box.attached) return null;
    final origin = box.localToGlobal(Offset.zero, ancestor: root);
    return origin & box.size;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final rootBox = rootKey.currentContext?.findRenderObject();
    if (rootBox is! RenderBox || !rootBox.hasSize) return;
    final trigger = _rectOf(triggerKey, rootBox);
    if (trigger == null) return;
    final values = [for (final p in progress) p.value];
    final state = _gooState(values);

    final swollen = Rect.fromCenter(
      center: trigger.center,
      width: trigger.width * (1 + _swell * state.leaving),
      height: trigger.height * (1 + _swell * state.leaving),
    );
    canvas.drawOval(swollen, Paint()..color = primary);

    for (var i = 0; i < pillKeys.length && i < values.length; i++) {
      final p = values[i];
      // At rest a drop is hidden under the trigger; once landed the pill covers
      // it. Neither is painted.
      if (p <= 0.001 || p >= 0.999) continue;
      final target = _rectOf(pillKeys[i], rootBox);
      if (target == null) continue;
      // The drop has the pill's colour, then takes the background as it spreads.
      final tint = _clamp01(_phases(p).spread / _phases(_revealAt).spread);
      canvas.drawRRect(
        _dropShape(trigger, target, p),
        Paint()..color = Color.lerp(primary, background, tint)!,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GooPainter oldDelegate) =>
      oldDelegate.primary != primary || oldDelegate.background != background;
}

/// A round trigger that opens a stack of action pills.
///
/// Each pill buds off the trigger as a drop, travels to its place and spreads
/// into shape before its label fades in; closing pulls them back. The layout is
/// fixed while closed, so the menu's size never changes when it opens.
///
/// Picking an action runs its `onSelect` and closes the menu unless
/// [closeOnSelect] is false. Escape closes it and returns focus to the trigger.
/// Tap anywhere outside to close.
///
/// ```dart
/// BeuiLiquidActionMenu(
///   items: [
///     BeuiLiquidActionItem(id: 'note', label: 'New note', onSelect: () {}),
///   ],
/// )
/// ```
class BeuiLiquidActionMenu extends StatefulWidget {
  /// Creates a menu of [items], listed top to bottom.
  const BeuiLiquidActionMenu({
    required this.items,
    this.open,
    this.defaultOpen = false,
    this.onOpenChanged,
    this.side = BeuiLiquidActionSide.top,
    this.align = BeuiLiquidActionAlign.end,
    this.gap = 10,
    this.closeOnSelect = true,
    this.icon,
    this.labels,
    super.key,
  });

  /// The actions, listed top to bottom.
  final List<BeuiLiquidActionItem> items;

  /// Whether the menu is open. Null when uncontrolled.
  final bool? open;

  /// Initial open state when uncontrolled. Default: false.
  final bool defaultOpen;

  /// Called when the menu opens or closes.
  final ValueChanged<bool>? onOpenChanged;

  /// The side of the trigger the actions rise toward. Default: top.
  final BeuiLiquidActionSide side;

  /// How the pills line up against the trigger. Default: end.
  final BeuiLiquidActionAlign align;

  /// Space between pills, and between the trigger and the nearest pill, in
  /// logical pixels. Default: 10.
  final double gap;

  /// Closes the menu after an action is picked. Default: true.
  final bool closeOnSelect;

  /// Icon in the trigger, turned 45 degrees while open. Default: a plus.
  final Widget? icon;

  /// Overrides for any string in [beuiLiquidActionMenuMessages].
  final Map<String, String>? labels;

  @override
  State<BeuiLiquidActionMenu> createState() => _BeuiLiquidActionMenuState();
}

class _PillAnimation {
  _PillAnimation(this.progress)
    : surface = CurvedAnimation(
        parent: progress,
        curve: Interval(_revealAt, _surfaceAt),
      ),
      icon = CurvedAnimation(parent: progress, curve: _iconIn),
      label = CurvedAnimation(parent: progress, curve: _labelIn);

  final SingleMotionController progress;
  final CurvedAnimation surface;
  final CurvedAnimation icon;
  final CurvedAnimation label;

  void dispose() {
    surface.dispose();
    icon.dispose();
    label.dispose();
    progress.dispose();
  }
}

class _BeuiLiquidActionMenuState extends State<BeuiLiquidActionMenu>
    with TickerProviderStateMixin {
  bool _uncontrolledOpen = false;
  // The open state the animations were last started for.
  late bool _animatedOpen;
  // The action picked last, which pulls back last so the choice reads.
  String? _picked;
  final Map<String, _PillAnimation> _anims = {};
  final Map<String, Timer> _timers = {};
  final GlobalKey _rootKey = GlobalKey();
  final GlobalKey _triggerKey = GlobalKey();
  final Map<String, GlobalKey> _pillKeys = {};
  final FocusNode _triggerFocus = FocusNode(debugLabel: 'liquid trigger');
  final FocusNode _rootFocus = FocusNode(
    debugLabel: 'liquid menu',
    canRequestFocus: false,
    skipTraversal: true,
  );

  bool get _open => widget.open ?? _uncontrolledOpen;

  @override
  void initState() {
    super.initState();
    _uncontrolledOpen = widget.defaultOpen;
    _animatedOpen = _open;
    for (final item in widget.items) {
      _ensure(item.id);
    }
  }

  @override
  void didUpdateWidget(covariant BeuiLiquidActionMenu oldWidget) {
    super.didUpdateWidget(oldWidget);
    for (final item in widget.items) {
      _ensure(item.id);
    }
    // Stop animating actions that were removed.
    final ids = {for (final item in widget.items) item.id};
    for (final id in _anims.keys.where((id) => !ids.contains(id)).toList()) {
      _timers.remove(id)?.cancel();
      _anims.remove(id)!.dispose();
      _pillKeys.remove(id);
    }
    if (_open != _animatedOpen) _sync();
  }

  @override
  void dispose() {
    for (final timer in _timers.values) {
      timer.cancel();
    }
    for (final anim in _anims.values) {
      anim.dispose();
    }
    _triggerFocus.dispose();
    _rootFocus.dispose();
    super.dispose();
  }

  _PillAnimation _ensure(String id) {
    final existing = _anims[id];
    if (existing != null) return existing;
    final progress = SingleMotionController(
      motion: const CurvedMotion(Duration(milliseconds: 650), Curves.linear),
      vsync: this,
      initialValue: _open ? 1 : 0,
    );
    return _anims[id] = _PillAnimation(progress);
  }

  GlobalKey _pillKeyFor(String id) => _pillKeys.putIfAbsent(id, GlobalKey.new);

  /// Slot in the stagger. Opening: the farthest pill leaves first. Closing: the
  /// nearest goes home first, except the picked one, which goes last.
  int _slotFor(int index) {
    final count = widget.items.length;
    int nearest(int i) =>
        widget.side == BeuiLiquidActionSide.top ? count - 1 - i : i;
    if (_open) return count - 1 - nearest(index);
    final pickedIndex = _picked == null
        ? -1
        : widget.items.indexWhere((item) => item.id == _picked);
    if (pickedIndex == -1) return nearest(index);
    if (index == pickedIndex) return count - 1;
    final n = nearest(index);
    final np = nearest(pickedIndex);
    return n - (n > np ? 1 : 0);
  }

  /// Starts every pill toward the current open state, staggered.
  void _sync() {
    _animatedOpen = _open;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final to = _open ? 1.0 : 0.0;
    for (var i = 0; i < widget.items.length; i++) {
      final id = widget.items[i].id;
      final controller = _ensure(id).progress;
      final from = controller.value;
      // Turned around mid-flight: carry on at once over the share left.
      final midFlight = from > 0.001 && from < 0.999;
      final full = reduce ? _reducedDuration : _duration;
      final seconds = midFlight ? full * (to - from).abs() : full;
      final delay = reduce || midFlight ? 0.0 : _slotFor(i) * _stagger;
      void go() {
        controller.motion = CurvedMotion(
          Duration(microseconds: math.max(1, (seconds * 1e6).round())),
          Curves.linear,
        );
        controller.animateTo(to);
      }

      _timers.remove(id)?.cancel();
      if (delay <= 0) {
        go();
      } else {
        _timers[id] = Timer(Duration(microseconds: (delay * 1e6).round()), () {
          _timers.remove(id);
          if (mounted) go();
        });
      }
    }
  }

  void _setOpen(bool next, {bool refocus = false, String? picked}) {
    if (next == _open) return;
    final focusInside = _rootFocus.hasFocus;
    _picked = picked;
    if (widget.open == null) {
      setState(() => _uncontrolledOpen = next);
      _sync();
    }
    // Controlled: the parent's new value starts the animation in didUpdateWidget.
    widget.onOpenChanged?.call(next);
    if (!next && refocus && focusInside) _triggerFocus.requestFocus();
  }

  void _select(BeuiLiquidActionItem item) {
    item.onSelect?.call();
    if (widget.closeOnSelect) _setOpen(false, refocus: true, picked: item.id);
  }

  @override
  Widget build(BuildContext context) {
    final t = BeuiTranslator.of(
      context,
      'LiquidActionMenu',
      beuiLiquidActionMenuMessages,
      widget.labels,
    );
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final open = _open;
    final top = widget.side == BeuiLiquidActionSide.top;
    final cross = switch (widget.align) {
      BeuiLiquidActionAlign.start => CrossAxisAlignment.start,
      BeuiLiquidActionAlign.center => CrossAxisAlignment.center,
      BeuiLiquidActionAlign.end => CrossAxisAlignment.end,
    };

    final pills = [
      for (var i = 0; i < widget.items.length; i++)
        _Pill(
          key: _pillKeyFor(widget.items[i].id),
          item: widget.items[i],
          anim: _ensure(widget.items[i].id),
          reduce: reduce,
          colors: colors,
          open: open,
          onPick: () => _select(widget.items[i]),
        ),
    ];

    final list = IgnorePointer(
      ignoring: !open,
      child: ExcludeFocus(
        // Closed pills stay laid out, but are inert.
        excluding: !open,
        child: ExcludeSemantics(
          excluding: !open,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: cross,
            spacing: widget.gap,
            children: pills,
          ),
        ),
      ),
    );

    final trigger = _Tap(
      label: t('trigger'),
      focusNode: _triggerFocus,
      enabled: true,
      expanded: open,
      borderRadius: BorderRadius.circular(999),
      onActivate: () => open ? _setOpen(false) : _toggleOpen(),
      builder: (context, _) => Container(
        width: 44,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: colors.primary,
        ),
        child: IconTheme(
          data: IconThemeData(size: 16, color: colors.primaryForeground),
          child: AnimatedRotation(
            turns: open && !reduce ? 45 / 360 : 0,
            duration: reduce ? Duration.zero : _triggerTurn,
            curve: beuiEaseOut,
            child:
                widget.icon ??
                (reduce && open
                    ? const Icon(LucideIcons.x)
                    : const Icon(LucideIcons.plus)),
          ),
        ),
      ),
    );

    // The trigger is first in the tree, so Tab goes from it into the actions;
    // the vertical direction puts the actions above it or below it on screen.
    final column = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: cross,
      spacing: widget.gap,
      verticalDirection: top ? VerticalDirection.up : VerticalDirection.down,
      children: [
        FocusTraversalOrder(
          order: const NumericFocusOrder(0),
          child: KeyedSubtree(key: _triggerKey, child: trigger),
        ),
        FocusTraversalOrder(
          order: const NumericFocusOrder(1),
          child: FocusTraversalGroup(child: list),
        ),
      ],
    );

    // Escape goes through BeuiOverlay's shared stack, so it works wherever focus
    // is and closes only the innermost layer. The menu itself stays in place.
    return BeuiOverlay(
      open: open,
      barrier: false,
      trapFocus: false,
      onDismiss: () => _setOpen(false, refocus: true),
      overlayBuilder: (context, animation, link) => const SizedBox.shrink(),
      child: TapRegion(
        onTapOutside: (_) {
          if (_open) _setOpen(false);
        },
        child: Focus(
          focusNode: _rootFocus,
          canRequestFocus: false,
          skipTraversal: true,
          child: FocusTraversalGroup(
            policy: OrderedTraversalPolicy(),
            child: Stack(
              key: _rootKey,
              clipBehavior: Clip.none,
              children: [
                if (!reduce)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: ExcludeSemantics(
                        child: _GooLayer(
                          rootKey: _rootKey,
                          triggerKey: _triggerKey,
                          pillKeys: [
                            for (final item in widget.items)
                              _pillKeyFor(item.id),
                          ],
                          progress: [
                            for (final item in widget.items)
                              _ensure(item.id).progress,
                          ],
                          primary: colors.primary,
                          background: colors.background,
                        ),
                      ),
                    ),
                  ),
                column,
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _toggleOpen() {
    _picked = null;
    _setOpen(true);
  }
}

/// The goo layer. It rebuilds only its filter each frame; the painter repaints
/// from the controllers without a rebuild.
class _GooLayer extends StatelessWidget {
  const _GooLayer({
    required this.rootKey,
    required this.triggerKey,
    required this.pillKeys,
    required this.progress,
    required this.primary,
    required this.background,
  });

  final GlobalKey rootKey;
  final GlobalKey triggerKey;
  final List<GlobalKey> pillKeys;
  final List<Animation<double>> progress;
  final Color primary;
  final Color background;

  @override
  Widget build(BuildContext context) {
    final painter = CustomPaint(
      painter: _GooPainter(
        rootKey: rootKey,
        triggerKey: triggerKey,
        pillKeys: pillKeys,
        progress: progress,
        primary: primary,
        background: background,
      ),
    );
    return AnimatedBuilder(
      animation: Listenable.merge(progress),
      child: painter,
      builder: (context, child) {
        final state = _gooState([for (final p in progress) p.value]);
        final sigma = _gooBlur + (_gooBlurActive - _gooBlur) * state.moving;
        // At rest there is one plain disc and nothing to melt together, so there
        // is no filter to pay for or to nibble at the disc's edge.
        if (state.moving <= 0.001) return child!;
        // The threshold is a layer of its own, not composed with the blur:
        // Impeller blurs at a low resolution, and a composed threshold would
        // turn those large pixels into a blocky edge.
        return ColorFiltered(
          colorFilter: ColorFilter.matrix(_gooMatrix),
          child: ImageFiltered(imageFilter: _gooFilter(sigma), child: child),
        );
      },
    );
  }
}

/// A press-and-activate target with a focus ring. Enter and Space work, and
/// screen readers get one button whose label is [label].
class _Tap extends StatefulWidget {
  const _Tap({
    required this.label,
    required this.enabled,
    required this.expanded,
    required this.borderRadius,
    required this.onActivate,
    required this.builder,
    this.focusNode,
  });

  final String label;
  final bool enabled;

  /// Whether what it opens is open, or null for a plain button.
  final bool? expanded;
  final BorderRadius borderRadius;
  final VoidCallback onActivate;
  final Widget Function(BuildContext context, bool pressed) builder;
  final FocusNode? focusNode;

  @override
  State<_Tap> createState() => _TapState();
}

class _TapState extends State<_Tap> {
  bool _pressed = false;
  bool _focused = false;

  void _activate() {
    if (widget.enabled) widget.onActivate();
  }

  void _release() {
    if (_pressed && mounted) setState(() => _pressed = false);
  }

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: BeuiFocusableDetector(
        enabled: widget.enabled,
        focusNode: widget.focusNode,
        mouseCursor: widget.enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _activate();
              return null;
            },
          ),
        },
        onShowFocusHighlight: (value) {
          if (mounted) setState(() => _focused = value);
        },
        child: Semantics(
          // Its own node, or its bounds would be the whole menu's.
          container: true,
          button: true,
          enabled: widget.enabled,
          expanded: widget.expanded,
          label: widget.label,
          onTap: widget.enabled ? _activate : null,
          excludeSemantics: true,
          child: Listener(
            onPointerDown: (_) {
              if (widget.enabled && !_pressed) setState(() => _pressed = true);
            },
            onPointerUp: (_) => _release(),
            onPointerCancel: (_) => _release(),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.enabled ? _activate : null,
              child: BeuiFocusRing(
                focused: _focused,
                borderRadius: widget.borderRadius,
                child: widget.builder(context, _pressed && widget.enabled),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One action pill: the outline and its jelly, then the icon and label.
class _Pill extends StatefulWidget {
  const _Pill({
    required this.item,
    required this.anim,
    required this.reduce,
    required this.colors,
    required this.open,
    required this.onPick,
    super.key,
  });

  final BeuiLiquidActionItem item;
  final _PillAnimation anim;
  final bool reduce;
  final BeuiColors colors;
  final bool open;
  final VoidCallback onPick;

  @override
  State<_Pill> createState() => _PillState();
}

class _PillState extends State<_Pill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    final enabled = !widget.item.disabled;
    final reduce = widget.reduce;
    final textColor = enabled ? colors.foreground : colors.mutedForeground;
    final progress = widget.anim.progress;

    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.item.icon != null) ...[
          // The icon and the label each fade in and clear a blur, in turn.
          _Reveal(
            animation: widget.anim.icon,
            reduce: reduce,
            child: IconTheme(
              data: IconThemeData(size: 16, color: textColor),
              child: widget.item.icon!,
            ),
          ),
          const SizedBox(width: 8),
        ],
        _Reveal(
          animation: widget.anim.label,
          reduce: reduce,
          child: Text(
            widget.item.label,
            style: TextStyle(fontSize: 14, color: textColor),
          ),
        ),
      ],
    );

    // Jelly: the surface widens and flattens with the drop's wobble, and
    // narrows and grows back. The text is laid out on top, never warped.
    final surface = AnimatedBuilder(
      animation: progress,
      builder: (context, child) {
        final jelly = reduce ? 0.0 : _jellyAt(progress.value);
        return Transform.scale(
          scaleX: 1 + jelly,
          scaleY: 1 - jelly * _jellySquash,
          child: child,
        );
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        decoration: BoxDecoration(
          color: _hovered && enabled ? colors.muted : colors.background,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: colors.borderStrong),
        ),
      ),
    );

    final pill = _Tap(
      label: widget.item.label,
      enabled: enabled,
      expanded: null,
      borderRadius: BorderRadius.circular(999),
      onActivate: widget.onPick,
      builder: (context, pressed) => MouseRegion(
        onEnter: (_) {
          if (mounted) setState(() => _hovered = true);
        },
        onExit: (_) {
          if (mounted) setState(() => _hovered = false);
        },
        child: SingleMotionBuilder(
          value: pressed && !reduce ? 1 : 0,
          motion: _jellyPress,
          builder: (context, press, child) => Transform.scale(
            scaleX: 1 + 0.06 * press,
            scaleY: 1 - 0.12 * press,
            child: child,
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(child: surface),
              Container(
                // No alignment here: a Container with one fills the width.
                constraints: const BoxConstraints(minHeight: 36),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: content,
              ),
            ],
          ),
        ),
      ),
    );

    // The whole pill fades in over its landing, from the outline onward.
    // Reduced motion has no landing, so it fades over the whole run.
    return FadeTransition(
      opacity: reduce ? widget.anim.progress : widget.anim.surface,
      child: pill,
    );
  }
}

/// Fades a piece of a pill in and clears its blur over the same window.
///
/// [animation] runs 0 to 1 across the piece's share of the reveal. Reduced
/// motion keeps the fade and drops the blur.
class _Reveal extends StatelessWidget {
  const _Reveal({
    required this.animation,
    required this.reduce,
    required this.child,
  });

  final Animation<double> animation;
  final bool reduce;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: reduce ? kAlwaysCompleteAnimation : animation,
      child: AnimatedBuilder(
        animation: animation,
        child: child,
        builder: (context, child) {
          if (reduce) return child!;
          final sigma =
              beuiBlurSigma(_contentBlurPx) * (1 - _clamp01(animation.value));
          if (sigma <= 0.01) return child!;
          return ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
            child: child,
          );
        },
      ),
    );
  }
}
