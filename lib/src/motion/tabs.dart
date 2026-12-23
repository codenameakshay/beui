import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../locale/beui_locale.dart';
import '../sound/sound_provider.dart';
import '../sound/sounds.dart';
import '../theme/beui_colors.dart';
import '../tokens/icons.dart';
import '../tokens/motion.dart';
import '_engine.dart';
import '_input_modality.dart';

/// Source `tabs.tsx` settles without overshoot so scrollable lists do not grow
/// transient scrollbars. This is deliberately not the shared layout spring.
const _indicatorSpring = SpringMotion(
  SpringDescription(mass: 1.2, stiffness: 245, damping: 36),
);

/// Test handle on the gliding indicator, so motion tests can read its bounds.
@visibleForTesting
const beuiTabsIndicatorKey = ValueKey<String>('beui_tabs_indicator');

/// The three tab looks from the source.
enum BeuiTabsVariant {
  /// Rounded pill that slides behind the active tab (filled `bg-primary`).
  pill,

  /// Fully rounded segmented control; same sliding-fill trick as [pill].
  segment,

  /// A thin underline that glides along the bottom edge.
  underline,
}

/// When a trigger's [BeuiTab.icon] is shown.
enum BeuiTabsIcons {
  /// Icon is visible on every trigger (source `"always"`).
  always,

  /// Icon springs open only on the selected tab (source `"selected"`).
  selected,
}

/// Space between a selected-only icon and its label, in logical pixels.
const double _iconGap = 6;

/// English defaults for [BeuiTabs]. Pass [BeuiTabs.labels] to override one, or
/// a [BeuiLocaleProvider] to translate the whole app.
const Map<String, String> beuiTabsMessages = {
  'scrollLeft': 'Scroll tabs left',
  'scrollRight': 'Scroll tabs right',
};

/// A single tab: a [value], its [label], optional [icon], and optional
/// [content] panel.
@immutable
class BeuiTab<T> {
  /// Creates a tab.
  const BeuiTab({
    required this.value,
    required this.label,
    this.icon,
    this.content,
    this.selectedLabelStyle,
  });

  /// This tab's value.
  final T value;

  /// The trigger label (usually a [Text]).
  final Widget label;

  /// Optional icon before the label. Size-3.5 (14px) in the source preview.
  final Widget? icon;

  /// Optional panel shown below the bar when this tab is active.
  final Widget? content;

  /// Merged over the label's style while this tab is selected, e.g. a
  /// `color` that differs from the pill's fill. Source `labelClassName`.
  final TextStyle? selectedLabelStyle;
}

/// Animated tabs with a gliding active indicator — the Flutter port of beUI's
/// `tabs` (pill / segment / underline).
///
/// The indicator is a shared element: one pill/line is measured against the
/// active trigger and springs to it (position **and** size) with the
/// component-local indicator spring, the analog of the source's `layoutId`.
/// The active panel fades up; the text colour cross-fades as the pill passes.
///
/// Controlled **or** uncontrolled (per the source): pass [value] + [onChanged],
/// or seed [defaultValue]. Keyboard: arrows move (and wrap) the selection,
/// Enter/Space activates the focused tab.
///
/// Reduced motion snaps the indicator to the active tab (no glide — `motor`'s
/// NoMotion freezes at the source, so it is rendered at target) and drops the
/// panel's slide, keeping the fade. See `docs/PORTING_SPEC.md` §1.
class BeuiTabs<T> extends StatefulWidget {
  /// Creates a tab bar from [tabs].
  const BeuiTabs({
    required this.tabs,
    this.value,
    this.defaultValue,
    this.onChanged,
    this.variant = BeuiTabsVariant.pill,
    this.icons = BeuiTabsIcons.always,
    this.wrap = false,
    this.gap,
    this.listBorderRadius,
    this.triggerPadding,
    this.sound = false,
    this.labels,
    super.key,
  });

  /// The tabs, in order.
  final List<BeuiTab<T>> tabs;

  /// The selected value (controlled). When null, the bar holds its own state.
  final T? value;

  /// The initial selection when uncontrolled.
  final T? defaultValue;

  /// Called with the newly selected value.
  final ValueChanged<T>? onChanged;

  /// Which look to render.
  final BeuiTabsVariant variant;

  /// When a trigger [BeuiTab.icon] is shown. `"selected"` springs the icon
  /// open only on the active tab.
  final BeuiTabsIcons icons;

  /// Flows the triggers onto multiple centred runs instead of one row — the
  /// source's `TabsList className="flex-wrap justify-center"`. The indicator
  /// still measures each trigger's rect, so it glides between runs.
  final bool wrap;

  /// Gap between triggers, overriding the variant default (source list
  /// `gap-*`: `gap-1` for pill/underline, `gap-0` for segment).
  final double? gap;

  /// The list's corner radius, overriding the variant default (source list
  /// `rounded-*`).
  final BorderRadiusGeometry? listBorderRadius;

  /// Each trigger's padding, overriding the variant default (source trigger
  /// `px-* py-*`).
  final EdgeInsetsGeometry? triggerPadding;

  /// Plays the select sound when the user really changes the tab. Off by
  /// default; a [BeuiSoundProvider] can mute it app-wide.
  final bool sound;

  /// Overrides for the scroll buttons' names, over [BeuiLocaleProvider] and
  /// the English defaults in [beuiTabsMessages].
  final Map<String, String>? labels;

  @override
  State<BeuiTabs<T>> createState() => _BeuiTabsState<T>();
}

class _BeuiTabsState<T> extends State<BeuiTabs<T>> {
  final GlobalKey _stackKey = GlobalKey();
  late Map<T, GlobalKey> _triggerKeys;
  late Map<T, FocusNode> _focusNodes;
  T? _internal;
  Rect? _indicator;

  bool get _controlled => widget.value != null;
  T? get _current => _controlled ? widget.value : _internal;

  @override
  void initState() {
    super.initState();
    _internal = widget.defaultValue ?? widget.tabs.first.value;
    _rebuildMaps();
  }

  @override
  void didUpdateWidget(BeuiTabs<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A controlled value that goes back to null drops the control, and the
    // selection resets to the uncontrolled default rather than a stale pick.
    if (oldWidget.value != null && widget.value == null) {
      _internal = widget.defaultValue ?? widget.tabs.first.value;
    }
    final values = widget.tabs.map((t) => t.value).toSet();
    if (values.length != _triggerKeys.length ||
        !values.containsAll(_triggerKeys.keys)) {
      for (final node in _focusNodes.values) {
        node.dispose();
      }
      _rebuildMaps();
    }
  }

  void _rebuildMaps() {
    _triggerKeys = {for (final t in widget.tabs) t.value: GlobalKey()};
    _focusNodes = {for (final t in widget.tabs) t.value: FocusNode()};
  }

  @override
  void dispose() {
    for (final node in _focusNodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  void _select(T next) {
    // Only a real change makes a sound; re-picking the selected tab is silent.
    if (next != _current) {
      beuiPlaySound(context, BeuiSounds.select, enabled: widget.sound);
    }
    if (!_controlled) setState(() => _internal = next);
    widget.onChanged?.call(next);
  }

  void _move(T from, int delta) {
    final values = widget.tabs.map((t) => t.value).toList();
    final i = values.indexOf(from);
    if (i < 0) return;
    final next = values[(i + delta) % values.length];
    _select(next);
    _focusNodes[next]?.requestFocus();
  }

  void _jump(int index) {
    final values = widget.tabs.map((t) => t.value).toList();
    if (values.isEmpty) return;
    final i = index < 0 ? values.length - 1 : index.clamp(0, values.length - 1);
    final next = values[i];
    _select(next);
    _focusNodes[next]?.requestFocus();
  }

  void _measure() {
    if (!mounted) return;
    final stackBox = _stackKey.currentContext?.findRenderObject() as RenderBox?;
    final box = _current == null
        ? null
        : _triggerKeys[_current]?.currentContext?.findRenderObject()
              as RenderBox?;
    Rect? next;
    if (stackBox != null && box != null && box.hasSize) {
      final topLeft = stackBox.globalToLocal(box.localToGlobal(Offset.zero));
      final rect = topLeft & box.size;
      next = switch (widget.variant) {
        // Source `bottom-0 h-px` sits inside the trigger's final pixel.
        BeuiTabsVariant.underline => Rect.fromLTWH(
          rect.left,
          rect.bottom - 1,
          rect.width,
          1,
        ),
        _ => rect,
      };
    }
    if (next != _indicator) setState(() => _indicator = next);
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());

    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final variant = widget.variant;
    final tabStop = widget.tabs.any((tab) => tab.value == _current)
        ? _current
        : widget.tabs.first.value;

    final triggers = <Widget>[];
    for (final tab in widget.tabs) {
      _focusNodes[tab.value]!.skipTraversal = tab.value != tabStop;
      triggers.add(
        _TabTrigger(
          key: ValueKey(tab.value),
          measureKey: _triggerKeys[tab.value]!,
          focusNode: _focusNodes[tab.value]!,
          label: tab.label,
          icon: tab.icon,
          icons: widget.icons,
          variant: variant,
          padding: widget.triggerPadding,
          active: tab.value == _current,
          selectedLabelStyle: tab.selectedLabelStyle,
          onSelect: () => _select(tab.value),
          onMove: (delta) => _move(tab.value, delta),
          onJump: _jump,
        ),
      );
    }

    final gap = widget.gap ?? (variant == BeuiTabsVariant.segment ? 0.0 : 4.0);
    final row = widget.wrap
        ? Wrap(
            alignment: WrapAlignment.center,
            runAlignment: WrapAlignment.center,
            spacing: gap,
            runSpacing: gap,
            children: triggers,
          )
        : Row(mainAxisSize: MainAxisSize.min, spacing: gap, children: triggers);

    final indicatorLayer = _indicator == null
        ? const SizedBox.shrink()
        : Positioned.fill(
            child: IgnorePointer(
              child: _Indicator(
                target: _indicator!,
                variant: variant,
                color: colors.primary,
                reduce: reduce,
              ),
            ),
          );

    final stack = Stack(
      key: _stackKey,
      // A wrapped list shrink-wraps to its widest run, so the Stack's default
      // top-start placement would pin those runs to the left of a stretched
      // list. Centre them, matching the source's `justify-center`. Harmless in
      // row mode, where the Stack is already the row's width.
      alignment: widget.wrap ? Alignment.center : AlignmentDirectional.topStart,
      clipBehavior: variant == BeuiTabsVariant.underline
          ? Clip.none
          : Clip.hardEdge,
      children: variant == BeuiTabsVariant.underline
          ? [row, indicatorLayer] // line on top
          : [indicatorLayer, row], // pill behind the text
    );

    final list = Semantics(
      container: true,
      explicitChildNodes: true,
      child: DecoratedBox(
        decoration: _listDecoration(variant, colors),
        child: Padding(padding: _listPadding(variant), child: stack),
      ),
    );

    final t = BeuiTranslator.of(
      context,
      'tabs',
      beuiTabsMessages,
      widget.labels,
    );
    final hosted = widget.wrap
        ? list
        : LayoutBuilder(
            builder: (context, constraints) {
              return _TabsOverflowHost(
                maxWidth:
                    constraints.hasBoundedWidth && constraints.maxWidth.isFinite
                    ? constraints.maxWidth
                    : 448,
                variant: variant,
                colors: colors,
                scrollLeftLabel: t('scrollLeft'),
                scrollRightLabel: t('scrollRight'),
                child: list,
              );
            },
          );

    // The list (TabsList) is `inline-flex` in the source — content-sized and
    // left-aligned within its block. Keep the widget content-sized; the parent
    // decides placement (don't be greedy).
    final activeContent = _activeContent();
    if (activeContent == null) return hosted;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        hosted,
        const SizedBox(height: 16), // mt-4
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          switchInCurve: beuiEaseOut,
          // Default layoutBuilder stacks children centered, which makes the
          // panel text drift to center mid-transition then snap left. Keep it
          // left-aligned throughout.
          layoutBuilder: (currentChild, previousChildren) => Stack(
            alignment: Alignment.centerLeft,
            children: [...previousChildren, ?currentChild],
          ),
          transitionBuilder: (child, animation) {
            final fade = FadeTransition(opacity: animation, child: child);
            if (reduce) return fade;
            return AnimatedBuilder(
              animation: animation,
              builder: (context, _) => Transform.translate(
                offset: Offset(0, (1 - animation.value) * 4), // y: 4 → 0
                child: fade,
              ),
            );
          },
          child: KeyedSubtree(key: ValueKey(_current), child: activeContent),
        ),
      ],
    );
  }

  Widget? _activeContent() {
    if (!widget.tabs.any((t) => t.content != null)) return null;
    for (final tab in widget.tabs) {
      if (tab.value == _current) return tab.content ?? const SizedBox.shrink();
    }
    return const SizedBox.shrink();
  }

  Decoration _listDecoration(BeuiTabsVariant variant, BeuiColors colors) {
    return switch (variant) {
      BeuiTabsVariant.pill => BoxDecoration(
        color: colors.card,
        borderRadius: widget.listBorderRadius ?? BorderRadius.circular(9999),
      ),
      BeuiTabsVariant.segment => BoxDecoration(
        color: colors.card,
        borderRadius:
            widget.listBorderRadius ??
            BorderRadius.circular(9999), // rounded-full
      ),
      BeuiTabsVariant.underline => BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
    };
  }

  EdgeInsets _listPadding(BeuiTabsVariant variant) {
    return switch (variant) {
      BeuiTabsVariant.pill => const EdgeInsets.all(4),
      BeuiTabsVariant.segment => const EdgeInsets.all(2),
      BeuiTabsVariant.underline => EdgeInsets.zero,
    };
  }
}

/// The gliding indicator (pill / segment fill, or underline). Springs to
/// [target]; under [reduce] it is placed directly at the target (snap), since
/// motor's NoMotion would freeze it at the source.
class _Indicator extends StatelessWidget {
  const _Indicator({
    required this.target,
    required this.variant,
    required this.color,
    required this.reduce,
  });

  final Rect target;
  final BeuiTabsVariant variant;
  final Color color;
  final bool reduce;

  BorderRadius _radius(Rect r) => switch (variant) {
    BeuiTabsVariant.pill => BorderRadius.circular(r.height / 2),
    BeuiTabsVariant.segment => BorderRadius.circular(r.height / 2),
    BeuiTabsVariant.underline => BorderRadius.zero,
  };

  Widget _at(Rect r) => Transform.translate(
    offset: r.topLeft,
    child: Align(
      alignment: Alignment.topLeft,
      child: Container(
        key: beuiTabsIndicatorKey,
        width: r.width,
        height: r.height,
        decoration: BoxDecoration(color: color, borderRadius: _radius(r)),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (reduce) return _at(target);
    return MotionBuilder<Rect>(
      value: target,
      motion: _indicatorSpring,
      converter: const RectMotionConverter(),
      builder: (context, r, _) => _at(r),
    );
  }
}

class _TabTrigger extends StatefulWidget {
  const _TabTrigger({
    required this.measureKey,
    required this.focusNode,
    required this.label,
    required this.icon,
    required this.icons,
    required this.variant,
    required this.padding,
    required this.active,
    required this.selectedLabelStyle,
    required this.onSelect,
    required this.onMove,
    required this.onJump,
    super.key,
  });

  final GlobalKey measureKey;
  final FocusNode focusNode;
  final Widget label;
  final Widget? icon;
  final BeuiTabsIcons icons;
  final BeuiTabsVariant variant;
  final EdgeInsetsGeometry? padding;
  final bool active;
  final TextStyle? selectedLabelStyle;
  final VoidCallback onSelect;
  final ValueChanged<int> onMove;
  final ValueChanged<int> onJump;

  @override
  State<_TabTrigger> createState() => _TabTriggerState();
}

class _TabTriggerState extends State<_TabTrigger> {
  bool _hovered = false;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    BeuiInputModality.attach();
    BeuiInputModality.keyboard.addListener(_onModality);
  }

  @override
  void dispose() {
    BeuiInputModality.keyboard.removeListener(_onModality);
    BeuiInputModality.detach();
    super.dispose();
  }

  void _onModality() {
    if (mounted) setState(() {});
  }

  /// Keyboard focus only: a pointer press moves focus without drawing the mark.
  bool get _focusVisible => _focused && BeuiInputModality.keyboard.value;

  void _onFocusChange(bool focused) {
    setState(() => _focused = focused);
    if (focused) _revealInScroller();
  }

  /// A tab the scrolling list clipped comes into view when it takes focus, as a
  /// focused element does in a browser.
  void _revealInScroller() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_focused || Scrollable.maybeOf(context) == null) return;
      final reduce = MediaQuery.disableAnimationsOf(context);
      Scrollable.ensureVisible(
        context,
        duration: reduce ? Duration.zero : const Duration(milliseconds: 280),
        curve: beuiEaseOut,
      );
    });
  }

  Color _textColor(BeuiColors colors) {
    if (widget.active) {
      return widget.variant == BeuiTabsVariant.underline
          ? colors.foreground
          : colors.primaryForeground;
    }
    return _hovered ? colors.foreground : colors.mutedForeground;
  }

  EdgeInsetsGeometry get _padding =>
      widget.padding ??
      (widget.variant == BeuiTabsVariant.underline
          // 44px tall, with the label centred: 9 + 20 + 15 (source min-h-[44px]).
          ? const EdgeInsets.only(left: 12, right: 12, top: 9, bottom: 15)
          : const EdgeInsets.symmetric(horizontal: 14, vertical: 6));

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    // `text-sm` is 14px/20px. Without an explicit line box the trigger renders
    // ~3px shorter than the source (29 vs 32). Built from the ambient style, not
    // from scratch: AnimatedDefaultTextStyle *replaces* the inherited
    // DefaultTextStyle, so a bare TextStyle would drop the host font family.
    var textStyle = DefaultTextStyle.of(context).style.copyWith(
      fontSize: 14,
      height: 20 / 14,
      fontWeight: FontWeight.w500,
      letterSpacing: 0, // tracking-normal
      color: _textColor(colors),
    );
    if (widget.active && widget.selectedLabelStyle != null) {
      textStyle = textStyle.merge(widget.selectedLabelStyle);
    }

    Widget content = Container(
      key: widget.measureKey,
      padding: _padding,
      // Drawn inside the tab's own box, so the scrolling list cannot clip it.
      // Upstream uses muted foreground for every variant, not the focus ring.
      foregroundDecoration: _focusVisible
          ? BoxDecoration(
              borderRadius: switch (widget.variant) {
                BeuiTabsVariant.underline => BorderRadius.circular(
                  8,
                ), // rounded-lg
                _ => BorderRadius.circular(9999), // rounded-full
              },
              border: Border.all(color: colors.mutedForeground, width: 2),
            )
          : null,
      // `widthFactor: 1` sizes the trigger to its label; a bare
      // `Container(alignment:)` fills whatever bounded width it is given, which
      // in a `Wrap` inflates every trigger to full width and puts each on its
      // own run. Height hugs the label too: a fill would stretch the tab, and
      // with it the whole list, to the height of any loose parent.
      child: Align(
        alignment: Alignment.center,
        widthFactor: 1,
        heightFactor: 1,
        child: AnimatedDefaultTextStyle(
          duration: const Duration(milliseconds: 150),
          // Built from the ambient style, not from scratch: `AnimatedDefaultText
          // Style` *replaces* the inherited `DefaultTextStyle`, so a bare
          // `TextStyle` here would drop the host font family and render the
          // trigger in the platform fallback face.
          style: textStyle,
          child: IconTheme.merge(
            data: IconThemeData(size: 14, color: _textColor(colors)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.icon != null)
                  _TriggerIcon(
                    icon: widget.icon!,
                    active: widget.active,
                    mode: widget.icons,
                  ),
                widget.label,
              ],
            ),
          ),
        ),
      ),
    );

    return FocusableActionDetector(
      focusNode: widget.focusNode,
      mouseCursor: SystemMouseCursors.click,
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.arrowRight): _MoveIntent(1),
        SingleActivator(LogicalKeyboardKey.arrowDown): _MoveIntent(1),
        SingleActivator(LogicalKeyboardKey.arrowLeft): _MoveIntent(-1),
        SingleActivator(LogicalKeyboardKey.arrowUp): _MoveIntent(-1),
        SingleActivator(LogicalKeyboardKey.home): _JumpIntent(0),
        SingleActivator(LogicalKeyboardKey.end): _JumpIntent(-1),
      },
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onSelect();
            return null;
          },
        ),
        _MoveIntent: CallbackAction<_MoveIntent>(
          onInvoke: (intent) {
            widget.onMove(intent.delta);
            return null;
          },
        ),
        _JumpIntent: CallbackAction<_JumpIntent>(
          onInvoke: (intent) {
            widget.onJump(intent.index);
            return null;
          },
        ),
      },
      onFocusChange: _onFocusChange,
      child: Semantics(
        selected: widget.active,
        button: true,
        // A MouseRegion, not the focus detector's hover hook: that hook goes quiet
        // after any touch, and a touch never produces a hover here.
        child: MouseRegion(
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (_) => widget.focusNode.requestFocus(),
            onTap: () {
              widget.focusNode.requestFocus();
              widget.onSelect();
            },
            child: content,
          ),
        ),
      ),
    );
  }
}

class _MoveIntent extends Intent {
  const _MoveIntent(this.delta);
  final int delta;
}

class _JumpIntent extends Intent {
  const _JumpIntent(this.index);
  final int index;
}

/// Icon before a trigger label. Always visible, or springing open only when
/// the tab is selected (source `TriggerIcon` + `SPRING_SWAP`).
class _TriggerIcon extends StatelessWidget {
  const _TriggerIcon({
    required this.icon,
    required this.active,
    required this.mode,
  });

  final Widget icon;
  final bool active;
  final BeuiTabsIcons mode;

  @override
  Widget build(BuildContext context) {
    if (mode == BeuiTabsIcons.always) {
      return Padding(
        padding: const EdgeInsets.only(right: _iconGap),
        child: ExcludeSemantics(child: icon),
      );
    }
    final motion = motionFor(context, beuiSpringSwap, isMovement: true);
    return SingleMotionBuilder(
      value: active ? 1.0 : 0.0,
      motion: motion,
      builder: (context, t, _) {
        return ClipRect(
          child: Align(
            alignment: Alignment.centerLeft,
            widthFactor: t.clamp(0.0, 1.0),
            child: Opacity(
              opacity: t.clamp(0.0, 1.0),
              child: Transform.scale(
                scale: 0.6 + 0.4 * t.clamp(0.0, 1.0),
                child: Padding(
                  padding: EdgeInsets.only(right: _iconGap * t.clamp(0.0, 1.0)),
                  child: ExcludeSemantics(child: icon),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Horizontal overflow host: edge fades + arrow buttons when the tab list is
/// wider than its parent (source `TabsList` overflow chrome).
class _TabsOverflowHost extends StatefulWidget {
  const _TabsOverflowHost({
    required this.maxWidth,
    required this.variant,
    required this.colors,
    required this.scrollLeftLabel,
    required this.scrollRightLabel,
    required this.child,
  });

  final double maxWidth;
  final BeuiTabsVariant variant;
  final BeuiColors colors;
  final String scrollLeftLabel;
  final String scrollRightLabel;
  final Widget child;

  @override
  State<_TabsOverflowHost> createState() => _TabsOverflowHostState();
}

class _TabsOverflowHostState extends State<_TabsOverflowHost> {
  final ScrollController _controller = ScrollController();
  bool _overflow = false;
  bool _left = false;
  bool _right = false;
  final GlobalKey _listKey = GlobalKey();
  double? _listHeight;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_syncEdges);
  }

  @override
  void dispose() {
    _controller.removeListener(_syncEdges);
    _controller.dispose();
    super.dispose();
  }

  void _syncEdges() {
    if (!_controller.hasClients) return;
    final pos = _controller.position;
    final overflow = pos.maxScrollExtent > 1;
    final left = overflow && pos.pixels > 1;
    final right = overflow && pos.pixels < pos.maxScrollExtent - 1;
    if (overflow != _overflow || left != _left || right != _right) {
      setState(() {
        _overflow = overflow;
        _left = left;
        _right = right;
      });
    }
  }

  /// Takes the list's height from its layout: the scroll view below fills any
  /// height it is given, but the source's list is inline and sizes to its tabs.
  void _measureList() {
    if (!mounted) return;
    final box = _listKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final height = box.size.height;
    if (height != _listHeight) setState(() => _listHeight = height);
  }

  void _scroll(double direction) {
    if (!_controller.hasClients) return;
    final delta = direction * _controller.position.viewportDimension * 0.8;
    final reduce = MediaQuery.disableAnimationsOf(context);
    _controller.animateTo(
      (_controller.offset + delta).clamp(
        0.0,
        _controller.position.maxScrollExtent,
      ),
      duration: reduce ? Duration.zero : const Duration(milliseconds: 280),
      curve: beuiEaseOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _syncEdges();
        _measureList();
      }
    });

    final radius = switch (widget.variant) {
      BeuiTabsVariant.pill => BorderRadius.circular(9999),
      BeuiTabsVariant.segment => BorderRadius.circular(9999),
      BeuiTabsVariant.underline => BorderRadius.zero,
    };

    final scroller = NotificationListener<ScrollNotification>(
      onNotification: (_) {
        _syncEdges();
        return false;
      },
      child: SingleChildScrollView(
        controller: _controller,
        scrollDirection: Axis.horizontal,
        child: KeyedSubtree(key: _listKey, child: widget.child),
      ),
    );

    Widget fade({required bool left}) {
      return IgnorePointer(
        child: Container(
          width: 40,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: left ? Alignment.centerLeft : Alignment.centerRight,
              end: left ? Alignment.centerRight : Alignment.centerLeft,
              colors: [
                widget.colors.card,
                widget.colors.card.withValues(alpha: 0),
              ],
            ),
          ),
        ),
      );
    }

    Widget arrow({required bool left, required bool enabled}) {
      return SizedBox(
        width: 36,
        child: IconButton(
          padding: EdgeInsets.zero,
          visualDensity: VisualDensity.compact,
          onPressed: enabled ? () => _scroll(left ? -1 : 1) : null,
          icon: Icon(
            left ? LucideIcons.chevron_left : LucideIcons.chevron_right,
            size: 20,
            color: widget.colors.foreground,
          ),
          tooltip: left ? widget.scrollLeftLabel : widget.scrollRightLabel,
        ),
      );
    }

    final body = Align(
      alignment: Alignment.centerLeft,
      heightFactor: 1,
      child: SizedBox(
        width: widget.maxWidth,
        height: _listHeight,
        child: ClipRect(
          child: !_overflow
              ? scroller
              : DecoratedBox(
                  decoration: BoxDecoration(
                    color: widget.variant == BeuiTabsVariant.underline
                        ? null
                        : widget.colors.card,
                    borderRadius: radius,
                  ),
                  child: Stack(
                    alignment: Alignment.centerLeft,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 36),
                        child: scroller,
                      ),
                      if (_left)
                        Positioned(
                          left: 36,
                          top: 0,
                          bottom: 0,
                          child: fade(left: true),
                        ),
                      if (_right)
                        Positioned(
                          right: 36,
                          top: 0,
                          bottom: 0,
                          child: fade(left: false),
                        ),
                      Positioned(
                        left: 0,
                        top: 0,
                        bottom: 0,
                        child: arrow(left: true, enabled: _left),
                      ),
                      Positioned(
                        right: 0,
                        top: 0,
                        bottom: 0,
                        child: arrow(left: false, enabled: _right),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
    // Hidden until the list is measured, so the first frame is never oversized.
    return _listHeight == null ? Opacity(opacity: 0, child: body) : body;
  }
}
