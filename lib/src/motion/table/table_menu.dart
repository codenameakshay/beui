part of 'table.dart';

/// One entry in a [_TableMenu] (source `TableMenuItem`).
@immutable
class _TableMenuEntry {
  const _TableMenuEntry({
    required this.label,
    required this.icon,
    required this.onSelect,
    this.destructive = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onSelect;
  final bool destructive;
}

const double _menuWidth = 188;

/// Gap between a trigger and its panel (source `mt-1`).
const double _menuGap = 4;

/// Keeps the panel this far from the screen's edges (source `placement.ts`).
const double _menuEdge = 8;

/// One item's height: 6px padding each side around a 20px line, which grows
/// with the user's text.
double _menuItemHeight(BuildContext context) =>
    12 + MediaQuery.textScalerOf(context).scale(14) * 20 / 14;

/// The small handle-triggered dropdown shared by the row and column handles -
/// the Flutter port of `table-menu.tsx`.
///
/// The trigger is a tiny primary pill. The panel opens through [BeuiOverlay]
/// (root overlay, so it escapes the table's scroll clip) and springs in on
/// `SPRING_PANEL` (scale 0.96 → 1, y -4 → 0, opacity). Reduced motion drops the
/// scale and slide.
///
/// An outside press only closes: the overlay's barrier takes it, so it never
/// reaches the row control under the panel. The trigger toggles on its own
/// press. Escape closes, and focus returns to the trigger. Arrows, Home and End
/// move between items. The panel is kept on screen by flipping above the
/// trigger when there is no room below, and by sliding in from the edges.
class _TableMenu extends StatefulWidget {
  const _TableMenu({
    required this.label,
    required this.onOpenChanged,
    required this.colors,
    required this.width,
    required this.height,
    required this.icon,
    required this.items,
  });

  final BeuiColors colors;
  final String label;
  final ValueChanged<bool> onOpenChanged;
  final double width;
  final double height;
  final IconData icon;
  final List<_TableMenuEntry> items;

  @override
  State<_TableMenu> createState() => _TableMenuState();
}

class _TableMenuState extends State<_TableMenu> {
  bool _open = false;
  bool _focused = false;
  final GlobalKey _triggerKey = GlobalKey();
  final BeuiMenuNavigator _navigator = BeuiMenuNavigator();
  final List<FocusNode> _itemFocus = [];
  late final FocusNode _focusNode = FocusNode(
    onKeyEvent: (_, event) {
      if (!_open || event is! KeyDownEvent) return KeyEventResult.ignored;
      final key = event.logicalKey;
      if (key == LogicalKeyboardKey.arrowDown ||
          (key == LogicalKeyboardKey.tab &&
              !HardwareKeyboard.instance.isShiftPressed)) {
        _itemNode(0).requestFocus();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowUp) {
        _itemNode(widget.items.length - 1).requestFocus();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    },
  );

  FocusNode _itemNode(int index) {
    while (_itemFocus.length <= index) {
      _itemFocus.add(FocusNode());
    }
    return _itemFocus[index];
  }

  @override
  void initState() {
    super.initState();
    BeuiInputModality.attach();
  }

  @override
  void dispose() {
    BeuiInputModality.detach();
    _navigator.dispose();
    _focusNode.dispose();
    for (final node in _itemFocus) {
      node.dispose();
    }
    super.dispose();
  }

  void _setOpen(bool v) {
    widget.onOpenChanged(v);
    setState(() => _open = v);
    if (!v) _focusNode.requestFocus();
  }

  /// Moves the highlight to [index] from the keyboard.
  void _focusItem(int index) => _itemNode(index).requestFocus();

  /// Arrow, Home and End move between items; Escape closes. Enter and Space
  /// are the items' own activate shortcuts.
  KeyEventResult _onPanelKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final count = widget.items.length;
    final enabled = List<bool>.filled(count, true);
    final current =
        [
          for (var i = 0; i < count; i++)
            if (_itemNode(i).hasFocus) i,
        ].firstOrNull ??
        -1;
    final key = event.logicalKey;
    int? target;
    if (key == LogicalKeyboardKey.arrowDown) {
      target = _navigator.arrow(
        current: current,
        enabled: enabled,
        forward: true,
      );
    } else if (key == LogicalKeyboardKey.arrowUp) {
      target = _navigator.arrow(
        current: current,
        enabled: enabled,
        forward: false,
      );
    } else if (key == LogicalKeyboardKey.home) {
      target = _navigator.edge(enabled: enabled, first: true);
    } else if (key == LogicalKeyboardKey.end) {
      target = _navigator.edge(enabled: enabled, first: false);
    } else if (key == LogicalKeyboardKey.escape) {
      _setOpen(false);
      return KeyEventResult.handled;
    }
    if (target == null) return KeyEventResult.ignored;
    _focusItem(target);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    if (widget.items.isEmpty) return const SizedBox.shrink();

    return BeuiOverlay(
      open: _open,
      onDismiss: () => _setOpen(false),
      barrier: true,
      barrierColor: const Color(0x00000000),
      trapFocus: false,
      enterDuration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 240),
      exitDuration: Duration.zero,
      overlayBuilder: _buildMenu,
      child: Semantics(
        button: true,
        container: true,
        label: widget.label,
        child: FocusableActionDetector(
          focusNode: _focusNode,
          onFocusChange: (focused) => setState(() => _focused = focused),
          shortcuts: const {
            SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
          },
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                _setOpen(!_open);
                return null;
              },
            ),
          },
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                _focusNode.requestFocus();
                _setOpen(!_open);
              },
              child: BeuiFocusRing(
                focused: _focused && BeuiInputModality.keyboard.value,
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  key: _triggerKey,
                  width: widget.width,
                  height: widget.height,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: colors.primary,
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.12),
                        blurRadius: 4,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  child: Icon(
                    widget.icon,
                    size: 12,
                    color: colors.primaryForeground,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Where the panel's top-left sits, relative to the trigger's top-left. It
  /// opens under the trigger's right edge, flips above when there is no room
  /// below, and slides in from the screen's edges.
  Offset _panelOffset(BuildContext context) {
    final box = _triggerKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) {
      return const Offset(0, _menuGap);
    }
    final screen = MediaQuery.sizeOf(context);
    final trigger = box.localToGlobal(Offset.zero) & box.size;
    final height = widget.items.length * _menuItemHeight(context) + 16 + 2;
    final roomBelow = screen.height - _menuEdge - (trigger.bottom + _menuGap);
    final flip =
        roomBelow < height && trigger.top - _menuGap - _menuEdge >= height;
    final top = flip
        ? trigger.top - _menuGap - height
        : trigger.bottom + _menuGap;
    final maxLeft = math.max(_menuEdge, screen.width - _menuEdge - _menuWidth);
    final left = (trigger.right - _menuWidth).clamp(_menuEdge, maxLeft);
    return Offset(left - trigger.left, top - trigger.top);
  }

  Widget _buildMenu(
    BuildContext context,
    Animation<double> animation,
    LayerLink link,
  ) {
    final colors = widget.colors;
    final reduce = MediaQuery.disableAnimationsOf(context);

    final panel = Material(
      color: Colors.transparent,
      child: Focus(
        canRequestFocus: false,
        onKeyEvent: _onPanelKey,
        child: Container(
          width: _menuWidth,
          padding: const EdgeInsets.all(8), // p-2
          decoration: BoxDecoration(
            color: colors.background,
            border: Border.all(color: colors.border),
            borderRadius: BorderRadius.circular(16), // rounded-2xl
            // Tailwind `shadow-xl`.
            boxShadow: const [
              BoxShadow(
                color: Color(0x1A000000),
                blurRadius: 20.78,
                spreadRadius: -5,
                offset: Offset(0, 20),
              ),
              BoxShadow(
                color: Color(0x1A000000),
                blurRadius: 7.79,
                spreadRadius: -6,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (index, item) in widget.items.indexed)
                _MenuItem(
                  focusNode: _itemNode(index),
                  item: item,
                  colors: colors,
                  onClose: () => _setOpen(false),
                ),
            ],
          ),
        ),
      ),
    );

    return CompositedTransformFollower(
      link: link,
      showWhenUnlinked: false,
      offset: _panelOffset(context),
      child: Align(
        alignment: Alignment.topLeft,
        widthFactor: 1,
        heightFactor: 1,
        child: SingleMotionBuilder(
          value: _open ? 1.0 : 0.0,
          from: 0,
          motion: motionFor(
            context,
            beuiSpringPanel,
            isMovement: true,
            reducedFallback: const CurvedMotion(
              Duration(milliseconds: 120),
              beuiEaseOut,
            ),
          ),
          builder: (context, t, child) {
            final clamped = t.clamp(0.0, 1.0);
            // Opacity rides the overlay's own enter/exit clock so close always
            // completes; the spring drives the scale + slide.
            return FadeTransition(
              opacity: animation,
              child: reduce
                  ? child
                  : Transform.translate(
                      offset: Offset(0, -4 * (1 - t)),
                      child: Transform.scale(
                        scale: 0.96 + 0.04 * clamped,
                        alignment: Alignment.center,
                        child: child,
                      ),
                    ),
            );
          },
          child: panel,
        ),
      ),
    );
  }
}

class _MenuItem extends StatefulWidget {
  const _MenuItem({
    required this.focusNode,
    required this.item,
    required this.colors,
    required this.onClose,
  });

  final _TableMenuEntry item;
  final BeuiColors colors;
  final VoidCallback onClose;
  final FocusNode focusNode;

  @override
  State<_MenuItem> createState() => _MenuItemState();
}

class _MenuItemState extends State<_MenuItem> {
  bool _hovered = false;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    BeuiInputModality.attach();
  }

  @override
  void dispose() {
    BeuiInputModality.detach();
    super.dispose();
  }

  void _select() {
    widget.onClose();
    widget.item.onSelect();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final focusVisible = _focused && BeuiInputModality.keyboard.value;
    final colors = widget.colors;
    final fg = item.destructive ? colors.destructive : colors.foreground;
    final hoverBg = item.destructive
        ? colors.destructive.withValues(alpha: 0.1)
        : colors.muted;

    return Semantics(
      button: true,
      child: FocusableActionDetector(
        focusNode: widget.focusNode,
        onFocusChange: (focused) => setState(() => _focused = focused),
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _select();
              return null;
            },
          ),
        },
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _select,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: _hovered || focusVisible ? hoverBg : Colors.transparent,
                borderRadius: BorderRadius.circular(999), // rounded-full
              ),
              child: Row(
                children: [
                  Icon(item.icon, size: 16, color: fg),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      item.label,
                      style: TextStyle(
                        fontSize: 14,
                        height: 20 / 14,
                        color: fg,
                      ),
                    ),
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
