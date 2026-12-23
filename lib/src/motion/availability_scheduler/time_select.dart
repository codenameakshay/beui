import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../overlay/beui_overlay.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/icons.dart';
import '../../tokens/motion.dart';
import '../../tokens/shadows.dart';
import '../_anchored_panel.dart';
import '../_engine.dart';
import '../_press_target.dart';
import 'types.dart';

/// Row height of one option in the dropdown list — `py-1.5 text-sm`
/// (6 + 20 + 6), and taller with large text.
double _optionExtentOf(BuildContext context) =>
    12 + MediaQuery.textScalerOf(context).scale(14) * 20 / 14;

/// Padding around the option list (`p-1`).
const double _listPadding = 4;

/// `max-h-56` (14rem) — the panel caps its height and scrolls the options
/// instead of unfolding them all (source `time-select.tsx`).
const double _panelMaxHeight = 224;

/// The option labels: `text-sm` with tabular figures, the style they are drawn
/// in and measured by.
const TextStyle _optionTextStyle = TextStyle(
  fontSize: 14,
  height: 20 / 14,
  fontFeatures: [FontFeature.tabularFigures()],
);

/// A time field — the Flutter port of the scheduler's `time-select.tsx`.
///
/// The source composes the library `Select` with its list capped; this builds
/// the same dropdown on the shared [BeuiOverlay] foundation (root overlay, Esc /
/// tap-outside dismiss, focus trap). It opens upward near the bottom of the
/// screen, where a panel below would be cut off. The trigger
/// reads like an input field showing the current value's clock time in tabular
/// figures; opening springs a capped, scrollable option panel out just below it
/// on `SPRING_PANEL` ([beuiSpringPanel]) and scrolls the selected option into
/// view.
///
/// Keyboard, as a listbox: Enter, Space or Down opens the panel with the
/// selected option highlighted. Up and Down move the highlight, Home and End
/// jump to the first and last option, Enter or Space chooses it, and Escape
/// closes without choosing. Closing returns focus to the field.
///
/// When [live] is false (the range is on its way out, or its day is off) an
/// open panel closes at once: nothing else would ever close it.
///
/// Reduced motion drops the scale/offset and fades the panel in on opacity only.
///
/// Internal to the scheduler — not part of the public surface.
class TimeSelect extends StatefulWidget {
  /// Creates a time select.
  const TimeSelect({
    required this.value,
    required this.options,
    required this.onChanged,
    required this.timeLabel,
    this.live = true,
    super.key,
  });

  /// Current `"HH:mm"` value.
  final String value;

  /// Selectable options.
  final List<BeuiTimeOption> options;

  /// Called with the chosen option's value.
  final ValueChanged<String> onChanged;

  /// Words a clock time in the app's locale, for a value off the option grid.
  final String Function(String value) timeLabel;

  /// False when this field is leaving the scheduler: its panel closes.
  final bool live;

  @override
  State<TimeSelect> createState() => _TimeSelectState();
}

class _TimeSelectState extends State<TimeSelect> {
  bool _open = false;

  double get _optionExtent => _optionExtentOf(context);

  /// The option the keyboard is on while the panel is open.
  int _active = 0;

  /// Created on open (scrolled to the selected option) and reused for the
  /// life of that open panel, rather than rebuilt on every overlay rebuild.
  ScrollController? _scrollController;

  final FocusNode _triggerFocus = FocusNode(debugLabel: 'time select trigger');
  final GlobalKey _fieldKey = GlobalKey();
  final FocusNode _listFocus = FocusNode(debugLabel: 'time select list');

  @override
  void didUpdateWidget(TimeSelect old) {
    super.didUpdateWidget(old);
    if (!widget.live && _open) _close(returnFocus: false);
    // The other end of the range may move while this list is open.
    _active = _active.clamp(0, math.max(0, widget.options.length - 1));
  }

  @override
  void dispose() {
    _scrollController?.dispose();
    _triggerFocus.dispose();
    _listFocus.dispose();
    super.dispose();
  }

  int get _selectedIndex =>
      widget.options.indexWhere((o) => o.value == widget.value);

  void _setOpen(bool next) {
    if (_open == next) return;
    if (next) {
      _scrollController?.dispose();
      _scrollController = ScrollController(
        initialScrollOffset: _initialScrollOffset,
      );
      _active = math.max(_selectedIndex, 0);
    }
    setState(() => _open = next);
  }

  /// Closes the panel. Focus goes back to the field when [returnFocus] is set,
  /// after the panel has left the tree.
  void _close({required bool returnFocus}) {
    _setOpen(false);
    if (!returnFocus) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_open) _triggerFocus.requestFocus();
    });
  }

  double get _initialScrollOffset {
    final selectedIndex = _selectedIndex;
    return selectedIndex <= 0
        ? 0
        : (selectedIndex * _optionExtent -
                  _panelMaxHeight / 2 +
                  _optionExtent / 2)
              .clamp(0.0, double.infinity);
  }

  String get _label {
    for (final o in widget.options) {
      if (o.value == widget.value) return o.label;
    }
    return widget.timeLabel(widget.value);
  }

  void _choose(int index) {
    widget.onChanged(widget.options[index].value);
    _close(returnFocus: true);
  }

  /// Keeps the highlighted option inside the visible part of the list.
  void _scrollToActive() {
    final controller = _scrollController;
    if (controller == null || !controller.hasClients) return;
    final position = controller.position;
    final top = _listPadding + _active * _optionExtent;
    final bottom = top + _optionExtent;
    double? target;
    if (top < position.pixels) {
      target = top - _listPadding;
    } else if (bottom > position.pixels + position.viewportDimension) {
      target = bottom - position.viewportDimension + _listPadding;
    }
    if (target != null) {
      controller.jumpTo(
        target.clamp(position.minScrollExtent, position.maxScrollExtent),
      );
    }
  }

  KeyEventResult _onListKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final last = widget.options.length - 1;
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.space) {
      if (event is KeyDownEvent) _choose(_active);
      return KeyEventResult.handled;
    }
    var next = _active;
    if (key == LogicalKeyboardKey.arrowDown) {
      next = math.min(_active + 1, last);
    } else if (key == LogicalKeyboardKey.arrowUp) {
      next = math.max(_active - 1, 0);
    } else if (key == LogicalKeyboardKey.home) {
      next = 0;
    } else if (key == LogicalKeyboardKey.end) {
      next = last;
    } else {
      return KeyEventResult.ignored;
    }
    if (next != _active) {
      setState(() => _active = next);
      _scrollToActive();
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);

    return BeuiOverlay(
      open: _open,
      onDismiss: () => _close(returnFocus: _listFocus.hasFocus),
      barrierColor: const Color(0x00000000), // invisible; outside tap closes
      enterDuration: const Duration(milliseconds: 220),
      exitDuration: const Duration(milliseconds: 140),
      overlayBuilder: _buildPanel,
      child: BeuiPressTarget(
        key: _fieldKey,
        label: _label,
        expanded: _open,
        focusNode: _triggerFocus,
        ringRadius: 12,
        onActivate: (_) => _setOpen(!_open),
        builder: (context, state) {
          final borderColor = _open
              ? colors.ring
              : (state.hovered ? colors.borderStrong : colors.input);
          return AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            curve: Curves.ease,
            // `px-3 py-2 text-sm` + 1px border: 12+12 wide, 8+20+8+2 = 38 tall.
            // The minimum, not a height: at a large text scale the field grows.
            constraints: const BoxConstraints(minHeight: 38),
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            decoration: BoxDecoration(
              color: colors.background,
              border: Border.all(color: borderColor),
              borderRadius: BorderRadius.circular(12), // rounded-xl
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _label,
                    // Two lines at most: a large text scale wraps the time
                    // ("9:00" / "AM") rather than cutting it short.
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14, // text-sm
                      height: 20 / 14, // …/20
                      color: colors.foreground,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(width: 8), // gap-2
                Icon(
                  LucideIcons.chevron_down,
                  size: 16, // h-4 w-4
                  color: colors.mutedForeground,
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// The panel width a longest label needs: its text as drawn (the default
  /// text style merged with the option style, at the app's text scale), plus
  /// the row padding, the check mark and the list padding. The field keeps its
  /// own width when the labels are short, so a large text scale widens the
  /// panel rather than cutting the times short.
  double _listWidth(BuildContext context) {
    final style = DefaultTextStyle.of(context).style.merge(_optionTextStyle);
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    );
    var widest = 0.0;
    try {
      for (final o in widget.options) {
        painter.text = TextSpan(text: o.label, style: style);
        painter.layout();
        widest = math.max(widest, painter.width);
      }
    } finally {
      painter.dispose();
    }
    // Row padding 10 each side, the check mark (14) and its gap, the list's
    // padding 4 each side.
    return widest + 20 + 22 + 2 * _listPadding;
  }

  Widget _buildPanel(
    BuildContext context,
    Animation<double> animation,
    LayerLink link,
  ) {
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);

    final width = math.max(link.leaderSize?.width ?? 132, _listWidth(context));
    final controller = _scrollController!;

    final panel = Material(
      type: MaterialType.transparency,
      child: Container(
        width: width,
        constraints: const BoxConstraints(maxHeight: _panelMaxHeight),
        decoration: BoxDecoration(
          // Source panel is `bg-background`, not the popover surface.
          color: colors.background,
          border: Border.all(color: colors.border),
          borderRadius: BorderRadius.circular(12),
          // The source Select's `shadow-[0_8px_24px_-8px_rgb(0_0_0/0.16)]`.
          boxShadow: beuiPanelShadow,
        ),
        clipBehavior: Clip.antiAlias,
        child: Focus(
          focusNode: _listFocus,
          autofocus: true,
          // The active option carries focus for a screen reader.
          includeSemantics: false,
          onKeyEvent: _onListKey,
          child: ListView.builder(
            controller: controller,
            padding: const EdgeInsets.all(_listPadding),
            itemExtent: _optionExtent,
            itemCount: widget.options.length,
            itemBuilder: (context, i) {
              final o = widget.options[i];
              return _Option(
                option: o,
                selected: o.value == widget.value,
                active: i == _active,
                colors: colors,
                onTap: () => _choose(i),
              );
            },
          ),
        ),
      ),
    );

    return BeuiAnchoredPanel(
      anchorKey: _fieldKey,
      // The source opens an 8px gap between trigger and panel (`nearGap = 8`).
      builder: (context, spot) => AnimatedBuilder(
        animation: animation,
        child: panel,
        builder: (context, child) {
          final progress = animation.value.clamp(0.0, 1.0);
          // Opacity only under reduced motion.
          if (reduce) return Opacity(opacity: progress, child: child);
          // Scale and offset ride SPRING_PANEL; opacity tracks the same clock.
          return Opacity(
            opacity: progress,
            child: SingleMotionBuilder(
              value: 1,
              from: 0,
              motion: beuiSpringPanel,
              child: child,
              builder: (context, s, inner) => Transform.translate(
                offset: Offset(0, (spot.above ? 6 : -6) * (1 - s)),
                child: Transform.scale(
                  scale: 0.96 + 0.04 * s,
                  alignment: spot.above
                      ? Alignment.bottomCenter
                      : Alignment.topCenter,
                  child: inner,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// One option row in the dropdown. The list owns the keyboard, so a row is
/// only a pointer target and a screen reader button.
class _Option extends StatefulWidget {
  const _Option({
    required this.option,
    required this.selected,
    required this.active,
    required this.colors,
    required this.onTap,
  });

  final BeuiTimeOption option;
  final bool selected;
  final bool active;
  final BeuiColors colors;
  final VoidCallback onTap;

  @override
  State<_Option> createState() => _OptionState();
}

class _OptionState extends State<_Option> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    final highlight = _hovered || widget.active;
    final strong = highlight || widget.selected;

    return Semantics(
      button: true,
      selected: widget.selected,
      focusable: true,
      focused: widget.active,
      label: widget.option.label,
      onTap: widget.onTap,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 10), // px-2.5
            decoration: BoxDecoration(
              color: highlight ? colors.muted : Colors.transparent,
              borderRadius: BorderRadius.circular(8), // rounded-lg
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.option.label,
                    style: TextStyle(
                      fontSize: 14, // text-sm
                      height: 20 / 14,
                      // `text-muted-foreground`, going `text-foreground` when
                      // highlighted or chosen (source `SelectItem`).
                      color: strong
                          ? colors.foreground
                          : colors.mutedForeground,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                if (widget.selected)
                  Icon(LucideIcons.check, size: 14, color: colors.foreground),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
