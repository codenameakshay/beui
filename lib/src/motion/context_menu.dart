import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../overlay/beui_overlay.dart';
import '../theme/beui_colors.dart';
import '../tokens/icons.dart';
import '../locale/beui_locale.dart';
import '../tokens/motion.dart';
import '../tokens/shadows.dart';
import '_engine.dart';
import 'menu/_menu_highlight.dart';
import 'menu/_menu_navigation.dart';

// ---------------------------------------------------------------------------
// Tokens — mirror source constants
// ---------------------------------------------------------------------------

const double _viewportPadding = 8;
const Duration _longPressDelay = Duration(milliseconds: 520);
const double _longPressTolerance = 10;
const Duration _morphDuration = Duration(milliseconds: 300);
const Duration _reduceMorphDuration = Duration(milliseconds: 100);
const double _minWidth = 224; // source min-w-56
// Source `rounded-2xl p-2`: the panel's radius and padding, so its rows sit at
// 8px (16 − 8, concentric).
const double _panelRadius = 16;
const double _panelPadding = 8;

/// English defaults. Override per instance with `labels`, or app-wide with a
/// `BeuiLocaleProvider`.
const Map<String, String> beuiContextMenuMessages = {'label': 'Context menu'};

/// Visual tone for a selectable context-menu row.
enum BeuiContextMenuTone {
  /// Default foreground.
  standard,

  /// Destructive / danger action (source `tone="destructive"`).
  destructive,
}

/// Kind of a [BeuiContextMenuItem] row.
enum BeuiContextMenuItemKind {
  /// Ordinary action row (`menuitem`).
  action,

  /// Toggleable checkbox row (`menuitemcheckbox`).
  checkbox,

  /// Exclusive radio choice (`menuitemradio`).
  radio,

  /// Non-interactive section label.
  label,

  /// Horizontal rule between groups.
  separator,
}

/// One row in a [BeuiContextMenu] — action, checkbox, radio, label, or separator.
///
/// The Flutter analog of the source's `<ContextMenuItem>` /
/// `<ContextMenuCheckboxItem>` / `<ContextMenuRadioItem>` /
/// `<ContextMenuLabel>` / `<ContextMenuSeparator>` compound primitives,
/// collapsed into a data model so the consumer builds a simple `items` list
/// rather than nested widgets.
@immutable
class BeuiContextMenuItem {
  const BeuiContextMenuItem._({
    required this.kind,
    this.id,
    this.label = '',
    this.icon,
    this.shortcut,
    this.onSelect,
    this.enabled = true,
    this.closeOnSelect = true,
    this.tone = BeuiContextMenuTone.standard,
    this.checked = false,
    this.onCheckedChange,
    this.inset = false,
  });

  /// A selectable action row.
  const BeuiContextMenuItem({
    required String label,
    VoidCallback? onSelect,
    IconData? icon,
    String? shortcut,
    bool enabled = true,
    bool closeOnSelect = true,
    BeuiContextMenuTone tone = BeuiContextMenuTone.standard,
    String? id,
  }) : this._(
         kind: BeuiContextMenuItemKind.action,
         id: id,
         label: label,
         icon: icon,
         shortcut: shortcut,
         onSelect: onSelect,
         enabled: enabled,
         closeOnSelect: closeOnSelect,
         tone: tone,
       );

  /// A checkbox choice. [checked] is controlled by the consumer;
  /// [onCheckedChange] receives the toggled value. Defaults to not closing
  /// the menu (source checkbox items typically keep the menu open).
  const BeuiContextMenuItem.checkbox({
    required String label,
    required bool checked,
    ValueChanged<bool>? onCheckedChange,
    IconData? icon,
    String? shortcut,
    bool enabled = true,
    bool closeOnSelect = false,
    BeuiContextMenuTone tone = BeuiContextMenuTone.standard,
    String? id,
  }) : this._(
         kind: BeuiContextMenuItemKind.checkbox,
         id: id,
         label: label,
         icon: icon,
         shortcut: shortcut,
         enabled: enabled,
         closeOnSelect: closeOnSelect,
         tone: tone,
         checked: checked,
         onCheckedChange: onCheckedChange,
       );

  /// A radio choice. [checked] is controlled by the consumer; call
  /// [onSelect] (or own state) to mark this option selected.
  const BeuiContextMenuItem.radio({
    required String label,
    required bool checked,
    VoidCallback? onSelect,
    IconData? icon,
    String? shortcut,
    bool enabled = true,
    bool closeOnSelect = true,
    BeuiContextMenuTone tone = BeuiContextMenuTone.standard,
    String? id,
  }) : this._(
         kind: BeuiContextMenuItemKind.radio,
         id: id,
         label: label,
         icon: icon,
         shortcut: shortcut,
         onSelect: onSelect,
         enabled: enabled,
         closeOnSelect: closeOnSelect,
         tone: tone,
         checked: checked,
       );

  /// A non-interactive uppercase section label.
  const BeuiContextMenuItem.label(
    String label, {
    bool inset = false,
    String? id,
  }) : this._(
         kind: BeuiContextMenuItemKind.label,
         id: id,
         label: label,
         inset: inset,
         closeOnSelect: false,
       );

  /// A horizontal separator.
  const BeuiContextMenuItem.separator({String? id})
    : this._(
        kind: BeuiContextMenuItemKind.separator,
        id: id,
        closeOnSelect: false,
      );

  /// Row kind.
  final BeuiContextMenuItemKind kind;

  /// Optional stable identity (for tests / keys).
  final String? id;

  /// Visible label / typeahead haystack. Empty for separators.
  final String label;

  /// Optional leading glyph (framework-native [IconData]).
  final IconData? icon;

  /// Trailing keyboard hint (e.g. `⌘D`).
  final String? shortcut;

  /// Invoked for action / radio rows when chosen.
  final VoidCallback? onSelect;

  /// Whether the row can be chosen.
  final bool enabled;

  /// Close the menu after selecting (source `closeOnSelect`, default true;
  /// checkbox factory defaults to false).
  final bool closeOnSelect;

  /// Visual tone (destructive paints in the destructive color).
  final BeuiContextMenuTone tone;

  /// Checkbox / radio checked state (controlled).
  final bool checked;

  /// Checkbox toggle callback.
  final ValueChanged<bool>? onCheckedChange;

  /// Indent label text (source `inset`).
  final bool inset;

  /// Whether this row participates in keyboard focus / selection.
  bool get isSelectable =>
      (kind == BeuiContextMenuItemKind.action ||
          kind == BeuiContextMenuItemKind.checkbox ||
          kind == BeuiContextMenuItemKind.radio) &&
      enabled;
}

/// How the menu was opened — gates the clip-morph entrance (keyboard opens
/// instantly, matching the source).
enum BeuiContextMenuModality {
  /// Right-click / secondary pointer.
  pointer,

  /// Shift+F10 / ContextMenu key.
  keyboard,

  /// Touch long-press.
  touch,
}

/// A pointer-origin context menu — the Flutter port of beUI's `context-menu`.
///
/// Wrap any [child] trigger area. **Secondary-click**, **long-press** (520ms,
/// 10px move cancel), or **Shift+F10** / ContextMenu key opens a floating panel
/// at the pointer (or trigger centre for keyboard) with a **pointer-origin
/// scale morph** + opacity fade (`EASE_OUT` 300ms — see note below). A
/// shared-layout style **gliding highlight** tracks the active row on
/// [beuiSpringLayout].
///
/// Items are a flat [items] list of [BeuiContextMenuItem] (action / checkbox /
/// radio / label / separator). Keyboard: ↑/↓, Home/End, Enter, Esc; multi-char
/// typeahead jumps to the first matching enabled label (500ms buffer).
///
/// Built on [BeuiOverlay] (transparent barrier, Esc / tap-outside dismiss, root
/// overlay, focus trap). Controlled (`open` + `onOpenChange`) or uncontrolled.
/// Reduced motion drops the scale morph and highlight glide, keeping a brief
/// opacity fade.
///
/// **Scope notes:**
/// - Entrance approximates the source's `clip-path: inset(...)` morph with a
///   scale-from-origin transform — Flutter's [ClipPath] also clips hit-tests,
///   which would leave rows untappable during the open animation.
/// - Nested submenus are not ported (the source has none either).
class BeuiContextMenu extends StatefulWidget {
  /// Creates a context menu around [child] with [items].
  const BeuiContextMenu({
    required this.child,
    required this.items,
    this.open,
    this.defaultOpen = false,
    this.onOpenChange,
    this.enabled = true,
    this.semanticLabel,
    this.labels,
    this.minWidth = _minWidth,
    super.key,
  });

  /// The trigger / hit target. Right-click, long-press, or keyboard open it.
  final Widget child;

  /// Menu rows.
  final List<BeuiContextMenuItem> items;

  /// Controlled open state; null for uncontrolled with [defaultOpen].
  final bool? open;

  /// Uncontrolled initial open state.
  final bool defaultOpen;

  /// Fires when the menu wants to open/close.
  final ValueChanged<bool>? onOpenChange;

  /// When false, pointer / keyboard open is ignored.
  final bool enabled;

  /// Accessibility label for the menu panel (source `ariaLabel`). Defaults to
  /// the translated "Context menu".
  final String? semanticLabel;

  /// Overrides any built-in string, such as the default panel label.
  final BeuiMessages? labels;

  /// Minimum panel width (source `min-w-56` = 224).
  final double minWidth;

  @override
  State<BeuiContextMenu> createState() => _BeuiContextMenuState();
}

class _BeuiContextMenuState extends State<BeuiContextMenu> {
  late bool _internalOpen = widget.defaultOpen;
  Offset _point = Offset.zero;
  BeuiContextMenuModality _modality = BeuiContextMenuModality.pointer;
  int _activeIndex = -1;
  Rect? _pillRect;
  Size _panelSize = Size.zero;
  Offset _position = Offset.zero;
  Offset _origin = const Offset(12, 12);
  bool _morphReady = false;
  // Whether the highlight glides to the row (pointer) or jumps (keyboard).
  bool _glide = true;
  // Set by Escape and Tab: the menu leaves at once, as the keyboard asked.
  bool _closeNow = false;
  final FocusNode _triggerFocus = FocusNode(
    debugLabel: 'BeuiContextMenu trigger',
  );

  final GlobalKey _triggerKey = GlobalKey();
  final GlobalKey _panelKey = GlobalKey();
  final GlobalKey _listKey = GlobalKey();
  final Map<int, GlobalKey> _rowKeys = {};
  final FocusNode _menuFocus = FocusNode(debugLabel: 'BeuiContextMenu');

  /// Where a finger went down, until it moves too far for a long press.
  Offset? _longPressOrigin;
  final _navigator = BeuiMenuNavigator();

  bool get _open => widget.open ?? _internalOpen;

  List<int> get _selectableIndices {
    final out = <int>[];
    for (var i = 0; i < widget.items.length; i++) {
      if (widget.items[i].isSelectable) out.add(i);
    }
    return out;
  }

  @override
  void dispose() {
    _navigator.dispose();
    _menuFocus.dispose();
    _triggerFocus.dispose();
    super.dispose();
  }

  void _setOpen(bool next) {
    if (next == _open) return;
    if (widget.open == null) {
      setState(() => _internalOpen = next);
    } else {
      setState(() {}); // re-render pending controlled echo
    }
    widget.onOpenChange?.call(next);
    if (!next) {
      _activeIndex = -1;
      _pillRect = null;
      _morphReady = false;
      _navigator.reset();
    }
  }

  void _openAt(Offset globalPoint, BeuiContextMenuModality modality) {
    if (!widget.enabled) return;
    setState(() {
      _point = globalPoint;
      _modality = modality;
      _activeIndex = -1;
      _pillRect = null;
      _panelSize = Size.zero;
      _morphReady = false;
      _closeNow = false;
      _glide = true;
      _position = globalPoint;
      _origin = const Offset(12, 12);
    });
    _setOpen(true);
  }

  void _onPointerDown(PointerDownEvent event) =>
      _longPressOrigin = event.position;

  void _onPointerMove(PointerMoveEvent event) {
    final origin = _longPressOrigin;
    if (origin != null &&
        (event.position - origin).distance > _longPressTolerance) {
      _longPressOrigin = null;
    }
  }

  /// Opens where the finger rests. A screen reader's long press has no place,
  /// so it opens where the keyboard would.
  void _onLongPress() {
    final origin = _longPressOrigin;
    if (origin != null) _openAt(origin, BeuiContextMenuModality.touch);
  }

  void _openFromKeyboard() {
    if (!widget.enabled) return;
    final box = _triggerKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final topLeft = box.localToGlobal(Offset.zero);
    final size = box.size;
    final point = Offset(
      topLeft.dx + math.min(24, size.width / 2),
      topLeft.dy + size.height / 2,
    );
    _openAt(point, BeuiContextMenuModality.keyboard);
  }

  void _recomputePlacement(Size size) {
    final media = MediaQuery.sizeOf(context);
    // Prefer not to go above 0 when the menu is taller than remaining space.
    final clampedLeft = _point.dx
        .clamp(
          _viewportPadding,
          math.max(
            _viewportPadding,
            media.width - size.width - _viewportPadding,
          ),
        )
        .toDouble();
    final clampedTop = _point.dy
        .clamp(
          _viewportPadding,
          math.max(
            _viewportPadding,
            media.height - size.height - _viewportPadding,
          ),
        )
        .toDouble();

    final origin = Offset(
      (_point.dx - clampedLeft)
          .clamp(12.0, math.max(12.0, size.width - 12))
          .toDouble(),
      (_point.dy - clampedTop)
          .clamp(12.0, math.max(12.0, size.height - 12))
          .toDouble(),
    );

    final sizeChanged = size != _panelSize;
    final posChanged =
        clampedLeft != _position.dx || clampedTop != _position.dy;
    final originChanged = origin != _origin;
    if (!sizeChanged && !posChanged && !originChanged) return;

    setState(() {
      _panelSize = size;
      _position = Offset(clampedLeft, clampedTop);
      _origin = origin;
    });
  }

  void _scheduleMorphReady() {
    if (_morphReady) return;
    final reduce = MediaQuery.disableAnimationsOf(context);
    if (reduce || _modality == BeuiContextMenuModality.keyboard) {
      setState(() => _morphReady = true);
      return;
    }
    // Two frames so the collapsed clip paints before expanding (source RAF×2).
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_open) return;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_open) return;
        setState(() => _morphReady = true);
      });
    });
  }

  static const _maxMeasureAttempts = 10;

  void _scheduleMeasureAndFocus([int attempt = 0]) {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_open) return;
      final box = _panelKey.currentContext?.findRenderObject() as RenderBox?;
      if (box != null && box.hasSize) {
        _recomputePlacement(box.size);
        _scheduleMorphReady();
      } else if (!_morphReady && attempt < _maxMeasureAttempts) {
        // Portal may not have mounted yet (OverlayPortal show is also
        // post-frame) — try again next frame until we have a size.
        _scheduleMeasureAndFocus(attempt + 1);
      }
      // Focus first enabled item after open.
      final selectable = _selectableIndices;
      if (selectable.isNotEmpty && _activeIndex < 0) {
        setState(() => _activeIndex = selectable.first);
        _schedulePillMeasure();
      }
      if (!_menuFocus.hasFocus) {
        _menuFocus.requestFocus();
      }
    });
  }

  void _schedulePillMeasure() {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_open) return;
      if (_activeIndex < 0 || _activeIndex >= widget.items.length) {
        if (_pillRect != null) setState(() => _pillRect = null);
        return;
      }
      final rowBox =
          _rowKeys[_activeIndex]?.currentContext?.findRenderObject()
              as RenderBox?;
      final listBox = _listKey.currentContext?.findRenderObject() as RenderBox?;
      if (rowBox == null || listBox == null || !rowBox.attached) return;
      // The row box includes its side padding; the highlight covers the row
      // itself, which sits inside the panel's p-2.
      final box =
          rowBox.localToGlobal(Offset.zero, ancestor: listBox) & rowBox.size;
      final rect = Rect.fromLTRB(
        box.left + _panelPadding,
        box.top,
        box.right - _panelPadding,
        box.bottom,
      );
      if (rect != _pillRect) setState(() => _pillRect = rect);
    });
  }

  void _setActive(int index, {bool glide = true}) {
    if (index == _activeIndex && glide == _glide) return;
    if (index >= 0 && !widget.items[index].isSelectable) return;
    setState(() {
      _activeIndex = index;
      _glide = glide;
    });
    _schedulePillMeasure();
  }

  void _selectIndex(int index) {
    if (index < 0 || index >= widget.items.length) return;
    final item = widget.items[index];
    if (!item.isSelectable) return;
    if (item.kind == BeuiContextMenuItemKind.checkbox) {
      item.onCheckedChange?.call(!item.checked);
    } else {
      item.onSelect?.call();
    }
    if (item.closeOnSelect) _setOpen(false);
  }

  /// Escape and Tab close at once, and focus goes back to the trigger.
  void _closeFromKey() {
    _closeNow = true;
    _setOpen(false);
    _triggerFocus.requestFocus();
  }

  /// Rows the keyboard can stop on, one flag per item, in item order.
  List<bool> get _enabledFlags => [
    for (final item in widget.items) item.isSelectable,
  ];

  /// Keyboard moves go through the shared navigator, so every menu moves the
  /// same way. They jump: a spring trails behind fast arrowing.
  void _moveTo(int? index) {
    if (index == null) return;
    _setActive(index, glide: false);
    beuiMenuReveal(_rowKeys[index]?.currentContext);
  }

  KeyEventResult _onMenuKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final enabled = _enabledFlags;
    if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowUp) {
      _moveTo(
        _navigator.arrow(
          current: _activeIndex,
          enabled: enabled,
          forward: key == LogicalKeyboardKey.arrowDown,
        ),
      );
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.home || key == LogicalKeyboardKey.end) {
      _moveTo(
        _navigator.edge(
          enabled: enabled,
          first: key == LogicalKeyboardKey.home,
        ),
      );
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      if (_activeIndex >= 0) _selectIndex(_activeIndex);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape || key == LogicalKeyboardKey.tab) {
      _closeFromKey();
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
      // A space with nothing typed yet presses the active row.
      if (_navigator.presses(ch) && _activeIndex >= 0) {
        _selectIndex(_activeIndex);
        return KeyEventResult.handled;
      }
      _moveTo(
        _navigator.typeahead(
          ch,
          current: _activeIndex,
          texts: [for (final item in widget.items) item.label],
          enabled: enabled,
        ),
      );
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    if (_open) _scheduleMeasureAndFocus();

    final trigger = Semantics(
      onLongPress: widget.enabled ? _openFromKeyboard : null,
      child: Listener(
        onPointerDown: _onPointerDown,
        onPointerMove: _onPointerMove,
        child: RawGestureDetector(
          behavior: HitTestBehavior.translucent,
          excludeFromSemantics: true,
          gestures: {
            if (widget.enabled)
              // Competes with the child's own gestures, so a press that opens
              // the menu does not also tap what is under it.
              LongPressGestureRecognizer:
                  GestureRecognizerFactoryWithHandlers<
                    LongPressGestureRecognizer
                  >(
                    () => LongPressGestureRecognizer(
                      duration: _longPressDelay,
                      supportedDevices: const {
                        PointerDeviceKind.touch,
                        PointerDeviceKind.stylus,
                      },
                    ),
                    (recognizer) => recognizer.onLongPress = _onLongPress,
                  ),
            TapGestureRecognizer:
                GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
                  TapGestureRecognizer.new,
                  (recognizer) => recognizer.onSecondaryTapDown = (details) =>
                      _openAt(
                        details.globalPosition,
                        BeuiContextMenuModality.pointer,
                      ),
                ),
          },
          child: KeyedSubtree(key: _triggerKey, child: widget.child),
        ),
      ),
    );

    final focusedTrigger = FocusableActionDetector(
      enabled: widget.enabled,
      focusNode: _triggerFocus,
      // The child says what it is. From here it would be a nameless stop.
      includeFocusSemantics: false,
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.f10, shift: true):
            _OpenContextMenuIntent(),
        SingleActivator(LogicalKeyboardKey.contextMenu):
            _OpenContextMenuIntent(),
      },
      actions: {
        _OpenContextMenuIntent: CallbackAction<_OpenContextMenuIntent>(
          onInvoke: (_) {
            _openFromKeyboard();
            return null;
          },
        ),
      },
      child: trigger,
    );

    return BeuiOverlay(
      open: _open,
      onDismiss: () => _setOpen(false),
      barrier: true,
      barrierColor: const Color(0x00000000),
      barrierDismissible: true,
      trapFocus: true,
      enterDuration: _morphDuration,
      exitDuration: _closeNow
          ? Duration.zero
          : const Duration(milliseconds: 160),
      overlayBuilder: _buildPanel,
      child: focusedTrigger,
    );
  }

  Widget _buildPanel(
    BuildContext context,
    Animation<double> animation,
    LayerLink link,
  ) {
    // Overlay portal mounts asynchronously — keep measuring from the panel
    // build path so placement/morph aren't stuck waiting on the host rebuild.
    if (_open && (_panelSize == Size.zero || !_morphReady)) {
      _scheduleMeasureAndFocus();
    }

    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final visualOpen = _open && _morphReady;
    final instant = reduce || _modality == BeuiContextMenuModality.keyboard;

    final motion = instant
        ? CurvedMotion(
            reduce ? _reduceMorphDuration : Duration.zero,
            beuiEaseOut,
          )
        : const CurvedMotion(_morphDuration, beuiEaseOut);

    // Full-size layer (like command-palette / select) so the overlay Stack's
    // non-positioned child participates in hit-testing reliably; the panel
    // itself is Positioned at the pointer inside.
    //
    // Source opens with a clip-path inset morph from the pointer. Flutter's
    // ClipPath also clips hit-tests (rows untappable mid-entrance), so the
    // port uses a scale-from-origin + opacity fade for the same pointer-origin
    // read while keeping the full panel hittable.
    return FadeTransition(
      opacity: animation,
      child: Stack(
        children: [
          Positioned(
            left: _position.dx,
            top: _position.dy,
            child: SingleMotionBuilder(
              value: visualOpen ? 1.0 : 0.0,
              from: 0,
              motion: motion,
              builder: (context, t, child) {
                final progress = t.clamp(0.0, 1.0);
                if (instant || _panelSize == Size.zero) {
                  return child!;
                }
                final size = _panelSize;
                final ax = size.width == 0
                    ? 0.0
                    : (_origin.dx / size.width) * 2 - 1;
                final ay = size.height == 0
                    ? 0.0
                    : (_origin.dy / size.height) * 2 - 1;
                // Collapsed ≈ 16px origin sliver → scale from ~0.08 toward 1.
                final scale = lerpDouble(
                  0.08,
                  1.0,
                  beuiEaseOut.transform(progress),
                )!;
                return Transform.scale(
                  scale: scale,
                  alignment: Alignment(ax, ay),
                  child: child,
                );
              },
              child: _MenuPanel(
                key: _panelKey,
                listKey: _listKey,
                rowKeys: _rowKeys,
                items: widget.items,
                activeIndex: _activeIndex,
                glide: _glide,
                pillRect: _pillRect,
                colors: colors,
                reduce: reduce,
                minWidth: widget.minWidth,
                semanticLabel:
                    widget.semanticLabel ??
                    BeuiTranslator.of(
                      context,
                      'contextMenu',
                      beuiContextMenuMessages,
                      widget.labels,
                    )('label'),
                focusNode: _menuFocus,
                onKey: _onMenuKey,
                onHover: _setActive,
                onSelect: _selectIndex,
                onPillMeasure: _schedulePillMeasure,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OpenContextMenuIntent extends Intent {
  const _OpenContextMenuIntent();
}

class _MenuPanel extends StatelessWidget {
  const _MenuPanel({
    required this.listKey,
    required this.rowKeys,
    required this.items,
    required this.activeIndex,
    required this.glide,
    required this.pillRect,
    required this.colors,
    required this.reduce,
    required this.minWidth,
    required this.semanticLabel,
    required this.focusNode,
    required this.onKey,
    required this.onHover,
    required this.onSelect,
    required this.onPillMeasure,
    super.key,
  });

  final GlobalKey listKey;
  final Map<int, GlobalKey> rowKeys;
  final List<BeuiContextMenuItem> items;
  final int activeIndex;
  final bool glide;
  final Rect? pillRect;
  final BeuiColors colors;
  final bool reduce;
  final double minWidth;
  final String semanticLabel;
  final FocusNode focusNode;
  final KeyEventResult Function(FocusNode, KeyEvent) onKey;
  final ValueChanged<int> onHover;
  final ValueChanged<int> onSelect;
  final VoidCallback onPillMeasure;

  @override
  Widget build(BuildContext context) {
    onPillMeasure();

    // At least `min-w-56`, and as wide as the longest row needs up to the
    // screen's edges, where a label is cut short.
    final screen = MediaQuery.sizeOf(context);
    final panel = Material(
      color: Colors.transparent,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: minWidth,
          maxWidth: math.max(minWidth, screen.width - 2 * _viewportPadding),
          maxHeight: math.max(0, screen.height - 2 * _viewportPadding),
        ),
        child: Container(
          // p-2 on the sides rows carry themselves, so only the top and bottom
          // are padded here.
          padding: const EdgeInsets.symmetric(vertical: _panelPadding),
          decoration: BoxDecoration(
            // bg-background with the system's one floating shadow.
            color: colors.background,
            border: Border.all(color: colors.border),
            borderRadius: BorderRadius.circular(_panelRadius),
            boxShadow: beuiPanelShadow,
          ),
          // Scrolls when the screen has no room for every row.
          child: SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            child: IntrinsicWidth(
              child: Stack(
                key: listKey,
                children: [
                  // Glides after the pointer, jumps after a key (shared with the
                  // dropdown menu); reduced motion jumps too.
                  BeuiMenuHighlight(
                    key: const ValueKey('beui-context-menu-highlight'),
                    rect: pillRect,
                    glide: glide,
                    reduce: reduce,
                    destructive:
                        activeIndex >= 0 &&
                        activeIndex < items.length &&
                        items[activeIndex].tone ==
                            BeuiContextMenuTone.destructive,
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < items.length; i++)
                        _MenuRow(
                          key: rowKeys.putIfAbsent(i, GlobalKey.new),
                          item: items[i],
                          active: i == activeIndex,
                          colors: colors,
                          onHover: () => onHover(i),
                          onTap: () => onSelect(i),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    return Focus(
      focusNode: focusNode,
      onKeyEvent: onKey,
      // The active row carries focus for a screen reader.
      includeSemantics: false,
      child: Semantics(
        container: true,
        label: semanticLabel,
        explicitChildNodes: true,
        child: panel,
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.item,
    required this.active,
    required this.colors,
    required this.onHover,
    required this.onTap,
    super.key,
  });

  final BeuiContextMenuItem item;
  final bool active;
  final BeuiColors colors;
  final VoidCallback onHover;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    switch (item.kind) {
      case BeuiContextMenuItemKind.separator:
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Divider(height: 1, thickness: 1, color: colors.border),
        );
      case BeuiContextMenuItemKind.label:
        // Upstream ContextMenuLabel: px-3 pb-1 pt-1.5, text-[11px] font-medium,
        // uppercase, tracking-[0.12em], inside the panel's p-2.
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: _panelPadding),
          child: Padding(
            padding: EdgeInsetsDirectional.fromSTEB(
              item.inset ? 36 : 12,
              6,
              12,
              4,
            ),
            child: Text(
              item.label.toUpperCase(),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                letterSpacing: 1.32,
                color: colors.mutedForeground,
              ),
            ),
          ),
        );
      case BeuiContextMenuItemKind.action:
      case BeuiContextMenuItemKind.checkbox:
      case BeuiContextMenuItemKind.radio:
        // The rows carry the panel's side padding, so a separator above can
        // run edge to edge (upstream `-mx-2`).
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: _panelPadding),
          child: _SelectableRow(
            item: item,
            active: active,
            colors: colors,
            onHover: onHover,
            onTap: onTap,
          ),
        );
    }
  }
}

class _SelectableRow extends StatelessWidget {
  const _SelectableRow({
    required this.item,
    required this.active,
    required this.colors,
    required this.onHover,
    required this.onTap,
  });

  final BeuiContextMenuItem item;
  final bool active;
  final BeuiColors colors;
  final VoidCallback onHover;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final destructive = item.tone == BeuiContextMenuTone.destructive;
    final fg = destructive ? colors.destructive : colors.foreground;
    final enabled = item.enabled;

    // Only an icon leads a row. Checks and radio marks sit at the end of the
    // row, never before the label (source: "Selection marks ... sit at the end").
    Widget? leading;
    if (item.icon != null) {
      leading = Icon(item.icon, size: 16, color: fg);
    }

    // h-8 rows (32px) with px-3; the panel's p-2 supplies the outer 8px.
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 32),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          children: [
            if (leading != null) ...[leading, const SizedBox(width: 10)],
            Expanded(
              child: Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  height: 20 / 14,
                  color: fg,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ),
            if (item.shortcut != null) ...[
              const SizedBox(width: 16),
              ExcludeSemantics(
                child: Text(
                  item.shortcut!,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.4,
                    color: colors.mutedForeground,
                  ),
                ),
              ),
            ],
            if (item.kind == BeuiContextMenuItemKind.checkbox) ...[
              const SizedBox(width: 8),
              SizedBox(
                width: 16,
                height: 16,
                child: _CheckMark(checked: item.checked, color: fg),
              ),
            ],
            if (item.kind == BeuiContextMenuItemKind.radio) ...[
              const SizedBox(width: 8),
              SizedBox(
                width: 16,
                height: 16,
                child: Center(
                  child: AnimatedOpacity(
                    opacity: item.checked ? 1 : 0,
                    duration: const Duration(milliseconds: 150),
                    child: Icon(LucideIcons.check, size: 14, color: fg),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );

    return Semantics(
      button: true,
      enabled: enabled,
      focusable: enabled,
      focused: enabled ? active : null,
      inMutuallyExclusiveGroup: item.kind == BeuiContextMenuItemKind.radio
          ? true
          : null,
      checked:
          item.kind == BeuiContextMenuItemKind.checkbox ||
              item.kind == BeuiContextMenuItemKind.radio
          ? item.checked
          : null,
      // The row's own text names it.
      child: MouseRegion(
        onEnter: enabled ? (_) => onHover() : null,
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: enabled ? onTap : null,
          child: Opacity(opacity: enabled ? 1 : 0.4, child: row),
        ),
      ),
    );
  }
}

/// The checkbox row's tick — a Lucide check that pops in on [beuiSpringPanel]
/// (source `initial {opacity: 0, scale: 0.75} → animate {opacity: 1, scale: 1}`
/// under `AnimatePresence`) and shrinks back out when unchecked.
///
/// Under reduced motion it crossfades in place over 80ms (source's
/// `{ duration: 0.08 }` branch), with no scale.
class _CheckMark extends StatelessWidget {
  const _CheckMark({required this.checked, required this.color});

  final bool checked;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final mark = Icon(LucideIcons.check, size: 14, color: color);
    if (reduce) {
      return AnimatedOpacity(
        opacity: checked ? 1 : 0,
        duration: const Duration(milliseconds: 80),
        child: mark,
      );
    }
    return SingleMotionBuilder(
      value: checked ? 1.0 : 0.0,
      motion: beuiSpringPanel,
      builder: (context, t, child) => Opacity(
        opacity: t.clamp(0.0, 1.0),
        // 0.75 → 1 across the same channel.
        child: Transform.scale(scale: 0.75 + 0.25 * t, child: child),
      ),
      child: mark,
    );
  }
}
