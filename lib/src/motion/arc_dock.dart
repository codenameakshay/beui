/// A four-button navigation bar with a raised center button that fans out
/// three quick actions.
///
/// Port of `components/motion/arc-dock.tsx`.
library;

import 'dart:math' as math;

import 'package:flutter/gestures.dart' show PointerDeviceKind, kPrimaryButton;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter/services.dart';

import '../locale/beui_locale.dart';
import '../theme/beui_colors.dart';
import '../tokens/motion.dart';
import '_arc_dock_geometry.dart';
import '_arc_dock_icons.dart';
import '_arc_dock_motion.dart';
import '_focus_ring.dart';
import '_focusable_detector.dart';

/// English defaults for [BeuiArcDock]. Override per dock with `labels`, or
/// app-wide with a [BeuiLocaleProvider] using namespace `'arcDock'`.
const beuiArcDockMessages = <String, String>{
  'dock': 'Dock',
  'create': 'Create',
  'close': 'Close',
  'discover': 'Discover',
  'layers': 'Layers',
  'messages': 'Messages',
  'studio': 'Studio',
  'draft': 'Draft',
  'capture': 'Capture',
  'voice': 'Voice',
};

/// One quick action fanned out above a [BeuiArcDock].
@immutable
class BeuiArcDockAction {
  /// Creates an action with a unique [id], accessible [label], and [icon].
  const BeuiArcDockAction({
    required this.id,
    required this.label,
    required this.icon,
  });

  /// Unique ID passed to [BeuiArcDock.onAction].
  final String id;

  /// Accessible name of the tool.
  final String label;

  /// Decorative icon for the tool.
  final Widget icon;
}

/// One destination in a [BeuiArcDock].
///
/// The upstream web-only `href` and `renderLink` fields are omitted; handle
/// navigation inside [BeuiArcDock.onChanged].
@immutable
class BeuiArcDockItem {
  /// Creates a destination with a unique [id], accessible [label], and [icon].
  const BeuiArcDockItem({
    required this.id,
    required this.label,
    required this.icon,
  });

  /// Unique destination ID used by [BeuiArcDock.value] and
  /// [BeuiArcDock.onChanged].
  final String id;

  /// Accessible name of the destination.
  final String label;

  /// Decorative icon for the page.
  final Widget icon;
}

bool _validSlots(List<({String id, String label})>? slots, int size) {
  if (slots == null) return true;
  if (slots.length != size) return false;
  final ids = <String>{};
  for (final slot in slots) {
    if (slot.id.trim().isEmpty || slot.label.trim().isEmpty) return false;
    if (!ids.add(slot.id)) return false;
  }
  return true;
}

/// A four-button navigation bar with a raised center button that fans out
/// three quick actions.
///
/// Pass [value] to control the active destination; omit it for internal state
/// starting at [defaultValue] (or the first item). Supplying invalid [items]
/// (not four distinct non-blank IDs/labels) or [actions] (not three) renders
/// nothing so misleading navigation is never exposed.
class BeuiArcDock extends StatefulWidget {
  /// Creates an Arc Dock.
  const BeuiArcDock({
    this.items,
    this.actions,
    this.value,
    this.defaultValue,
    this.onChanged,
    this.onAction,
    this.labels,
    super.key,
  });

  /// Four destinations from left to right, with distinct IDs. Omit for the
  /// built-in pages.
  final List<BeuiArcDockItem>? items;

  /// Three tools from left to right, with distinct IDs. Omit for the built-in
  /// actions.
  final List<BeuiArcDockAction>? actions;

  /// Controlled destination ID. An ID not in the dock selects nothing.
  final String? value;

  /// Initial destination ID when uncontrolled. Defaults to the first item.
  final String? defaultValue;

  /// Called when a destination is selected.
  final ValueChanged<String>? onChanged;

  /// Called with the selected action ID.
  final ValueChanged<String>? onAction;

  /// Accessible names for the navigation, buttons, and tool group.
  final Map<String, String>? labels;

  @override
  State<BeuiArcDock> createState() => _BeuiArcDockState();
}

class _BeuiArcDockState extends State<BeuiArcDock> {
  bool get _isValid =>
      _validSlots(
        widget.items?.map((i) => (id: i.id, label: i.label)).toList(),
        kArcDockTabIds.length,
      ) &&
      _validSlots(
        widget.actions?.map((a) => (id: a.id, label: a.label)).toList(),
        kArcDockTools.length,
      );

  @override
  Widget build(BuildContext context) {
    if (!_isValid) return const SizedBox.shrink();
    return _ArcDockInner(
      items: widget.items,
      actions: widget.actions,
      value: widget.value,
      defaultValue: widget.defaultValue,
      onChanged: widget.onChanged,
      onAction: widget.onAction,
      labels: widget.labels,
    );
  }
}

class _ArcDockInner extends StatefulWidget {
  const _ArcDockInner({
    required this.items,
    required this.actions,
    required this.value,
    required this.defaultValue,
    required this.onChanged,
    required this.onAction,
    required this.labels,
  });

  final List<BeuiArcDockItem>? items;
  final List<BeuiArcDockAction>? actions;
  final String? value;
  final String? defaultValue;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onAction;
  final Map<String, String>? labels;

  @override
  State<_ArcDockInner> createState() => _ArcDockInnerState();
}

class _ArcDockInnerState extends State<_ArcDockInner>
    with TickerProviderStateMixin {
  final Object _tapGroup = Object();
  final FocusNode _plusFocus = FocusNode(debugLabel: 'ArcDockPlus');
  final Map<String, FocusNode> _tabFocus = {};
  final Map<String, FocusNode> _toolFocus = {};
  final GlobalKey _dockKey = GlobalKey();

  late ArcDockMachine _machine;
  late String _selected;
  bool _open = false;
  bool _plusFocused = false;
  bool _plusPressed = false;
  int? _pressedTool;
  String? _focusedTabId;
  String? _focusedToolId;
  String _layoutSignature = '';
  bool _reduced = false;
  bool _didInit = false;

  final Set<String> _hoveredTabs = {};
  final Set<String> _focusedTabs = {};
  final Set<String> _focusedTools = {};

  List<String> get _pageIds =>
      widget.items?.map((i) => i.id).toList() ?? kArcDockTabIds;

  List<String> get _actionIds =>
      widget.actions?.map((a) => a.id).toList() ??
      kArcDockTools.map((t) => t.id).toList();

  int get _currentIndex {
    final target = widget.value ?? _selected;
    return _pageIds.indexOf(target);
  }

  String _computeLayoutSignature() =>
      '${_pageIds.join('\u0000')}|${_actionIds.join('\u0000')}';

  FocusNode _focusForTab(String id) =>
      _tabFocus.putIfAbsent(id, () => FocusNode(debugLabel: 'ArcDockTab($id)'));

  FocusNode _focusForTool(String id) => _toolFocus.putIfAbsent(
    id,
    () => FocusNode(debugLabel: 'ArcDockTool($id)'),
  );

  void _pruneFocusNodes() {
    final pageSet = _pageIds.toSet();
    final toolSet = _actionIds.toSet();
    _hoveredTabs.removeWhere((id) => !pageSet.contains(id));
    _focusedTabs.removeWhere((id) => !pageSet.contains(id));
    _focusedTools.removeWhere((id) => !toolSet.contains(id));
    for (final id in _tabFocus.keys.toList()) {
      if (!pageSet.contains(id)) {
        if (_focusedTabId == id) {
          _focusedTabId = null;
          _plusFocus.requestFocus();
        }
        _tabFocus.remove(id)?.dispose();
      }
    }
    for (final id in _toolFocus.keys.toList()) {
      if (!toolSet.contains(id)) {
        if (_focusedToolId == id) {
          _focusedToolId = null;
          _plusFocus.requestFocus();
        }
        _toolFocus.remove(id)?.dispose();
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _selected = widget.defaultValue ?? _pageIds.first;
    final initialCurrent = _currentIndex;
    if (initialCurrent < 0 && widget.value == null) {
      _selected = _pageIds.first;
    }
    _layoutSignature = _computeLayoutSignature();
    _machine = ArcDockMachine(
      vsync: this,
      initiallyOpen: _open,
      initialCurrent: _currentIndex,
    );
    FocusManager.instance.addListener(_onGlobalFocusChange);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextReduced = MediaQuery.disableAnimationsOf(context);
    if (!_didInit) {
      _didInit = true;
      _reduced = nextReduced;
      _machine.setReduced(_reduced);
      return;
    }
    if (nextReduced != _reduced) {
      _reduced = nextReduced;
      _machine.choose(_currentIndex, snap: true);
      _machine.setOpen(_open, reduced: _reduced);
    }
  }

  @override
  void didUpdateWidget(_ArcDockInner oldWidget) {
    super.didUpdateWidget(oldWidget);
    final prevCurrent = oldWidget.value ?? _selected;
    final prevSig = _layoutSignature;
    final nextSig = _computeLayoutSignature();

    if (widget.value == null && !_pageIds.contains(_selected)) {
      _selected = _pageIds.first;
    }

    _pruneFocusNodes();

    final current = _currentIndex;
    final rebind = nextSig != prevSig;
    if (rebind) {
      _layoutSignature = nextSig;
      _machine.resetForLayout(open: _open, current: current, reduced: _reduced);
    } else if ((widget.value ?? _selected) != prevCurrent) {
      _machine.choose(current, snap: _reduced);
    }
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_onGlobalFocusChange);
    _machine.dispose();
    _plusFocus.dispose();
    for (final node in _tabFocus.values) {
      node.dispose();
    }
    for (final node in _toolFocus.values) {
      node.dispose();
    }
    super.dispose();
  }

  void _onGlobalFocusChange() {
    if (!_open || !mounted) return;
    final primary = FocusManager.instance.primaryFocus;
    if (primary == null) return;
    final inside =
        primary == _plusFocus ||
        _tabFocus.values.contains(primary) ||
        _toolFocus.values.contains(primary);
    if (!inside) {
      _close();
    }
  }

  void _close() {
    if (!_open) return;
    if (_focusedToolId != null) {
      _plusFocus.requestFocus();
    }
    _machine.point(-1);
    _machine.setPress(false);
    setState(() => _open = false);
    _machine.setOpen(false, reduced: _reduced);
  }

  void _toggleOpen() {
    if (_open) {
      _close();
    } else {
      setState(() => _open = true);
      _machine.setOpen(true, reduced: _reduced);
      // A press focuses the button too, so Escape closes what it opened.
      _plusFocus.requestFocus();
    }
  }

  void _selectTab(int index, {required bool fromPointer}) {
    final id = _pageIds[index];
    if (_open) _close();
    if (widget.value == null && _selected != id) {
      setState(() => _selected = id);
    }
    final current = widget.value == null ? _pageIds.indexOf(id) : _currentIndex;
    _machine.choose(current, snap: _reduced);
    if (fromPointer && !_reduced) {
      _machine.touch(index);
    }
    widget.onChanged?.call(id);
  }

  void _selectTool(int index) {
    _pressedTool = null;
    final id = _actionIds[index];
    _close();
    widget.onAction?.call(id);
  }

  /// Ends a press that did not become a tap.
  void _dropTool() {
    _pressedTool = null;
    _machine.point(-1);
    _machine.setPress(false);
  }

  void _moveAlong(List<String> ids, int index, int delta, bool isTool) {
    final next = (index + delta + ids.length) % ids.length;
    final node = isTool ? _focusForTool(ids[next]) : _focusForTab(ids[next]);
    node.requestFocus();
  }

  Offset? _toDockLocal(Offset globalPosition) {
    final box = _dockKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return box.globalToLocal(globalPosition);
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final palette = ArcDockPalette.from(colors);
    final t = BeuiTranslator.of(
      context,
      'arcDock',
      beuiArcDockMessages,
      widget.labels,
    );
    final current = _currentIndex;
    final pageIds = _pageIds;
    final actionIds = _actionIds;

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : kArcDockBarWidth;
        final width = math.min(kArcDockBarWidth, maxW);
        final scale = width / kArcDockBarWidth;

        final child = SizedBox(
          width: width,
          height: kArcDockHeight * scale,
          child: OverflowBox(
            alignment: Alignment.bottomCenter,
            minWidth: kArcDockBarWidth,
            maxWidth: kArcDockBarWidth,
            minHeight: kArcDockHeight,
            maxHeight: kArcDockHeight,
            child: Transform.scale(
              scale: scale,
              alignment: Alignment.bottomCenter,
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: TapRegion(
                  groupId: _tapGroup,
                  onTapOutside: (_) {
                    if (_open) _close();
                  },
                  child: _buildDockBody(
                    palette: palette,
                    t: t,
                    current: current,
                    pageIds: pageIds,
                    actionIds: actionIds,
                  ),
                ),
              ),
            ),
          ),
        );

        return Semantics(
          container: true,
          explicitChildNodes: true,
          label: t('dock'),
          child: child,
        );
      },
    );
  }

  Widget _buildDockBody({
    required ArcDockPalette palette,
    required BeuiTranslator t,
    required int current,
    required List<String> pageIds,
    required List<String> actionIds,
  }) {
    final surface = Positioned(
      left: 0,
      bottom: 0,
      width: kArcDockBarWidth,
      height: kArcDockHeight,
      child: IgnorePointer(
        child: CustomPaint(
          painter: ArcDockSurfacePainter(machine: _machine, palette: palette),
        ),
      ),
    );

    final toolsGroup = Positioned(
      left: kArcDockBarWidth / 2 - kArcDockArc,
      top: 0,
      width: 2 * kArcDockArc,
      height: kArcDockArc - kArcDockDrop,
      child: ClipRect(
        child: ExcludeSemantics(
          excluding: !_open,
          child: ExcludeFocus(
            excluding: !_open,
            child: IgnorePointer(
              ignoring: !_open,
              child: Semantics(
                container: true,
                explicitChildNodes: true,
                sortKey: const OrdinalSortKey(3),
                label: _open ? t('create') : null,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    for (var i = 0; i < kArcDockTools.length; i++)
                      _buildToolTarget(
                        index: i,
                        id: actionIds[i],
                        t: t,
                        actionIds: actionIds,
                      ),
                    for (var i = 0; i < kArcDockTools.length; i++)
                      _buildToolSlice(index: i),
                    for (var i = 0; i < kArcDockTools.length; i++)
                      _buildToolRider(
                        index: i,
                        id: actionIds[i],
                        palette: palette,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    const barTop = kArcDockArc - kArcDockDrop;
    final plusButton = Positioned(
      left: kArcDockBarWidth / 2 - kArcDockPlus,
      top: barTop + kArcDockDrop - kArcDockPlus,
      width: 2 * kArcDockPlus,
      height: 2 * kArcDockPlus,
      child: _buildPlusButton(palette: palette, t: t),
    );

    return FocusTraversalGroup(
      policy: OrderedTraversalPolicy(),
      child: SizedBox(
        width: kArcDockBarWidth,
        height: kArcDockHeight,
        child: MouseRegion(
          hitTestBehavior: HitTestBehavior.deferToChild,
          onHover: (event) {
            if (event.kind == PointerDeviceKind.mouse) {
              final local = _toDockLocal(event.position);
              if (local != null) _machine.look(local);
            }
          },
          onExit: (_) => _machine.look(null),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              surface,
              Positioned(
                left: 0,
                right: 0,
                top: barTop,
                height: kArcDockBarHeight,
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  child: SizedBox(
                    key: _dockKey,
                    width: kArcDockBarWidth,
                    height: kArcDockBarHeight,
                    child: Padding(
                      padding: const EdgeInsets.all(kArcDockPad),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _buildTab(
                                index: 0,
                                id: pageIds[0],
                                selected: current == 0,
                                palette: palette,
                                t: t,
                                pageIds: pageIds,
                              ),
                              const SizedBox(width: kArcDockGap),
                              _buildTab(
                                index: 1,
                                id: pageIds[1],
                                selected: current == 1,
                                palette: palette,
                                t: t,
                                pageIds: pageIds,
                              ),
                            ],
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _buildTab(
                                index: 2,
                                id: pageIds[2],
                                selected: current == 2,
                                palette: palette,
                                t: t,
                                pageIds: pageIds,
                              ),
                              const SizedBox(width: kArcDockGap),
                              _buildTab(
                                index: 3,
                                id: pageIds[3],
                                selected: current == 3,
                                palette: palette,
                                t: t,
                                pageIds: pageIds,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              toolsGroup,
              plusButton,
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTab({
    required int index,
    required String id,
    required bool selected,
    required ArcDockPalette palette,
    required BeuiTranslator t,
    required List<String> pageIds,
  }) {
    final item = widget.items?[index];
    final label = item?.label ?? t(kArcDockTabIds[index]);
    final iconState = _machine.tabs[index];
    final focusNode = _focusForTab(id);
    final active = selected || _hoveredTabs.contains(id);
    final targetColor = active ? palette.inkOn : palette.ink;
    final radius = BorderRadius.circular(kArcDockCorner);

    // Left tiles, button, tools, right tiles: the source's order.
    final order = index < 2 ? index : index + 4;
    return KeyedSubtree(
      key: ValueKey('tab-$id'),
      child: FocusTraversalOrder(
        order: NumericFocusOrder(order.toDouble()),
        child: Semantics(
          container: true,
          sortKey: OrdinalSortKey(order.toDouble()),
          button: true,
          selected: selected,
          label: label,
          onTap: () => _selectTab(index, fromPointer: false),
          child: BeuiFocusableDetector(
            focusNode: focusNode,
            mouseCursor: SystemMouseCursors.click,
            onShowFocusHighlight: (show) {
              final changed = show
                  ? _focusedTabs.add(id)
                  : _focusedTabs.remove(id);
              if (changed) setState(() {});
            },
            onShowHoverHighlight: (show) {
              final changed = show
                  ? _hoveredTabs.add(id)
                  : _hoveredTabs.remove(id);
              if (changed) setState(() {});
            },
            onFocusChange: (focused) {
              if (focused) {
                _focusedTabId = id;
              } else if (_focusedTabId == id) {
                _focusedTabId = null;
              }
            },
            shortcuts: {
              const SingleActivator(LogicalKeyboardKey.arrowRight):
                  const _NextIntent(),
              const SingleActivator(LogicalKeyboardKey.arrowLeft):
                  const _PrevIntent(),
              // Closed, Escape is for whatever is round the dock.
              if (_open)
                const SingleActivator(LogicalKeyboardKey.escape):
                    const _CloseIntent(),
              const SingleActivator(LogicalKeyboardKey.enter):
                  const ActivateIntent(),
              const SingleActivator(LogicalKeyboardKey.space):
                  const ActivateIntent(),
            },
            actions: {
              _NextIntent: CallbackAction<_NextIntent>(
                onInvoke: (_) {
                  _moveAlong(pageIds, index, 1, false);
                  return null;
                },
              ),
              _PrevIntent: CallbackAction<_PrevIntent>(
                onInvoke: (_) {
                  _moveAlong(pageIds, index, -1, false);
                  return null;
                },
              ),
              _CloseIntent: CallbackAction<_CloseIntent>(
                onInvoke: (_) {
                  if (_open) _close();
                  return null;
                },
              ),
              ActivateIntent: CallbackAction<ActivateIntent>(
                onInvoke: (_) {
                  _selectTab(index, fromPointer: false);
                  return null;
                },
              ),
            },
            child: BeuiFocusRing(
              focused: _focusedTabs.contains(id),
              color: palette.focus,
              offset: 2,
              borderRadius: radius,
              child: Listener(
                onPointerDown: (e) {
                  final local = e.localPosition;
                  _machine.hold(
                    index,
                    tip: Offset(
                      local.dx - kArcDockTile / 2,
                      local.dy - kArcDockTile / 2,
                    ),
                  );
                },
                onPointerUp: (_) => _machine.hold(index),
                onPointerCancel: (_) => _machine.hold(index),
                child: MouseRegion(
                  onExit: (_) => _machine.hold(index),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    onTap: () => _selectTab(index, fromPointer: true),
                    child: SizedBox(
                      width: kArcDockTile,
                      height: kArcDockTile,
                      child: _TileSurface(
                        iconState: iconState,
                        palette: palette,
                        radius: radius,
                        targetColor: targetColor,
                        icon: item?.icon,
                        builtInId: item == null ? kArcDockTabIds[index] : null,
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

  Widget _buildPlusButton({
    required ArcDockPalette palette,
    required BeuiTranslator t,
  }) {
    final label = t(_open ? 'close' : 'create');
    final radius = BorderRadius.circular(kArcDockPlus);

    return FocusTraversalOrder(
      order: const NumericFocusOrder(2),
      child: Semantics(
        container: true,
        sortKey: const OrdinalSortKey(2),
        button: true,
        expanded: _open,
        label: label,
        onTap: _toggleOpen,
        child: BeuiFocusableDetector(
          focusNode: _plusFocus,
          mouseCursor: SystemMouseCursors.click,
          onShowFocusHighlight: (show) {
            if (_plusFocused != show) setState(() => _plusFocused = show);
          },
          shortcuts: {
            if (_open)
              const SingleActivator(LogicalKeyboardKey.escape):
                  const _CloseIntent(),
            const SingleActivator(LogicalKeyboardKey.enter):
                const ActivateIntent(),
            const SingleActivator(LogicalKeyboardKey.space):
                const ActivateIntent(),
          },
          actions: {
            _CloseIntent: CallbackAction<_CloseIntent>(
              onInvoke: (_) {
                if (_open) _close();
                return null;
              },
            ),
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                _toggleOpen();
                return null;
              },
            ),
          },
          child: BeuiFocusRing(
            focused: _plusFocused,
            color: palette.focus,
            offset: 2,
            borderRadius: radius,
            child: Listener(
              onPointerDown: (_) {
                if (!_plusPressed) setState(() => _plusPressed = true);
              },
              onPointerUp: (_) {
                if (_plusPressed) setState(() => _plusPressed = false);
              },
              onPointerCancel: (_) {
                if (_plusPressed) setState(() => _plusPressed = false);
              },
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTap: _toggleOpen,
                child: Container(
                  width: 2 * kArcDockPlus,
                  height: 2 * kArcDockPlus,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [palette.plusTop, palette.lit],
                      stops: const [0.0, 0.88],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: palette.shadow,
                        offset: const Offset(0, 6),
                        blurRadius: 10,
                        spreadRadius: -2,
                      ),
                      BoxShadow(
                        color: palette.shadow,
                        offset: const Offset(0, 1),
                        blurRadius: 2,
                      ),
                    ],
                  ),
                  child: ClipOval(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (!_reduced)
                          IgnorePointer(
                            child: AnimatedSlide(
                              offset: _plusPressed
                                  ? Offset.zero
                                  : const Offset(0, 1),
                              duration: Duration(
                                milliseconds: _plusPressed ? 160 : 240,
                              ),
                              curve: beuiEaseOut,
                              child: const DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Color(0x00FFFFFF),
                                      Color(0x38FFFFFF),
                                      Color(0x99FFFFFF),
                                    ],
                                    stops: [0.0, 0.45, 1.0],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        IgnorePointer(
                          child: CustomPaint(
                            painter: ArcDockInsetShadowPainter(
                              borderRadius: radius,
                              shadows: const [
                                (
                                  offset: Offset.zero,
                                  blur: 5,
                                  spread: 2,
                                  color: Color(0x42FFFFFF),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Center(
                          child: AnimatedBuilder(
                            animation: _machine,
                            builder: (_, child) => Transform.rotate(
                              angle: _machine.plusRotationRad,
                              child: child,
                            ),
                            child: SizedBox(
                              width: 28,
                              height: 28,
                              child: CustomPaint(
                                painter: _PlusGlyphPainter(
                                  color: palette.primaryForeground,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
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

  /// Where a screen reader and the keyboard find tool [index]. It lies under the
  /// slices, which take every press.
  Widget _buildToolTarget({
    required int index,
    required String id,
    required BeuiTranslator t,
    required List<String> actionIds,
  }) {
    final label = widget.actions?[index].label ?? t(kArcDockTools[index].id);
    final focusNode = _focusForTool(id);
    final at = kArcDockTools[index].at;
    final restX = kArcDockArc + kArcDockOrbit * math.cos(at);
    final restY = kArcDockArc - kArcDockOrbit * math.sin(at);
    const semanticSize = 48.0;
    return Positioned(
      left: restX - semanticSize / 2,
      top: restY - semanticSize / 2,
      width: semanticSize,
      height: semanticSize,
      child: FocusTraversalOrder(
        order: NumericFocusOrder(3 + index.toDouble()),
        child: KeyedSubtree(
          key: ValueKey('tool-$id'),
          child: Semantics(
            container: true,
            sortKey: OrdinalSortKey(index.toDouble()),
            button: true,
            label: _open ? label : null,
            onTap: () => _selectTool(index),
            child: BeuiFocusableDetector(
              enabled: _open,
              focusNode: focusNode,
              onShowFocusHighlight: (show) {
                final changed = show
                    ? _focusedTools.add(id)
                    : _focusedTools.remove(id);
                if (changed) setState(() {});
              },
              onFocusChange: (focused) {
                if (focused) {
                  _focusedToolId = id;
                  // Keyboard focus lands the tools at once; a press leaves sweep.
                  if (_pressedTool == null) {
                    _machine.point(index, fromKeys: true);
                  }
                } else {
                  if (_focusedToolId == id) _focusedToolId = null;
                  _machine.point(-1);
                }
              },
              shortcuts: const {
                SingleActivator(LogicalKeyboardKey.arrowRight): _NextIntent(),
                SingleActivator(LogicalKeyboardKey.arrowLeft): _PrevIntent(),
                SingleActivator(LogicalKeyboardKey.escape): _CloseIntent(),
                SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
                SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
              },
              actions: {
                _NextIntent: CallbackAction<_NextIntent>(
                  onInvoke: (_) {
                    _moveAlong(actionIds, index, 1, true);
                    return null;
                  },
                ),
                _PrevIntent: CallbackAction<_PrevIntent>(
                  onInvoke: (_) {
                    _moveAlong(actionIds, index, -1, true);
                    return null;
                  },
                ),
                _CloseIntent: CallbackAction<_CloseIntent>(
                  onInvoke: (_) {
                    if (_open) _close();
                    return null;
                  },
                ),
                ActivateIntent: CallbackAction<ActivateIntent>(
                  onInvoke: (_) {
                    _selectTool(index);
                    return null;
                  },
                ),
              },
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildToolSlice({required int index}) {
    final at = kArcDockTools[index].at;
    // Full pie-sector hit area matching CSS `clip-path: third(at)`.
    return Positioned(
      left: 0,
      top: 0,
      width: 2 * kArcDockArc,
      height: kArcDockArc,
      child: ClipPath(
        clipper: _ThirdClipper(at),
        child: ExcludeSemantics(
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) {
              if (_open) _machine.point(index);
            },
            onExit: (_) {
              if (!_open) return;
              _machine.point(-1);
              _machine.setPress(false);
            },
            child: Listener(
              onPointerDown: (e) {
                // Another button never taps, so nothing would end the press.
                if (e.buttons != kPrimaryButton) return;
                final local = _toDockLocal(e.position);
                final tool = local == null
                    ? index
                    : _machine.toolAt(local, index);
                _pressedTool = tool;
                _machine.point(tool);
                _machine.setPress(true);
              },
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                // The tool that was under the press, which may have moved.
                onTap: () => _selectTool(_pressedTool ?? index),
                onTapCancel: _dropTool,
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildToolRider({
    required int index,
    required String id,
    required ArcDockPalette palette,
  }) {
    final action = widget.actions?[index];
    final iconState = _machine.tools[index];

    return Positioned(
      left: kArcDockArc - 13,
      top: kArcDockArc - 13,
      width: 26,
      height: 26,
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: AnimatedBuilder(
            animation: _machine,
            builder: (_, child) {
              final pose = _machine.toolPose(index);
              if (!pose.visible) return const SizedBox.shrink();
              return Transform.translate(
                offset: pose.offset,
                child: Transform.rotate(angle: pose.lag, child: child),
              );
            },
            child: BeuiFocusRing(
              focused: _focusedTools.contains(id),
              color: palette.focus,
              offset: 3,
              borderRadius: BorderRadius.circular(13),
              child: Center(
                child: action != null
                    ? IconTheme.merge(
                        data: IconThemeData(color: palette.ink, size: 26),
                        child: action.icon,
                      )
                    : SizedBox(
                        width: 26,
                        height: 26,
                        child: CustomPaint(
                          painter: ArcDockIconPainter(
                            id: kArcDockTools[index].id,
                            color: palette.ink,
                            lit: palette.lit,
                            inkOn: palette.inkOn,
                            paper: palette.paper,
                            readFill: () => iconState.fill.x,
                            readTurns: () => iconState.turns.x,
                            readLook: () => iconState.look,
                            repaint: iconState,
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

/// One destination tile surface driven directly by its [ArcDockIconState].
class _TileSurface extends StatelessWidget {
  const _TileSurface({
    required this.iconState,
    required this.palette,
    required this.radius,
    required this.targetColor,
    required this.icon,
    required this.builtInId,
  });

  final ArcDockIconState iconState;
  final ArcDockPalette palette;
  final BorderRadius radius;
  final Color targetColor;
  final Widget? icon;
  final String? builtInId;

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Drop shadow fading out as the tile sinks under a press.
        Positioned.fill(
          child: AnimatedBuilder(
            animation: iconState,
            builder: (_, child) => Opacity(
              opacity: (1 - iconState.held.x).clamp(0.0, 1.0),
              child: child,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                boxShadow: [
                  BoxShadow(
                    color: palette.shadow,
                    offset: const Offset(0, 5),
                    blurRadius: 8,
                    spreadRadius: -2,
                  ),
                  BoxShadow(
                    color: palette.shadow,
                    offset: const Offset(0, 1),
                    blurRadius: 2,
                  ),
                ],
              ),
            ),
          ),
        ),
        // Tile background gradient.
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: radius,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [palette.tileTop, palette.tileMid, palette.tileBottom],
                stops: palette.dark
                    ? const [0.0, 0.70, 1.0]
                    : const [0.0, 0.35, 1.0],
              ),
            ),
          ),
        ),
        // Bottom glow, press dent, and inner edge highlight clipped to tile.
        Positioned.fill(
          child: ClipRRect(
            borderRadius: radius,
            child: Stack(
              fit: StackFit.expand,
              children: [
                AnimatedBuilder(
                  animation: iconState,
                  builder: (_, _) {
                    final up = iconState.fill.x;
                    final depth = iconState.held.x;
                    final dx = iconState.tip.dx * 0.5 * (1 - up);
                    final dy = (1 - math.max(up, 0.42 * depth)) * kArcDockTile;
                    final opacity = math.min(
                      1.0,
                      0.5 + 2 * up * (1 - up) + 0.45 * depth,
                    );
                    return Opacity(
                      opacity: opacity.clamp(0.0, 1.0),
                      child: Transform.translate(
                        offset: Offset(dx, dy),
                        child: OverflowBox(
                          minWidth: kArcDockTile * 1.6,
                          maxWidth: kArcDockTile * 1.6,
                          minHeight: kArcDockTile,
                          maxHeight: kArcDockTile,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: RadialGradient(
                                center: Alignment.bottomCenter,
                                radius: 1.0,
                                colors: [
                                  palette.glowCenter,
                                  palette.shadow,
                                  Colors.transparent,
                                ],
                                stops: const [0.0, 0.65, 1.0],
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                AnimatedBuilder(
                  animation: iconState,
                  builder: (_, _) {
                    final depth = iconState.held.x;
                    if (depth <= 0.001) return const SizedBox.shrink();
                    return Opacity(
                      opacity: depth.clamp(0.0, 1.0),
                      child: Transform.translate(
                        offset: iconState.tip,
                        child: OverflowBox(
                          minWidth: 76,
                          maxWidth: 76,
                          minHeight: 76,
                          maxHeight: 76,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: RadialGradient(
                                colors: [palette.shadow, Colors.transparent],
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                IgnorePointer(
                  child: CustomPaint(
                    painter: ArcDockInsetShadowPainter(
                      borderRadius: radius,
                      shadows: palette.dark
                          ? [
                              (
                                offset: const Offset(0, 1),
                                blur: 0,
                                spread: 0,
                                color: palette.glint,
                              ),
                              (
                                offset: Offset.zero,
                                blur: 5,
                                spread: 1,
                                color: palette.border,
                              ),
                            ]
                          : [
                              (
                                offset: Offset.zero,
                                blur: 5,
                                spread: 2,
                                color: palette.glint,
                              ),
                            ],
                    ),
                  ),
                ),
                AnimatedBuilder(
                  animation: iconState,
                  builder: (_, child) {
                    final depth = iconState.held.x;
                    if (depth <= 0.001) return const SizedBox.shrink();
                    return Opacity(
                      opacity: depth.clamp(0.0, 1.0),
                      child: child,
                    );
                  },
                  child: CustomPaint(
                    painter: ArcDockInsetShadowPainter(
                      borderRadius: radius,
                      shadows: [
                        (
                          offset: const Offset(0, 5),
                          blur: 9,
                          spread: -1,
                          color: palette.shadow,
                        ),
                        (
                          offset: Offset.zero,
                          blur: 0,
                          spread: 0.5,
                          color: palette.rim,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        // Icon with 150ms color transition.
        Center(
          child: TweenAnimationBuilder<Color?>(
            tween: ColorTween(end: targetColor),
            duration: reduced
                ? Duration.zero
                : const Duration(milliseconds: 150),
            curve: beuiEaseOut,
            builder: (_, color, _) {
              final resolved = color ?? targetColor;
              if (icon != null) {
                return IconTheme.merge(
                  data: IconThemeData(color: resolved, size: 30),
                  child: ExcludeSemantics(child: icon!),
                );
              }
              return SizedBox(
                width: 30,
                height: 30,
                child: CustomPaint(
                  painter: ArcDockIconPainter(
                    id: builtInId!,
                    color: resolved,
                    lit: palette.lit,
                    inkOn: palette.inkOn,
                    paper: palette.paper,
                    readFill: () => iconState.fill.x,
                    readTurns: () => iconState.turns.x,
                    readLook: () => iconState.look,
                    repaint: iconState,
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ThirdClipper extends CustomClipper<Path> {
  _ThirdClipper(this.at) : _path = arcDockThirdPath(at);

  final double at;
  final Path _path;

  @override
  Path getClip(Size size) => _path;

  @override
  bool shouldReclip(_ThirdClipper oldClipper) => at != oldClipper.at;
}

class _PlusGlyphPainter extends CustomPainter {
  const _PlusGlyphPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6 * s
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(12 * s, 5.4 * s), Offset(12 * s, 18.6 * s), paint);
    canvas.drawLine(Offset(5.4 * s, 12 * s), Offset(18.6 * s, 12 * s), paint);
  }

  @override
  bool shouldRepaint(_PlusGlyphPainter oldDelegate) =>
      color != oldDelegate.color;
}

class _NextIntent extends Intent {
  const _NextIntent();
}

class _PrevIntent extends Intent {
  const _PrevIntent();
}

class _CloseIntent extends Intent {
  const _CloseIntent();
}
