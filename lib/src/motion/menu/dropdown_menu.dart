import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:clock/clock.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../overlay/beui_overlay.dart';
import '../../sound/sound_provider.dart';
import '../../sound/sounds.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/icons.dart';
import '../../tokens/motion.dart';
import '../../tokens/shadows.dart';
import '../_engine.dart';
import '_menu_highlight.dart';
import '_menu_navigation.dart';

// Mirrors source `dropdown-menu/placement.ts` and `dropdown-menu/menu-panel.tsx`.
const double _viewportPadding = 8;
const double _subAlignOffset = 9;
const double _subStackIndent = 16;
const double _rowHeight = 32;
const double _minPanelWidth = 192;
const double _rowInset = 8; // the panel's p-2, around each row
const double _labelPadding = 12; // px-3 inside a row
const double _insetPadding = 36; // pl-9 for rows that line up past an icon
const Duration _subOpenDelay = Duration(milliseconds: 100);
const Duration _subGrace = Duration(milliseconds: 300);
const Duration _openDuration = Duration(milliseconds: 200);
const Duration _closeDuration = Duration(milliseconds: 120);
const Duration _reducedDuration = Duration(milliseconds: 150);
const double _openScale = 0.94;
const double _closeScale = 0.97;
const double _openTravel = 6;

/// Which side of the trigger the menu opens on, before flipping.
enum BeuiMenuSide {
  /// Below the trigger. Flips above when the viewport has no room.
  bottom,

  /// Above the trigger. Flips below when the viewport has no room.
  top,
}

/// Where the menu lines up against the trigger.
enum BeuiMenuAlign {
  /// Left edges line up.
  start,

  /// Centres line up.
  center,

  /// Right edges line up.
  end,
}

/// One entry of a [BeuiDropdownMenu]. Build the list from the subclasses below.
abstract class BeuiDropdownEntry {
  const BeuiDropdownEntry();
}

/// An action row. Closes the menu after a pick unless [closeOnSelect] is false.
class BeuiDropdownItem extends BeuiDropdownEntry {
  /// Creates an action row.
  const BeuiDropdownItem({
    required this.label,
    this.onSelect,
    this.icon,
    this.leading,
    this.description,
    this.shortcut,
    this.enabled = true,
    this.closeOnSelect = true,
    this.destructive = false,
    this.inset = false,
    this.textValue,
  });

  /// Visible text.
  final String label;

  /// Called when the row is picked by pointer, Enter or Space.
  final VoidCallback? onSelect;

  /// Optional leading icon.
  final IconData? icon;

  /// Custom content in place of [icon], about 16px. It wins over [icon].
  final Widget? leading;

  /// A muted line under [label], cut to one line.
  final String? description;

  /// Trailing shortcut hint, such as `⌘D`.
  final String? shortcut;

  /// Whether the row can be picked. Disabled rows are skipped by the keyboard.
  final bool enabled;

  /// Whether the menu closes after the pick.
  final bool closeOnSelect;

  /// Tints the row red for a dangerous action.
  final bool destructive;

  /// Indents the label to line up with rows that have an icon.
  final bool inset;

  /// Text matched by typeahead when [label] is not plain text.
  final String? textValue;
}

/// A checkbox row. Stays open after a toggle unless [closeOnSelect] is true.
class BeuiDropdownCheckboxItem extends BeuiDropdownEntry {
  /// Creates a checkbox row.
  const BeuiDropdownCheckboxItem({
    required this.label,
    required this.checked,
    this.onCheckedChange,
    this.icon,
    this.shortcut,
    this.enabled = true,
    this.closeOnSelect = false,
    this.inset = false,
  });

  /// Visible text.
  final String label;

  /// Whether the check mark is shown.
  final bool checked;

  /// Called with the toggled value.
  final ValueChanged<bool>? onCheckedChange;

  /// Optional leading icon.
  final IconData? icon;

  /// Trailing shortcut hint.
  final String? shortcut;

  /// Whether the row can be toggled.
  final bool enabled;

  /// Whether the menu closes after the toggle.
  final bool closeOnSelect;

  /// Indents the label to line up with rows that have an icon.
  final bool inset;
}

/// One choice inside a [BeuiDropdownRadioGroup].
class BeuiDropdownRadioItem {
  /// Creates a radio choice.
  const BeuiDropdownRadioItem({
    required this.value,
    required this.label,
    this.leading,
    this.shortcut,
    this.enabled = true,
  });

  /// The value this choice sets on its group.
  final String value;

  /// Visible text.
  final String label;

  /// Optional content before the label, about 16px.
  final Widget? leading;

  /// Trailing shortcut hint.
  final String? shortcut;

  /// Whether the choice can be picked.
  final bool enabled;
}

/// A set of exclusive choices. The check sits at the end of the picked row.
class BeuiDropdownRadioGroup extends BeuiDropdownEntry {
  /// Creates a radio group.
  const BeuiDropdownRadioGroup({
    required this.value,
    required this.items,
    this.onValueChange,
    this.closeOnSelect = false,
  });

  /// The value of the checked choice.
  final String value;

  /// The choices, in order.
  final List<BeuiDropdownRadioItem> items;

  /// Called with the picked choice's value.
  final ValueChanged<String>? onValueChange;

  /// Whether the menu closes after a pick.
  final bool closeOnSelect;
}

/// A non-interactive heading above a group of rows.
class BeuiDropdownLabel extends BeuiDropdownEntry {
  /// Creates a label.
  const BeuiDropdownLabel(this.label, {this.inset = false});

  /// Visible text.
  final String label;

  /// Indents the label to line up with rows that have an icon.
  final bool inset;
}

/// A hairline between groups of rows.
class BeuiDropdownSeparator extends BeuiDropdownEntry {
  /// Creates a separator.
  const BeuiDropdownSeparator();
}

/// A row that opens a nested menu of [items] to its side.
class BeuiDropdownSubMenu extends BeuiDropdownEntry {
  /// Creates a submenu row.
  const BeuiDropdownSubMenu({
    required this.label,
    required this.items,
    this.icon,
    this.enabled = true,
    this.textValue,
  });

  /// Visible text.
  final String label;

  /// The nested entries.
  final List<BeuiDropdownEntry> items;

  /// Optional leading icon.
  final IconData? icon;

  /// Whether the submenu can open.
  final bool enabled;

  /// Text matched by typeahead when [label] is not plain text.
  final String? textValue;
}

/// A dropdown menu on a trigger, built on [BeuiOverlay].
///
/// Opens on a click, or with Enter, Space, or ↓ and ↑ on the trigger (↓ focuses
/// the first row, ↑ the last). Arrow keys, Home, End and typeahead move between
/// enabled rows. Tab closes the menu, and so does a click outside it, which
/// does not swallow that click. Escape closes only the innermost open layer.
/// Keyboard opens and closes skip the animation. Focus returns to the trigger
/// when the menu closes from inside it.
///
/// The panel follows source `placement.ts`: it opens on [side], flips to the
/// other side when that has more room, is capped to the room it has, and keeps
/// an 8px margin from the viewport. A submenu opens to the right of its row,
/// flips left, and stacks below it on a narrow screen.
///
/// [trigger] should not take focus itself: the menu wraps it in a focusable
/// area that opens the menu.
class BeuiDropdownMenu extends StatefulWidget {
  /// Creates a dropdown menu around [trigger] with [items].
  const BeuiDropdownMenu({
    required this.trigger,
    required this.items,
    this.open,
    this.defaultOpen = false,
    this.onOpenChange,
    this.side = BeuiMenuSide.bottom,
    this.align = BeuiMenuAlign.start,
    this.sideOffset = 6,
    this.width,
    this.enabled = true,
    this.sound = false,
    super.key,
  });

  /// The element that opens the menu.
  final Widget trigger;

  /// The rows and groups of the menu.
  final List<BeuiDropdownEntry> items;

  /// Whether the menu is open, for controlled use. Null when uncontrolled.
  final bool? open;

  /// Whether the menu starts open when uncontrolled. Default: false.
  final bool defaultOpen;

  /// Called with the new open state when the menu opens or closes.
  final ValueChanged<bool>? onOpenChange;

  /// The preferred side of the trigger. Flips when the viewport has no room.
  final BeuiMenuSide side;

  /// How the menu lines up against the trigger.
  final BeuiMenuAlign align;

  /// Gap between the trigger and the menu, in logical pixels. Default: 6.
  final double sideOffset;

  /// A fixed panel width, as source `w-56` (224). Omit it for the content's
  /// width, which never drops below 192.
  final double? width;

  /// When false, the trigger ignores taps and keys.
  final bool enabled;

  /// Plays a soft sweep when the menu opens and closes, and a tick when a
  /// checkbox or radio row changes. Off by default.
  final bool sound;

  @override
  State<BeuiDropdownMenu> createState() => _BeuiDropdownMenuState();
}

/// Where focus goes when a panel opens.
enum _Focus { none, first, last, panel }

Rect? _globalRect(GlobalKey key) {
  final box = key.currentContext?.findRenderObject() as RenderBox?;
  if (box == null || !box.attached || !box.hasSize) return null;
  return box.localToGlobal(Offset.zero) & box.size;
}

/// The rects that count as inside one menu: its trigger and every open panel.
class _MenuGroup {
  final keys = <GlobalKey>{};

  bool contains(Offset point) {
    for (final key in keys) {
      final rect = _globalRect(key);
      if (rect != null && rect.contains(point)) return true;
    }
    return false;
  }
}

class _RelayoutNotifier extends ChangeNotifier {
  void bump() => notifyListeners();
}

class _BeuiDropdownMenuState extends State<BeuiDropdownMenu> {
  late bool _internalOpen = widget.defaultOpen;
  bool _instant = false;
  // A menu its parent opens starts on the first row, as in the source.
  _Focus _focus = _Focus.first;
  final _group = _MenuGroup();
  final _triggerKey = GlobalKey();
  final _panelKey = GlobalKey();
  bool _routed = false;
  final _triggerNode = FocusNode(debugLabel: 'BeuiDropdownMenu trigger');
  final _panelNode = FocusNode(debugLabel: 'BeuiDropdownMenu panel');
  final _relayout = _RelayoutNotifier();
  // Where the root panel was last placed: read by its open animation.
  final _report = _Placement();
  ScrollPosition? _scroll;

  bool get _open => widget.open ?? _internalOpen;

  @override
  void initState() {
    super.initState();
    _group.keys.add(_triggerKey);
  }

  // A press outside the trigger and every open panel closes the menu. It is
  // read from the pointer router, not from a barrier, so the click still lands
  // on whatever is underneath (source: a window pointerdown listener).
  void _onPointer(PointerEvent event) {
    if (event is! PointerDownEvent || !_open) return;
    if (_group.contains(event.position)) return;
    _close(restoreFocus: false);
  }

  void _syncPointerRoute() {
    final want = _open;
    if (want == _routed) return;
    _routed = want;
    if (want) {
      GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
    } else {
      GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final position = Scrollable.maybeOf(context)?.position;
    if (position == _scroll) return;
    _scroll?.removeListener(_relayout.bump);
    _scroll = position;
    _scroll?.addListener(_relayout.bump);
  }

  @override
  void dispose() {
    if (_routed) {
      GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    }
    _scroll?.removeListener(_relayout.bump);
    _relayout.dispose();
    _triggerNode.dispose();
    _panelNode.dispose();
    super.dispose();
  }

  void _setOpen(
    bool next, {
    _Focus focus = _Focus.first,
    bool instant = false,
  }) {
    if (next == _open) return;
    if (widget.sound) {
      beuiPlaySound(context, next ? BeuiSounds.open : BeuiSounds.close);
    }
    setState(() {
      _instant = instant;
      if (next) _focus = focus;
      if (widget.open == null) _internalOpen = next;
    });
    widget.onOpenChange?.call(next);
  }

  /// Closes the menu. Focus goes back to the trigger when it sat inside the
  /// menu or nowhere, so a keyboard user is never left on a vanished row.
  void _close({bool instant = false, bool restoreFocus = true}) {
    final primary = FocusManager.instance.primaryFocus;
    final hadFocus =
        _panelNode.hasFocus ||
        primary == null ||
        primary == FocusManager.instance.rootScope;
    _setOpen(false, instant: instant);
    if (restoreFocus && hadFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _triggerNode.requestFocus();
      });
    }
  }

  void _toggle({required bool keyboard}) {
    if (!widget.enabled) return;
    if (_open) {
      _close(instant: keyboard);
    } else {
      _setOpen(
        true,
        focus: keyboard ? _Focus.first : _Focus.panel,
        instant: keyboard,
      );
    }
  }

  KeyEventResult _onTriggerKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || !widget.enabled) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.space) {
      _toggle(keyboard: true);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowUp) {
      if (_open) return KeyEventResult.ignored;
      _setOpen(
        true,
        focus: key == LogicalKeyboardKey.arrowDown ? _Focus.first : _Focus.last,
        instant: true,
      );
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    _syncPointerRoute();
    final enter = _instant
        ? Duration.zero
        : (reduce ? _reducedDuration : _openDuration);
    final exit = _instant ? Duration.zero : _closeDuration;

    // Outside presses are read by the pointer route in _syncPointerRoute, which
    // is the only outside-press mechanism; the trigger needs no region.
    final trigger = MergeSemantics(
      child: Semantics(
        button: true,
        enabled: widget.enabled,
        expanded: _open,
        child: Focus(
          focusNode: _triggerNode,
          canRequestFocus: widget.enabled,
          onKeyEvent: _onTriggerKey,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: widget.enabled ? () => _toggle(keyboard: false) : null,
            child: KeyedSubtree(key: _triggerKey, child: widget.trigger),
          ),
        ),
      ),
    );

    return BeuiOverlay(
      open: _open,
      onDismiss: () => _close(instant: true),
      barrier: false,
      trapFocus: true,
      enterDuration: enter,
      exitDuration: exit,
      overlayBuilder: (context, animation, _) => _PanelLayer(
        animation: animation,
        reduce: MediaQuery.disableAnimationsOf(context),
        instant: _instant,
        present: _open,
        anchor: () => _globalRect(_triggerKey),
        relayout: _relayout,
        side: widget.side,
        align: widget.align,
        offset: widget.sideOffset,
        group: _group,
        node: _panelNode,
        focus: _focus,
        entries: widget.items,
        sound: widget.sound,
        panelKey: _panelKey,
        report: _report,
        rtl: Directionality.of(context) == TextDirection.rtl,
        width: widget.width,
        onClose: ({bool instant = false, bool restoreFocus = true}) =>
            _close(instant: instant, restoreFocus: restoreFocus),
      ),
      child: trigger,
    );
  }
}

/// The edge of its trigger a panel sits against, after any flip.
enum _Edge { top, bottom, left, right }

/// Where the last layout put a panel. The layout delegate writes it and the
/// open animation reads it, so a panel grows from the edge that touches its
/// trigger, on the side it was really placed (source `placement.ts`'s
/// `origin`, which menu-panel.tsx applies as `transformOrigin`).
class _Placement {
  Size size = Size.zero;
  Offset origin = Offset.zero;
  _Edge edge = _Edge.bottom;

  /// The origin as an alignment of the panel's box, in -1..1 units.
  Alignment get alignment => Alignment(
    size.width == 0 ? 0 : origin.dx / size.width * 2 - 1,
    size.height == 0 ? 0 : origin.dy / size.height * 2 - 1,
  );
}

/// Places one panel: the root menu below or above its trigger, or a submenu
/// beside its row. The anchor is read at layout time, so the panel follows it.
class _PanelLayer extends StatelessWidget {
  const _PanelLayer({
    required this.animation,
    required this.reduce,
    required this.instant,
    required this.present,
    required this.anchor,
    required this.relayout,
    required this.side,
    required this.align,
    required this.offset,
    required this.group,
    required this.node,
    required this.focus,
    required this.entries,
    required this.sound,
    required this.onClose,
    required this.report,
    required this.rtl,
    this.width,
    this.sub = false,
    this.panelKey,
    this.onBack,
  });

  final Animation<double> animation;
  final bool reduce;
  final bool instant;
  final bool present;
  final Rect? Function() anchor;
  final Listenable relayout;
  final BeuiMenuSide side;
  final BeuiMenuAlign align;
  final double offset;
  final _MenuGroup group;
  final FocusNode node;
  final _Focus focus;
  final List<BeuiDropdownEntry> entries;
  final bool sound;
  final void Function({bool instant, bool restoreFocus}) onClose;
  final _Placement report;
  final bool rtl;
  final double? width;
  final bool sub;
  final GlobalKey? panelKey;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: relayout,
      builder: (context, _) => CustomSingleChildLayout(
        // Read here, in build, and handed to the delegate as a value: a
        // layout pass may not read another render object's size.
        delegate: _PanelDelegate(
          anchor: anchor() ?? Rect.zero,
          sub: sub,
          side: side,
          align: align,
          offset: offset,
          report: report,
          rtl: rtl,
          width: width,
        ),
        child: _DropdownPanel(
          entries: entries,
          group: group,
          node: node,
          focus: focus,
          reduce: reduce,
          instant: instant,
          present: present,
          animation: animation,
          report: report,
          sub: sub,
          sound: sound,
          panelKey: panelKey,
          relayout: relayout,
          onClose: onClose,
          onBack: onBack,
        ),
      ),
    );
  }
}

class _PanelDelegate extends SingleChildLayoutDelegate {
  _PanelDelegate({
    required this.anchor,
    required this.sub,
    required this.side,
    required this.align,
    required this.offset,
    required this.report,
    required this.rtl,
    required this.width,
  });

  final Rect anchor;
  final bool sub;
  final BeuiMenuSide side;
  final BeuiMenuAlign align;
  final double offset;
  final _Placement report;
  final bool rtl;
  final double? width;

  static double _clamp(double value, double min, double max) =>
      math.min(math.max(value, min), math.max(min, max));

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final maxWidth = math.max(
      _minPanelWidth,
      constraints.maxWidth - 2 * _viewportPadding,
    );
    // A fixed width (source w-56) wins over the minimum and the viewport cap.
    final fixed = width;
    if (sub) {
      return BoxConstraints(
        minWidth: fixed ?? _minPanelWidth,
        maxWidth: fixed ?? maxWidth,
        maxHeight: math.max(0, constraints.maxHeight - 2 * _viewportPadding),
      );
    }
    // The taller of the two rooms. The side that gets picked never needs more,
    // and the panel is then capped to the room on that side.
    final a = anchor;
    final room = math.max(
      constraints.maxHeight - _viewportPadding - (a.bottom + offset),
      a.top - offset - _viewportPadding,
    );
    return BoxConstraints(
      minWidth: fixed ?? _minPanelWidth,
      maxWidth: fixed ?? maxWidth,
      maxHeight: math.max(0, room),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final a = anchor;
    final spot = sub
        ? _subSpot(a, size, childSize)
        : _rootSpot(a, size, childSize);
    report
      ..size = childSize
      ..origin = spot.origin
      ..edge = spot.edge;
    return spot.at;
  }

  ({Offset at, Offset origin, _Edge edge}) _rootSpot(
    Rect a,
    Size size,
    Size childSize,
  ) {
    final below = a.bottom + offset;
    final above = a.top - offset;
    final roomBelow = size.height - _viewportPadding - below;
    final roomAbove = above - _viewportPadding;
    // placement.ts: the preferred side when the menu fits there, otherwise the
    // roomier one.
    final fitsBelow = childSize.height <= roomBelow || roomBelow >= roomAbove;
    final fitsAbove = childSize.height <= roomAbove || roomAbove >= roomBelow;
    final bottom = side == BeuiMenuSide.bottom ? fitsBelow : !fitsAbove;
    final y = bottom ? below : above - childSize.height;
    // Start and end swap sides in right-to-left text.
    final startEdge = rtl ? a.right : a.left;
    final endEdge = rtl ? a.left : a.right;
    final anchorX = switch (align) {
      BeuiMenuAlign.start => startEdge,
      BeuiMenuAlign.end => endEdge,
      BeuiMenuAlign.center => a.center.dx,
    };
    final start = switch (align) {
      BeuiMenuAlign.start => rtl ? startEdge - childSize.width : startEdge,
      BeuiMenuAlign.end => rtl ? endEdge : endEdge - childSize.width,
      BeuiMenuAlign.center => a.center.dx - childSize.width / 2,
    };
    final x = _clamp(
      start,
      _viewportPadding,
      size.width - childSize.width - _viewportPadding,
    );
    // Grow from the aligned edge, so it holds still while the panel scales in.
    return (
      at: Offset(x, y),
      origin: Offset(
        _clamp(anchorX - x, 0, childSize.width),
        bottom ? 0 : childSize.height,
      ),
      edge: bottom ? _Edge.bottom : _Edge.top,
    );
  }

  ({Offset at, Offset origin, _Edge edge}) _subSpot(
    Rect a,
    Size size,
    Size childSize,
  ) {
    final right = a.right + offset;
    final left = a.left - childSize.width - offset;
    final fitsRight = right + childSize.width <= size.width - _viewportPadding;
    final fitsLeft = left >= _viewportPadding;
    if (!fitsRight && !fitsLeft) {
      // No room on either side: drop below the row, indented like a stack.
      final x = _clamp(
        a.left + _subStackIndent,
        _viewportPadding,
        size.width - childSize.width - _viewportPadding,
      );
      return (
        at: Offset(x, a.bottom + 2),
        origin: Offset.zero,
        edge: _Edge.bottom,
      );
    }
    // A submenu opens toward the end of the row: right in left-to-right text,
    // left in right-to-left, and flips to the other side when it has no room.
    final useRight = rtl ? !fitsLeft : fitsRight;
    final y = _clamp(
      a.top - _subAlignOffset,
      _viewportPadding,
      size.height - childSize.height - _viewportPadding,
    );
    final originY = _clamp(a.center.dy - y, 0, childSize.height);
    return (
      at: Offset(useRight ? right : left, y),
      origin: Offset(useRight ? 0 : childSize.width, originY),
      edge: useRight ? _Edge.right : _Edge.left,
    );
  }

  // The anchor moves with the page, so the panel is laid out again every time
  // its layer rebuilds (see the relayout listenable).
  @override
  bool shouldRelayout(_PanelDelegate oldDelegate) =>
      anchor != oldDelegate.anchor ||
      sub != oldDelegate.sub ||
      side != oldDelegate.side ||
      align != oldDelegate.align ||
      offset != oldDelegate.offset ||
      rtl != oldDelegate.rtl ||
      width != oldDelegate.width;
}

/// One selectable row, flattened out of the entries in display order.
class _Row {
  const _Row({
    required this.label,
    required this.enabled,
    required this.onActivate,
    this.textValue,
    this.icon,
    this.leading,
    this.description,
    this.shortcut,
    this.destructive = false,
    this.inset = false,
    this.checked,
    this.isRadio = false,
    this.sub,
  });

  final String label;
  final bool enabled;
  final String? textValue;
  final IconData? icon;
  final Widget? leading;
  final String? description;
  final String? shortcut;
  final bool destructive;
  final bool inset;
  final bool? checked;
  final bool isRadio;
  final BeuiDropdownSubMenu? sub;

  /// Runs the row. Receives true when the keyboard picked it.
  final void Function(bool keyboard) onActivate;
}

/// The panel surface and its rows, shared by the root menu and submenus.
class _DropdownPanel extends StatefulWidget {
  const _DropdownPanel({
    required this.entries,
    required this.group,
    required this.node,
    required this.focus,
    required this.reduce,
    required this.instant,
    required this.present,
    required this.animation,
    required this.report,
    required this.sub,
    required this.sound,
    required this.relayout,
    required this.onClose,
    this.panelKey,
    this.onBack,
  });

  final List<BeuiDropdownEntry> entries;
  final _MenuGroup group;
  final FocusNode node;
  final _Focus focus;
  final bool reduce;
  final bool instant;

  /// False while the panel plays its exit. Its submenu leaves with it.
  final bool present;
  final Animation<double> animation;
  final _Placement report;
  final bool sub;
  final bool sound;
  final Listenable relayout;
  final void Function({bool instant, bool restoreFocus}) onClose;
  final GlobalKey? panelKey;
  final VoidCallback? onBack;

  @override
  State<_DropdownPanel> createState() => _DropdownPanelState();
}

class _DropdownPanelState extends State<_DropdownPanel> {
  final _stackKey = GlobalKey();
  final _rowKeys = <int, GlobalKey>{};
  final _rowNodes = <int, FocusNode>{};
  final _subRowKeys = <int, GlobalKey>{};
  final _subPanelKeys = <int, GlobalKey>{};
  final _subNodes = <int, FocusNode>{};
  final _subReports = <int, _Placement>{};
  final _navigator = BeuiMenuNavigator();
  List<_Row> _rows = const [];
  int? _active;
  Rect? _highlight;
  bool _glide = true;
  bool _viaKeyboard = false;
  int? _openSub;
  _Focus _subFocus = _Focus.none;
  bool _subInstant = false;
  Timer? _subTimer;
  int? _subTimerRow;
  // Set when the pointer leaves an open submenu's row: a pointer crossing
  // toward the submenu keeps it open.
  Offset? _graceFrom;
  DateTime _graceUntil = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    if (widget.panelKey != null) widget.group.keys.add(widget.panelKey!);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _applyFocus(widget.focus),
    );
  }

  @override
  void didUpdateWidget(_DropdownPanel old) {
    super.didUpdateWidget(old);
    if (old.focus != widget.focus) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _applyFocus(widget.focus),
      );
    }
  }

  @override
  void dispose() {
    if (widget.panelKey != null) widget.group.keys.remove(widget.panelKey);
    _subTimer?.cancel();
    _navigator.dispose();
    for (final node in [..._rowNodes.values, ..._subNodes.values]) {
      node.dispose();
    }
    super.dispose();
  }

  void _applyFocus(_Focus focus) {
    if (!mounted) return;
    switch (focus) {
      case _Focus.first:
        _focusRow(_edge(first: true));
      case _Focus.last:
        _focusRow(_edge(first: false));
      case _Focus.panel:
        widget.node.requestFocus();
      case _Focus.none:
        break;
    }
  }

  int? _edge({required bool first}) => _navigator.edge(
    enabled: [for (final r in _rows) r.enabled],
    first: first,
  );

  void _focusRow(int? index) {
    if (index == null) {
      widget.node.requestFocus();
      return;
    }
    _setActive(index, glide: false);
    _rowNode(index).requestFocus();
    beuiMenuReveal(_rowKeys[index]?.currentContext);
  }

  FocusNode _rowNode(int index) =>
      _rowNodes.putIfAbsent(index, () => FocusNode());

  FocusNode _subNode(int index) =>
      _subNodes.putIfAbsent(index, () => FocusNode());

  void _setActive(int? index, {required bool glide}) {
    if (index == _active && glide == _glide) return;
    setState(() {
      _active = index;
      _glide = glide;
    });
    // The row's rect is only known after this frame lays out.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final active = _active;
      final key = active == null ? null : _rowKeys[active];
      final next = key == null ? null : beuiMenuRowRect(key, _stackKey);
      if (next != _highlight) setState(() => _highlight = next);
    });
  }

  bool _inGrace(Offset global) {
    final from = _graceFrom;
    final openKey = _openSub == null ? null : _subPanelKeys[_openSub];
    final panel = openKey == null ? null : _globalRect(openKey);
    if (from == null || panel == null || clock.now().isAfter(_graceUntil)) {
      return false;
    }
    final right = panel.left >= from.dx;
    final edge = right ? panel.left : panel.right;
    final back = right ? -5.0 : 5.0;
    return _insideTriangle(global, [
      Offset(from.dx + back, from.dy),
      Offset(edge, panel.top),
      Offset(edge, panel.bottom),
    ]);
  }

  static bool _insideTriangle(Offset p, List<Offset> t) {
    double sign(Offset a, Offset b, Offset c) =>
        (a.dx - c.dx) * (b.dy - c.dy) - (b.dx - c.dx) * (a.dy - c.dy);
    final d1 = sign(p, t[0], t[1]);
    final d2 = sign(p, t[1], t[2]);
    final d3 = sign(p, t[2], t[0]);
    final hasNeg = d1 < 0 || d2 < 0 || d3 < 0;
    final hasPos = d1 > 0 || d2 > 0 || d3 > 0;
    return !(hasNeg && hasPos);
  }

  void _cancelSubTimer() {
    _subTimer?.cancel();
    _subTimer = null;
    _subTimerRow = null;
  }

  void _dropSub() => setState(() {
    _openSub = null;
    _subInstant = false;
  });

  /// Takes the highlight and focus off the rows, and keeps the keyboard.
  void _rest() {
    _setActive(null, glide: true);
    if (widget.node.hasFocus) widget.node.requestFocus();
  }

  void _pointerHover(int index) {
    _viaKeyboard = false;
    // On the way to an open submenu, crossing this row changes nothing.
    if (_openSub != null && _inGrace(_lastPointer ?? Offset.zero)) return;
    _graceFrom = null;
    final row = _rows[index];
    if (_subTimerRow != index) _cancelSubTimer();
    if (_openSub != null && _openSub != index) _dropSub();
    if (!row.enabled) return _rest();
    if (_active != index) _setActive(index, glide: true);
    if (!_rowNode(index).hasPrimaryFocus) _rowNode(index).requestFocus();
    if (row.sub == null) return;
    if (_openSub == index) {
      // Focus is back on the row, so a press moves it into the submenu again.
      if (_subFocus != _Focus.none) setState(() => _subFocus = _Focus.none);
      return;
    }
    if (_subTimer != null) return;
    _subTimerRow = index;
    _subTimer = Timer(_subOpenDelay, () {
      _cancelSubTimer();
      if (!mounted) return;
      setState(() {
        _openSub = index;
        _subFocus = _Focus.none;
        _subInstant = false;
      });
    });
  }

  Offset? _lastPointer;

  void _activate(int index, {required bool keyboard}) {
    final row = _rows[index];
    if (!row.enabled) return;
    // Picking a row with the pointer moves the highlight onto it, as hover does.
    if (!keyboard && _active != index) _setActive(index, glide: true);
    if (row.sub != null) {
      _cancelSubTimer();
      setState(() {
        _openSub = index;
        _subFocus = _Focus.first;
        _subInstant = keyboard;
      });
      return;
    }
    row.onActivate(keyboard);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final index = _focusedIndex();
    final enabled = [for (final r in _rows) r.enabled];

    if (key == LogicalKeyboardKey.tab) {
      widget.onClose(instant: true);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft && widget.sub) {
      widget.onBack?.call();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowUp) {
      _viaKeyboard = true;
      _focusRow(
        _navigator.arrow(
          current: index ?? -1,
          enabled: enabled,
          forward: key == LogicalKeyboardKey.arrowDown,
        ),
      );
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.home || key == LogicalKeyboardKey.end) {
      _viaKeyboard = true;
      _focusRow(
        _navigator.edge(
          enabled: enabled,
          first: key == LogicalKeyboardKey.home,
        ),
      );
      return KeyEventResult.handled;
    }
    if (index != null &&
        (key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.numpadEnter ||
            key == LogicalKeyboardKey.space)) {
      _viaKeyboard = true;
      // Not on a repeat: the Enter that opened the menu may still be down.
      if (event is KeyDownEvent) _activate(index, keyboard: true);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight &&
        index != null &&
        _rows[index].sub != null) {
      _viaKeyboard = true;
      _activate(index, keyboard: true);
      return KeyEventResult.handled;
    }
    final ch = event.character;
    if (ch != null &&
        BeuiMenuNavigator.isTypeahead(
          ch,
          command:
              HardwareKeyboard.instance.isControlPressed ||
              HardwareKeyboard.instance.isMetaPressed ||
              HardwareKeyboard.instance.isAltPressed,
        )) {
      if (index != null && _navigator.presses(ch)) {
        _activate(index, keyboard: true);
        return KeyEventResult.handled;
      }
      _viaKeyboard = true;
      final match = _navigator.typeahead(
        ch,
        current: index ?? -1,
        texts: [for (final r in _rows) r.textValue ?? r.label],
        enabled: enabled,
      );
      if (match != null) _focusRow(match);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  int? _focusedIndex() {
    for (final entry in _rowNodes.entries) {
      if (entry.value.hasFocus) return entry.key;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final rows = <_Row>[];
    final children = <Widget>[];
    _buildEntries(context, colors, widget.entries, rows, children);
    _rows = rows;

    final highlightRow = _active == null || _active! >= rows.length
        ? null
        : rows[_active!];
    final stack = Stack(
      key: _stackKey,
      children: [
        BeuiMenuHighlight(
          rect: highlightRow == null ? null : _highlight,
          glide: _glide,
          reduce: widget.reduce,
          destructive: highlightRow?.destructive ?? false,
        ),
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ],
    );

    final body = Focus(
      focusNode: widget.node,
      onKeyEvent: _onKey,
      // The rows say what they are. From here it would be a nameless stop.
      includeSemantics: false,
      child: MouseRegion(
        onHover: (event) => _lastPointer = event.position,
        onExit: (event) {
          _lastPointer = event.position;
          // Unless the pointer is heading into the submenu it opened.
          if (_openSub == null && widget.present) _rest();
        },
        child: Semantics(
          container: true,
          explicitChildNodes: true,
          child: Container(
            key: widget.panelKey,
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: colors.background,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colors.border),
              boxShadow: beuiPanelShadow,
            ),
            // Scrolls inside the room the side leaves (source overflow-y-auto).
            child: SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              child: IntrinsicWidth(child: stack),
            ),
          ),
        ),
      ),
    );

    return AnimatedBuilder(
      animation: widget.animation,
      builder: (context, child) {
        final a = widget.animation.value.clamp(0.0, 1.0);
        final leaving = widget.animation.status == AnimationStatus.reverse;
        // Leaves less far than it came, on its own ease-out (source `gone`).
        final gone = leaving ? beuiEaseOut.transform(1 - a) : 0.0;
        if (widget.reduce) {
          return Opacity(
            opacity: leaving ? 1 - gone : beuiEaseOut.transform(a),
            child: child,
          );
        }
        // Grows from its trigger: scale and travel ease out, opacity lands
        // in the first 120ms of the 200ms open.
        final t = beuiEaseOut.transform(a);
        final travel = leaving ? gone * _openTravel / 2 : (1 - t) * _openTravel;
        // Read the placement the layout actually chose, so a flipped panel
        // grows from the edge that touches its trigger.
        final edge = widget.report.edge;
        final vertical = edge == _Edge.top || edge == _Edge.bottom;
        final toward = switch (edge) {
          _Edge.bottom => -1.0,
          _Edge.top => 1.0,
          _Edge.right => -1.0,
          _Edge.left => 1.0,
        };
        return Opacity(
          opacity: leaving
              ? 1 - gone
              : beuiEaseOut.transform((a / 0.6).clamp(0.0, 1.0)),
          child: Transform.translate(
            offset: vertical
                ? Offset(0, travel * toward)
                : Offset(travel * toward, 0),
            child: Transform.scale(
              scale: leaving
                  ? lerpDouble(1, _closeScale, gone)!
                  : lerpDouble(_openScale, 1, t)!,
              alignment: widget.report.alignment,
              child: child,
            ),
          ),
        );
      },
      child: body,
    );
  }

  void _buildEntries(
    BuildContext context,
    BeuiColors colors,
    List<BeuiDropdownEntry> entries,
    List<_Row> rows,
    List<Widget> children,
  ) {
    void addRow(_Row row) {
      final index = rows.length;
      rows.add(row);
      children.add(_rowWidget(context, colors, index, row));
    }

    for (final entry in entries) {
      switch (entry) {
        case BeuiDropdownItem():
          addRow(
            _Row(
              label: entry.label,
              textValue: entry.textValue,
              icon: entry.icon,
              leading: entry.leading,
              description: entry.description,
              shortcut: entry.shortcut,
              enabled: entry.enabled,
              destructive: entry.destructive,
              inset: entry.inset,
              onActivate: (keyboard) {
                entry.onSelect?.call();
                if (entry.closeOnSelect) widget.onClose(instant: keyboard);
              },
            ),
          );
        case BeuiDropdownCheckboxItem():
          addRow(
            _Row(
              label: entry.label,
              icon: entry.icon,
              shortcut: entry.shortcut,
              enabled: entry.enabled,
              inset: entry.inset,
              checked: entry.checked,
              onActivate: (keyboard) {
                // Upstream plays the select sound for a pick that stays open;
                // a pick that closes the menu sounds through the close sweep.
                if (!entry.closeOnSelect) {
                  beuiPlaySound(
                    context,
                    BeuiSounds.select,
                    enabled: widget.sound,
                  );
                }
                entry.onCheckedChange?.call(!entry.checked);
                if (entry.closeOnSelect) widget.onClose(instant: keyboard);
              },
            ),
          );
        case BeuiDropdownRadioGroup():
          for (final item in entry.items) {
            addRow(
              _Row(
                label: item.label,
                leading: item.leading,
                shortcut: item.shortcut,
                enabled: item.enabled,
                checked: entry.value == item.value,
                isRadio: true,
                onActivate: (keyboard) {
                  // Upstream: `if (!closeOnSelect && !checked) playSelect()`.
                  if (!entry.closeOnSelect && entry.value != item.value) {
                    beuiPlaySound(
                      context,
                      BeuiSounds.select,
                      enabled: widget.sound,
                    );
                  }
                  entry.onValueChange?.call(item.value);
                  if (entry.closeOnSelect) widget.onClose(instant: keyboard);
                },
              ),
            );
          }
        case BeuiDropdownLabel():
          children.add(
            Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                _rowInset + (entry.inset ? _insetPadding : _labelPadding),
                6,
                _rowInset + _labelPadding,
                6,
              ),
              child: Text(
                entry.label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: colors.mutedForeground,
                ),
              ),
            ),
          );
        case BeuiDropdownSeparator():
          children.add(
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Divider(height: 1, thickness: 1, color: colors.border),
            ),
          );
        case BeuiDropdownSubMenu():
          addRow(
            _Row(
              label: entry.label,
              textValue: entry.textValue,
              icon: entry.icon,
              enabled: entry.enabled,
              sub: entry,
              onActivate: (_) {},
            ),
          );
      }
    }
  }

  Widget _rowWidget(
    BuildContext context,
    BeuiColors colors,
    int index,
    _Row row,
  ) {
    final rowKey = _rowKeys.putIfAbsent(index, GlobalKey.new);
    final fg = row.destructive ? colors.destructive : colors.foreground;
    final muted = row.destructive ? colors.destructive : colors.mutedForeground;
    final textColor = row.enabled ? fg : fg.withValues(alpha: 0.5);

    final content = Padding(
      padding: EdgeInsets.fromLTRB(_rowInset, 0, _rowInset, 0),
      child: ConstrainedBox(
        key: rowKey,
        // Grows for a description or large text; one plain line is 32px.
        constraints: const BoxConstraints(minHeight: _rowHeight),
        child: Padding(
          padding: EdgeInsetsDirectional.fromSTEB(
            row.inset ? _insetPadding : _labelPadding,
            6,
            _labelPadding,
            6,
          ),
          child: Row(
            crossAxisAlignment: row.description == null
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: [
              if (row.leading != null) ...[
                Padding(
                  // Level with the first line when there is a second one.
                  padding: EdgeInsets.only(
                    top: row.description == null ? 0 : 2,
                  ),
                  child: ExcludeSemantics(
                    child: IconTheme.merge(
                      data: IconThemeData(size: 16, color: muted),
                      child: row.leading!,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ] else if (row.icon != null) ...[
                Icon(row.icon, size: 16, color: muted),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      row.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        height: 20 / 14,
                        color: textColor,
                      ),
                    ),
                    if (row.description != null)
                      Text(
                        row.description!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          height: 16 / 12,
                          color: row.enabled
                              ? colors.mutedForeground
                              : colors.mutedForeground.withValues(alpha: 0.5),
                        ),
                      ),
                  ],
                ),
              ),
              if (row.shortcut != null) ...[
                const SizedBox(width: 16),
                ExcludeSemantics(
                  child: Text(
                    row.shortcut!,
                    style: TextStyle(
                      fontSize: 12,
                      color: colors.mutedForeground,
                    ),
                  ),
                ),
              ],
              // The mark sits at the end of the row, never before the label.
              if (row.checked != null) ...[
                const SizedBox(width: 8),
                SizedBox(
                  width: 16,
                  height: 16,
                  child: _CheckMark(
                    checked: row.checked!,
                    reduce: widget.reduce,
                    color: fg,
                  ),
                ),
              ],
              if (row.sub != null) ...[
                const SizedBox(width: 8),
                // Points toward the submenu: mirrored in right-to-left text.
                Transform.flip(
                  flipX: Directionality.of(context) == TextDirection.rtl,
                  child: Icon(
                    LucideIcons.chevron_right,
                    size: 16,
                    color: muted,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    final rowBody = Focus(
      focusNode: _rowNode(index),
      canRequestFocus: row.enabled,
      onFocusChange: (has) {
        if (!has || !row.enabled) return;
        if (_active != index) _setActive(index, glide: !_viaKeyboard);
        // Moving to another row closes a submenu it does not own.
        if (_openSub != null && _openSub != index) _dropSub();
      },
      child: MouseRegion(
        onHover: (event) {
          _lastPointer = event.position;
          _pointerHover(index);
        },
        onExit: (event) {
          if (_subTimerRow == index) _cancelSubTimer();
          // Leaving an open submenu's row toward it starts the grace corridor.
          if (row.sub == null || _openSub != index) return;
          _graceFrom = event.position;
          _graceUntil = clock.now().add(_subGrace);
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: row.enabled ? () => _activate(index, keyboard: false) : null,
          child: Semantics(
            button: true,
            enabled: row.enabled,
            checked: row.checked,
            inMutuallyExclusiveGroup: row.isRadio ? true : null,
            expanded: row.sub == null
                ? null
                : _openSub == index && widget.present,
            // The row's own texts name it.
            child: content,
          ),
        ),
      ),
    );

    final sub = row.sub;
    if (sub == null) return rowBody;

    final subRowKey = _subRowKeys.putIfAbsent(index, GlobalKey.new);
    final subPanelKey = _subPanelKeys.putIfAbsent(index, GlobalKey.new);
    final subOpen = _openSub == index && widget.present;
    return BeuiOverlay(
      open: subOpen,
      onDismiss: () => _closeSub(index),
      barrier: false,
      trapFocus: false,
      enterDuration: _subInstant
          ? Duration.zero
          : (widget.reduce ? _reducedDuration : _openDuration),
      exitDuration: (widget.present ? _subInstant : widget.instant)
          ? Duration.zero
          : _closeDuration,
      overlayBuilder: (context, animation, _) => _PanelLayer(
        animation: animation,
        reduce: MediaQuery.disableAnimationsOf(context),
        instant: widget.present ? _subInstant : widget.instant,
        present: subOpen,
        anchor: () => _globalRect(subRowKey),
        relayout: widget.relayout,
        side: BeuiMenuSide.bottom,
        align: BeuiMenuAlign.start,
        offset: 6,
        group: widget.group,
        node: _subNode(index),
        focus: _subFocus,
        entries: sub.items,
        sound: widget.sound,
        sub: true,
        panelKey: subPanelKey,
        report: _subReports.putIfAbsent(index, _Placement.new),
        rtl: Directionality.of(context) == TextDirection.rtl,
        // A pick or Tab in a submenu closes the whole menu.
        onClose: widget.onClose,
        onBack: () => _closeSub(index),
      ),
      child: KeyedSubtree(key: subRowKey, child: rowBody),
    );
  }

  /// Closes the submenu from the keyboard: at once, and back onto its row.
  void _closeSub(int index) {
    if (!mounted) return;
    setState(() {
      _openSub = null;
      _subInstant = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _rowNode(index).requestFocus();
    });
  }
}

class _CheckMark extends StatelessWidget {
  const _CheckMark({
    required this.checked,
    required this.reduce,
    required this.color,
  });

  final bool checked;
  final bool reduce;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final mark = Icon(LucideIcons.check, size: 14, color: color);
    if (reduce) {
      return AnimatedOpacity(
        opacity: checked ? 1 : 0,
        duration: const Duration(milliseconds: 100),
        child: mark,
      );
    }
    return SingleMotionBuilder(
      value: checked ? 1.0 : 0.0,
      motion: beuiSpringPanel,
      builder: (context, t, child) => Opacity(
        opacity: t.clamp(0.0, 1.0),
        child: Transform.scale(scale: 0.75 + 0.25 * t, child: child),
      ),
      child: mark,
    );
  }
}
