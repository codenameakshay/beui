import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter, TileMode;

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:flutter/services.dart';

import '../overlay/beui_overlay.dart';
import '../sound/sound_provider.dart';
import '../sound/sounds.dart';
import '../theme/beui_colors.dart';
import '../tokens/icons.dart';
import '../tokens/motion.dart';
import '../tokens/shadows.dart';
import '_engine.dart'
    show
        CurvedMotion,
        SingleMotionBuilder,
        SingleMotionController,
        SpringMotion;
import '_focusable_detector.dart';
import '_screen_insets.dart';
import 'menu/_menu_highlight.dart';

/// One selectable option in a [BeuiSelect] / [BeuiMorphSelect].
///
/// The Flutter analog of the source's `<SelectItem value="…">Label</SelectItem>`
/// — [value] is committed through `onChanged`; [label] supplies stable text for
/// semantics and typeahead, and is the fallback display when [labelWidget] is
/// absent.
@immutable
class BeuiSelectOption {
  /// Creates an option carrying [value] and shown as [label].
  const BeuiSelectOption({
    required this.value,
    required this.label,
    this.labelWidget,
    this.icon,
    this.enabled = true,
  });

  /// The value committed when this option is chosen.
  final String value;

  /// The stable text used by semantics, typeahead and fallback display.
  final String label;

  /// Optional display-only option content. [label] remains the stable textual
  /// label used by accessibility and keyboard typeahead.
  final Widget? labelWidget;

  /// Optional leading glyph, rendered at 16px before [label] in the list and
  /// standard trigger, and at 14px in the compact trigger's 16px slot.
  /// Framework-native, so any widget works — an [Icon], an avatar, a vendor
  /// mark.
  ///
  /// Options without an icon reserve no space, so a list where only some
  /// options carry one stays left-aligned on the label rather than indenting
  /// everything.
  final Widget? icon;

  /// Whether the option can be chosen. Disabled options are dimmed and skipped
  /// by keyboard navigation.
  final bool enabled;
}

// ---------------------------------------------------------------------------
// Default Select motion — source UNFOLD_SPRING and UNFOLD_EXIT.
// ---------------------------------------------------------------------------

/// Framer Motion 12.43.0 `motion-dom/dist/es/animation/generators/spring.mjs`
/// resolves `visualDuration` as `root = 2π/(visualDuration*1.2)`,
/// `stiffness = root² * mass`, `damping = 2*clamp(0.05,1,1-bounce)*sqrt(mass*stiffness)`.
/// For source `{visualDuration: .2, bounce: .12}`, mass=1 yields 685.389 / 46.076.
/// `visualDuration` is perceptual, not an exact duration: don't use the old
/// `2π/duration` approximation.
const _unfoldSpring = SpringMotion(
  SpringDescription(mass: 1, stiffness: 685.389, damping: 46.076),
);

/// Source `UNFOLD_EXIT = {duration: .15, ease: EASE_OUT}`.
const _unfoldExit = CurvedMotion(Duration(milliseconds: 150), beuiEaseOut);

const _rowsEnter = CurvedMotion(Duration(milliseconds: 120), beuiEaseOut);
const _rowsExit = CurvedMotion(Duration(milliseconds: 80), beuiEaseOut);

/// Source `MORPH_CLOSE = {type: "spring", duration: 0.35, bounce: 0}`: the fold
/// back into the trigger. motion's `findSpring` solves that pair to ω = 26.381
/// with ζ = 1.
const _morphCloseSpring = SpringMotion(
  SpringDescription(mass: 1, stiffness: 695.967, damping: 52.762),
);

const double _gap = 8; // source GAP / panel pull-away
const double _viewportPadding = 8; // source VIEWPORT_PADDING
const double _lip = 8; // source LIP / initial near-edge reveal

/// The pill trigger: half its h-10 (40px) height. Source `TRIGGER_RADIUS`.
const double _triggerRadius = 20;

/// The compact trigger is h-8, so its pill radius is 16.
const double _compactTriggerRadius = 16;

/// Floating panels: source `rounded-2xl` (16px) with `p-2`, so rows are 8px.
const double _panelRadius = 16;

/// Option rows: `h-8` (32) with `px-3 py-1.5`.
const double _rowMinHeight = 32;

/// The field height of the standard trigger (source `h-10`).
const double _fieldHeight = 40;

const int _staggerMs = 35; // source staggerChildren 0.035
const int _itemDurMs = 300;

enum _Placement { bottom, top }

@immutable
class _PanelPlacement {
  const _PanelPlacement({
    this.side = _Placement.bottom,
    this.room = double.infinity,
    this.offsetX = 0,
    this.maxWidth = double.infinity,
  });

  final _Placement side;
  final double room;
  final double offsetX;
  final double maxWidth;

  @override
  bool operator ==(Object other) =>
      other is _PanelPlacement &&
      other.side == side &&
      other.room == room &&
      other.offsetX == offsetX &&
      other.maxWidth == maxWidth;

  @override
  int get hashCode => Object.hash(side, room, offsetX, maxWidth);
}

class _OpenSelectIntent extends Intent {
  const _OpenSelectIntent();
}

// ===========================================================================
// BeuiSelect — the default (unfold) dropdown.
// ===========================================================================

/// The trigger style of a [BeuiSelect].
enum BeuiSelectVariant {
  /// The bordered pill trigger: 40px tall, 14px label, 16px horizontal padding,
  /// full width.
  standard,

  /// A borderless trigger sized to its label up to 208px: 32px tall (growing
  /// only for large text scales), 12px muted label, 8px horizontal padding, a
  /// muted fill on hover, and a 208px panel. The source's prompt-input model
  /// picker (`h-8 px-2 py-0 text-xs border-0`).
  compact,
}

/// A dropdown select whose panel unfolds out of the trigger — the Flutter port
/// of beUI's `select` (the unfold variant), built on [BeuiOverlay] and anchored
/// to the trigger with a [LayerLink] + [CompositedTransformFollower], the same
/// overlay pattern as [BeuiTooltip].
///
/// **Open choreography**: one source-derived unfold progress controls the
/// full-size panel's near-edge clip, its 8px pull-away gap and corners, and the
/// chevron. Rows reveal together from y=-4 in 120ms; they fade out in 80ms on
/// close, without blur or stagger. The trigger remains laid out at full size;
/// only paint/transform properties animate. The panel flips above the trigger
/// when there isn't room below.
///
/// **Keyboard** opens, moves and closes without motion; the pointer keeps it.
/// The highlight glides after the pointer and jumps after a key.
///
/// **Controlled or uncontrolled**: pass [value] + [onChanged] to control it, or
/// omit [value] and seed [defaultValue] for internal state. **Keyboard**: Enter
/// / Space / ArrowDown open it; Up/Down move the highlight; Enter commits; Esc
/// closes. Reduced motion keeps static panel geometry with a short opacity
/// fade and no row transform.
class BeuiSelect extends StatefulWidget {
  /// Creates a select over [options].
  const BeuiSelect({
    required this.options,
    this.value,
    this.defaultValue,
    this.onChanged,
    this.open,
    this.defaultOpen = false,
    this.onOpenChange,
    this.placeholder = 'Select',
    this.enabled = true,
    this.variant = BeuiSelectVariant.standard,
    this.sound = false,
    this.leadingLabel,
    this.semanticLabel,
    super.key,
  });

  /// The options to choose from.
  final List<BeuiSelectOption> options;

  /// Controlled selected value. When null the select owns its state.
  final String? value;

  /// Uncontrolled initial value (used only when [value] is null).
  final String? defaultValue;

  /// Called with the chosen option's value.
  final ValueChanged<String>? onChanged;

  /// Controlled panel visibility. When null, [BeuiSelect] owns open state.
  final bool? open;

  /// Initial visibility for an uncontrolled select.
  final bool defaultOpen;

  /// Called whenever an interaction requests a visibility change.
  final ValueChanged<bool>? onOpenChange;

  /// Shown in the trigger until a value is selected.
  final String placeholder;

  /// Whether the trigger is interactive.
  final bool enabled;

  /// The trigger style. Defaults to [BeuiSelectVariant.standard].
  final BeuiSelectVariant variant;

  /// Plays the open and close swishes, and a select sound on a pick. Off by
  /// default; a [BeuiSoundProvider] can mute it app-wide.
  final bool sound;

  /// A small muted label shown before the value inside the trigger, and spoken
  /// with it: "Auto 2×".
  final String? leadingLabel;

  /// What the select chooses, spoken before the value, for a trigger whose label
  /// sits outside it. Falls back to [leadingLabel].
  final String? semanticLabel;

  @override
  State<BeuiSelect> createState() => _BeuiSelectState();
}

/// The state shared by [BeuiSelect] and [BeuiMorphSelect]: the controlled /
/// uncontrolled value, the trigger + off-stage measurement plumbing, the
/// active-option index and its highlight, and the keyboard contract (Enter/Space/
/// ArrowDown to open, Up/Down to move, Enter to commit). Both variants open and
/// close their panel with different motion, so [_setOpen] stays abstract.
mixin _SelectStateMixin<W extends StatefulWidget> on State<W> {
  List<BeuiSelectOption> get _options;
  String? get _controlledValue;
  String? get _defaultValue;
  ValueChanged<String>? get _onChanged;
  bool get _sound;
  bool get _isOpenNow;
  void _setOpen(bool next, {bool quiet = false, bool instant = false});

  final GlobalKey _triggerKey = GlobalKey();
  final GlobalKey _measureKey = GlobalKey();
  final GlobalKey _stackKey = GlobalKey();
  final FocusNode _panelFocus = FocusNode(debugLabel: 'beui_select_panel');
  final Map<String, GlobalKey> _rowKeys = {};

  String? _internalValue;
  Size _triggerSize = Size.zero;
  double _panelHeight = 0;
  int _active = -1;
  String? _activeValue;

  /// Whether the highlight glides to the active row (pointer) or jumps (key).
  bool _glide = true;

  /// The active row's rect in the panel's own Stack, or null before layout.
  Rect? _highlight;

  /// Whether the latest open or close skipped its animation (keyboard).
  bool _instant = false;

  /// Whether the latest pick came from the keyboard, so the label swaps at once.
  bool _pickInstant = false;

  String? get _value => _controlledValue ?? _internalValue;

  /// Bounded width for the panel (and its off-stage measurement); falls back to
  /// a sensible default until the trigger has been measured.
  double get _panelWidth => _triggerSize.width > 0 ? _triggerSize.width : 240;

  GlobalKey _rowKey(String value) =>
      _rowKeys.putIfAbsent(value, () => GlobalKey());

  @override
  void initState() {
    super.initState();
    _internalValue = _defaultValue;
  }

  @override
  void dispose() {
    _panelFocus.dispose();
    super.dispose();
  }

  int _selectedIndex() => _options.indexWhere((o) => o.value == _value);
  int _firstEnabled() => _options.indexWhere((o) => o.enabled);

  /// The selected option's leading glyph, or null when nothing is selected.
  Widget? get _selectedIcon {
    final i = _selectedIndex();
    return i >= 0 ? _options[i].icon : null;
  }

  void _measure() {
    final t = _triggerKey.currentContext?.findRenderObject() as RenderBox?;
    if (t != null && t.hasSize && t.size != _triggerSize) {
      setState(() => _triggerSize = t.size);
    }
    final p = _measureKey.currentContext?.findRenderObject() as RenderBox?;
    if (p != null && p.hasSize && p.size.height != _panelHeight) {
      setState(() => _panelHeight = p.size.height);
    }
  }

  /// Makes [i] the active option. A pointer glides the highlight; a key jumps it.
  void _setActiveIndex(int i, {required bool glide}) {
    if (i < 0 || i >= _options.length || !_options[i].enabled) return;
    setState(() {
      _active = i;
      _activeValue = _options[i].value;
      _glide = glide;
    });
    _updateHighlight();
  }

  /// Measures the active row once this frame has laid it out. A panel that has
  /// only just mounted may not have its rows yet, so it retries a few frames.
  void _updateHighlight([int attempt = 0]) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final key = _active >= 0 && _active < _options.length
          ? _rowKeys[_options[_active].value]
          : null;
      final next = key == null ? null : beuiMenuRowRect(key, _stackKey);
      if (next == null && _active >= 0 && attempt < 3) {
        _updateHighlight(attempt + 1);
        return;
      }
      if (next != _highlight) setState(() => _highlight = next);
    });
  }

  void _onSelectCommit({required bool keyboard}) {}

  /// Commits option [index]. A pick by the keyboard closes at once.
  void _select(int index, {bool keyboard = false}) {
    if (index < 0 || index >= _options.length) return;
    final opt = _options[index];
    if (!opt.enabled || !_isOpenNow) return;
    _pickInstant = keyboard;
    if (_controlledValue == null) setState(() => _internalValue = opt.value);
    _onChanged?.call(opt.value);
    beuiPlaySound(context, BeuiSounds.select, enabled: _sound);
    _onSelectCommit(keyboard: keyboard);
    // The pick already made its sound, so the close is quiet.
    _setOpen(false, quiet: true, instant: keyboard);
  }

  /// Scrolls a long list to the active row.
  void _revealActive() {
    if (_active < 0 || _active >= _options.length) return;
    beuiMenuReveal(_rowKeys[_options[_active].value]?.currentContext);
  }

  void _moveActive(int delta) {
    final n = _options.length;
    if (n == 0) return;
    var i = _active;
    for (var step = 0; step < n; step++) {
      i = (i + delta) % n;
      if (i < 0) i += n;
      if (_options[i].enabled) {
        _setActiveIndex(i, glide: false);
        _revealActive();
        return;
      }
    }
  }

  KeyEventResult _onTriggerKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final k = event.logicalKey;
    if (k == LogicalKeyboardKey.enter ||
        k == LogicalKeyboardKey.numpadEnter ||
        k == LogicalKeyboardKey.space ||
        k == LogicalKeyboardKey.arrowDown) {
      _setOpen(true, instant: true);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  KeyEventResult _onPanelKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final k = event.logicalKey;
    if (k == LogicalKeyboardKey.arrowDown) {
      _moveActive(1);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowUp) {
      _moveActive(-1);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter) {
      _select(_active, keyboard: true);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }
}

class _BeuiSelectState extends State<BeuiSelect>
    with TickerProviderStateMixin, _SelectStateMixin<BeuiSelect> {
  bool _open = false;
  _PanelPlacement _placed = const _PanelPlacement();
  double _keyboard = 0;
  double _safeBottom = 0;
  Object? _lastMetrics;
  final List<ScrollPosition> _scrollPositions = [];
  bool _repositionScheduled = false;
  bool _scrollListenersAttached = false;
  bool _pendingFocusRestore = false;
  bool _triggerHovered = false; // source hover:border-(--color-border-strong)
  bool _triggerFocused =
      false; // source focus-visible:ring-2 ring-foreground/20
  late final SingleMotionController _unfold;
  late final SingleMotionController _rows;
  late final Listenable _motion;
  final FocusNode _triggerFocus = FocusNode(debugLabel: 'beui_select_trigger');
  final Map<String, FocusNode> _rowFocusNodes = {};
  String? _spacePressedValue;
  String _typedPrefix = '';
  DateTime? _typedAt;
  Timer? _typeaheadReset;
  bool? _lastReduce;

  bool get _isOpen => widget.open ?? _open;

  @override
  bool get _isOpenNow => _isOpen;
  @override
  bool get _sound => widget.sound;
  @override
  List<BeuiSelectOption> get _options => widget.options;
  @override
  String? get _controlledValue => widget.value;
  @override
  String? get _defaultValue => widget.defaultValue;
  @override
  ValueChanged<String>? get _onChanged => widget.onChanged;

  @override
  double get _panelWidth => widget.variant == BeuiSelectVariant.compact
      ? 208 // source SelectContent `w-52`
      : super._panelWidth;

  @override
  void initState() {
    super.initState();
    _open = widget.defaultOpen;
    _syncActive(reset: true);
    if (_isOpen) {
      _updateHighlight();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_isOpen) return;
        _attachScrollListeners();
        _updatePlacement();
      });
    }
    _unfold = SingleMotionController(
      vsync: this,
      motion: _unfoldSpring,
      initialValue: _isOpen ? 1 : 0,
    );
    _rows = SingleMotionController(
      vsync: this,
      motion: _rowsEnter,
      initialValue: _isOpen ? 1 : 0,
    );
    _motion = Listenable.merge([_unfold, _rows]);
  }

  @override
  void dispose() {
    _detachScrollListeners();
    _typeaheadReset?.cancel();
    _triggerFocus.dispose();
    for (final node in _rowFocusNodes.values) {
      node.dispose();
    }
    _unfold.dispose();
    _rows.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant BeuiSelect oldWidget) {
    super.didUpdateWidget(oldWidget);
    final wasOpen = oldWidget.open ?? _open;
    if (wasOpen != _isOpen) {
      final restoreFocus =
          !_isOpen && (_focusInsidePanel || _pendingFocusRestore);
      _pendingFocusRestore = false;
      _animateOpen(_isOpen, setStateNeeded: false, restoreFocus: restoreFocus);
    }
    if (oldWidget.options != widget.options) {
      _syncActive();
      final values = widget.options.map((option) => option.value).toSet();
      for (final value in _rowFocusNodes.keys.toList()) {
        if (values.contains(value)) continue;
        final node = _rowFocusNodes.remove(value);
        // Its row still holds it until this frame is built.
        WidgetsBinding.instance.addPostFrameCallback((_) => node?.dispose());
      }
      _updateHighlight();
      if (_isOpen) _focusActiveAfterFrame();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.disableAnimationsOf(context);
    if (reduce && _lastReduce != true) {
      _unfold.value = _isOpen ? 1 : 0;
      _rows.value = _isOpen ? 1 : 0;
    }
    _lastReduce = reduce;
  }

  @override
  void _onSelectCommit({required bool keyboard}) {
    if (widget.open != null) _pendingFocusRestore = true;
  }

  @override
  void _measure() {
    super._measure();
    if (!_isOpen || _triggerSize == Size.zero || _panelHeight <= 0) return;
    _updatePlacement();
  }

  void _attachScrollListeners() {
    _detachScrollListeners();
    if (!mounted) return;
    context.visitAncestorElements((element) {
      if (element is StatefulElement && element.state is ScrollableState) {
        final position = (element.state as ScrollableState).position;
        position.addListener(_scheduleReposition);
        _scrollPositions.add(position);
      }
      return true;
    });
    _scrollListenersAttached = true;
  }

  void _detachScrollListeners() {
    for (final position in _scrollPositions) {
      position.removeListener(_scheduleReposition);
    }
    _scrollPositions.clear();
    _scrollListenersAttached = false;
  }

  void _scheduleReposition() {
    if (_repositionScheduled || !mounted || !_isOpen) return;
    _repositionScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _repositionScheduled = false;
      if (!mounted || !_isOpen) return;
      _updatePlacement();
    });
  }

  void _updatePlacement({bool notify = true}) {
    if (!_isOpen) return;
    final next = _computePlacement();
    if (next == _placed) return;
    if (notify) {
      setState(() => _placed = next);
    } else {
      _placed = next;
    }
  }

  _PanelPlacement _computePlacement() {
    final trigger = _triggerKey.currentContext?.findRenderObject();
    final overlay = Overlay.of(
      context,
      rootOverlay: true,
    ).context.findRenderObject();
    if (trigger is! RenderBox ||
        overlay is! RenderBox ||
        !trigger.hasSize ||
        !overlay.hasSize) {
      return _placed;
    }

    final view = View.of(context);
    final dpr = view.devicePixelRatio;
    final mediaPadding = MediaQuery.paddingOf(context);
    final safeTop = math.max(mediaPadding.top, view.padding.top / dpr);
    final safeLeft = math.max(mediaPadding.left, view.padding.left / dpr);
    final safeRight = math.max(mediaPadding.right, view.padding.right / dpr);
    final safeBottomInset = math.max(_keyboard, _safeBottom);

    final overlaySize = overlay.size;
    final minTop = safeTop + _viewportPadding;
    final maxBottom = overlaySize.height - safeBottomInset - _viewportPadding;
    final minLeft = safeLeft + _viewportPadding;
    final maxRight = overlaySize.width - safeRight - _viewportPadding;

    final triggerRect = MatrixUtils.transformRect(
      trigger.getTransformTo(overlay),
      Offset.zero & trigger.size,
    );
    final roomBelow = maxBottom - (triggerRect.bottom + _gap);
    final roomAbove = (triggerRect.top - _gap) - minTop;
    // Include the panel's 1px top and bottom border in its natural height.
    final naturalHeight = _panelHeight + 2;
    final side = (naturalHeight <= roomBelow || roomBelow >= roomAbove)
        ? _Placement.bottom
        : _Placement.top;
    final room = math.max(
      0.0,
      side == _Placement.bottom ? roomBelow : roomAbove,
    );

    final maxWidth = math.max(0.0, maxRight - minLeft);
    final panelWidth = math.min(_panelWidth, maxWidth);
    final triggerOrigin = trigger.localToGlobal(Offset.zero, ancestor: overlay);
    final transformedPanelRight = trigger
        .localToGlobal(Offset(panelWidth, 0), ancestor: overlay)
        .dx;
    final transformedPanelWidth = (transformedPanelRight - triggerOrigin.dx)
        .abs();
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final idealLeft = rtl
        ? triggerRect.right - transformedPanelWidth
        : triggerRect.left;
    final clampedLeft = idealLeft
        .clamp(minLeft, math.max(minLeft, maxRight - transformedPanelWidth))
        .toDouble();
    final shiftedOrigin = trigger.globalToLocal(
      triggerOrigin + Offset(clampedLeft - idealLeft, 0),
      ancestor: overlay,
    );

    return _PanelPlacement(
      side: side,
      room: room,
      offsetX: shiftedOrigin.dx,
      maxWidth: maxWidth,
    );
  }

  /// Whether focus is on the panel or one of its options.
  bool get _focusInsidePanel =>
      _panelFocus.hasFocus ||
      _rowFocusNodes.values.any((node) => node.hasPrimaryFocus);

  @override
  void _setOpen(
    bool next, {
    bool restoreFocus = true,
    bool quiet = false,
    bool instant = false,
  }) {
    if (next == _isOpen) return;
    if (!quiet) {
      beuiPlaySound(
        context,
        next ? BeuiSounds.open : BeuiSounds.close,
        enabled: widget.sound,
      );
    }
    widget.onOpenChange?.call(next);
    if (widget.open != null) return;
    _open = next;
    _animateOpen(next, restoreFocus: restoreFocus, instant: instant);
  }

  void _animateOpen(
    bool next, {
    bool setStateNeeded = true,
    bool restoreFocus = true,
    bool instant = false,
  }) {
    _instant = instant;
    if (!next) {
      _spacePressedValue = null;
      _detachScrollListeners();
    }
    if (next) {
      _pendingFocusRestore = false;
      _highlight = null;
      _updatePlacement(notify: false);
      _syncActive(reset: true);
      _updateHighlight();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_isOpen) return;
        if (!_scrollListenersAttached) _attachScrollListeners();
        _focusActiveAfterFrame();
      });
    } else if (restoreFocus) {
      // FocusNode.requestFocus avoids Scrollable.ensureVisible on pointer pick.
      _triggerFocus.requestFocus();
    }
    final reduce = MediaQuery.disableAnimationsOf(context);
    if (reduce || instant) {
      _unfold.value = next ? 1 : 0;
      _rows.value = next ? 1 : 0;
    } else {
      _unfold.motion = next ? _unfoldSpring : _unfoldExit;
      _unfold.animateTo(next ? 1 : 0);
      _rows.motion = next ? _rowsEnter : _rowsExit;
      _rows.animateTo(next ? 1 : 0);
    }
    if (setStateNeeded) setState(() {});
  }

  void _syncActive({bool reset = false}) {
    final current = _options.indexWhere(
      (option) => option.value == _activeValue && option.enabled,
    );
    if (!reset && current >= 0) {
      _active = current;
      return;
    }
    final selected = reset
        ? _options.indexWhere(
            (option) => option.value == _value && option.enabled,
          )
        : -1;
    _active = selected >= 0 ? selected : _firstEnabled();
    _activeValue = _active >= 0 ? _options[_active].value : null;
  }

  void _moveActiveDefault(int delta) {
    _syncActive();
    var i = _active;
    while (i + delta >= 0 && i + delta < _options.length) {
      i += delta;
      if (_options[i].enabled) {
        _setActiveIndex(i, glide: false);
        _focusActiveAfterFrame();
        return;
      }
    }
  }

  void _moveToEnabled({required bool last}) {
    final indices = [
      for (var i = 0; i < _options.length; i++)
        if (_options[i].enabled) i,
    ];
    if (indices.isEmpty) return;
    final i = last ? indices.last : indices.first;
    _setActiveIndex(i, glide: false);
    _focusActiveAfterFrame();
  }

  void _typeahead(String character) {
    if (character.isEmpty || character.length != 1) return;
    final now = clock.now();
    _typedPrefix =
        _typedAt != null && now.difference(_typedAt!).inMilliseconds < 500
        ? '$_typedPrefix${character.toLowerCase()}'
        : character.toLowerCase();
    _typedAt = now;
    _typeaheadReset?.cancel();
    _typeaheadReset = Timer(const Duration(milliseconds: 500), () {
      _typedPrefix = '';
      _typedAt = null;
    });
    _syncActive();
    final query = _typedPrefix;
    final start = _typedPrefix.length == 1 ? _active + 1 : _active;
    for (var step = 0; step < _options.length; step++) {
      final i = (start + step) % _options.length;
      final option = _options[i];
      if (option.enabled && option.label.toLowerCase().startsWith(query)) {
        _setActiveIndex(i, glide: false);
        _focusActiveAfterFrame();
        return;
      }
    }
  }

  KeyEventResult _onPanelKeyDefault(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.space) {
      final activeFocused =
          _activeValue != null &&
          (_rowFocusNodes[_activeValue]?.hasPrimaryFocus ?? false);
      if (event is KeyDownEvent) {
        _spacePressedValue = activeFocused ? _activeValue : null;
      } else if (event is KeyUpEvent) {
        final pressed = _spacePressedValue;
        _spacePressedValue = null;
        if (pressed != null && pressed == _activeValue && activeFocused) {
          _select(_active, keyboard: true);
        }
      }
      return KeyEventResult.handled;
    }
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.escape) {
      _setOpen(false, instant: true);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.tab) {
      final backwards = HardwareKeyboard.instance.isShiftPressed;
      _setOpen(false, restoreFocus: false, instant: true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _triggerFocus.requestFocus();
          FocusManager.instance.applyFocusChangesIfNeeded();
          if (backwards) {
            _triggerFocus.previousFocus();
          } else {
            _triggerFocus.nextFocus();
          }
        }
      });
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      _moveActiveDefault(1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      _moveActiveDefault(-1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.home) {
      _moveToEnabled(last: false);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.end) {
      _moveToEnabled(last: true);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      _select(_active, keyboard: true);
      return KeyEventResult.handled;
    }
    if (!HardwareKeyboard.instance.isControlPressed &&
        !HardwareKeyboard.instance.isMetaPressed &&
        !HardwareKeyboard.instance.isAltPressed &&
        event.character != null &&
        event.character != ' ') {
      _typeahead(event.character!);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  FocusNode _focusNodeForOption(int index) => _rowFocusNodes.putIfAbsent(
    _options[index].value,
    () => FocusNode(debugLabel: 'beui_select_option_${_options[index].value}'),
  );

  void _focusActiveAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _isOpen) _focusActive();
    });
  }

  void _focusActive() {
    if (_active >= 0 && _options[_active].enabled) {
      _focusNodeForOption(_active).requestFocus();
      if (!_glide) _revealActive();
    } else {
      _panelFocus.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _measure();
    });
    final colors = BeuiColors.resolve(context);
    final reduced = MediaQuery.disableAnimationsOf(context);
    final mediaSize = MediaQuery.sizeOf(context);
    final mediaPadding = MediaQuery.paddingOf(context);
    final direction = Directionality.of(context);
    return BeuiScreenInsets(
      builder: (context, keyboard, safeBottom) {
        final view = View.of(context);
        final metrics = (
          keyboard,
          safeBottom,
          mediaSize,
          mediaPadding,
          direction,
          view.physicalSize,
          view.devicePixelRatio,
          view.padding.top,
          view.padding.left,
          view.padding.right,
        );
        if (metrics != _lastMetrics) {
          _lastMetrics = metrics;
          _keyboard = keyboard;
          _safeBottom = safeBottom;
          if (_isOpen) _scheduleReposition();
        }
        return AnimatedBuilder(
          animation: _motion,
          builder: (context, _) {
            final progress = _unfold.value.clamp(0.0, 1.0);
            return BeuiOverlay(
              open: _isOpen,
              barrier: true,
              barrierColor: const Color(0x00000000),
              barrierDismissible: true,
              trapFocus: false,
              onDismiss: () => _setOpen(false, restoreFocus: _focusInsidePanel),
              enterDuration: Duration(milliseconds: reduced ? 120 : 200),
              exitDuration: Duration(milliseconds: reduced ? 120 : 200),
              overlayBuilder: (context, animation, link) =>
                  _buildPanel(context, animation, link, progress),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  // Keep content laid out for measurement; it is not animated.
                  Positioned(
                    left: 0,
                    top: 0,
                    child: Offstage(
                      child: _Unbounded(
                        width: _panelWidth,
                        child: KeyedSubtree(
                          key: _measureKey,
                          child: _OptionColumn(
                            options: widget.options,
                            value: _value,
                            active: -1,
                            colors: colors,
                            clock: null,
                            reduce: true,
                            togetherReveal: true,
                            onHover: (_) {},
                            onTap: (_) {},
                          ),
                        ),
                      ),
                    ),
                  ),
                  KeyedSubtree(
                    key: _triggerKey,
                    child: _buildTrigger(colors, progress),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildTrigger(BeuiColors colors, double progress) {
    final selected = _selectedIndex() >= 0;
    final selectedOption = selected ? widget.options[_selectedIndex()] : null;
    final label = selectedOption?.label ?? widget.placeholder;
    final icon = _selectedIcon;
    final compact = widget.variant == BeuiSelectVariant.compact;
    final radius = compact ? _compactTriggerRadius : _triggerRadius;

    final name = widget.semanticLabel ?? widget.leadingLabel;

    return Semantics(
      label: name == null ? label : '$name $label',
      button: true,
      enabled: widget.enabled,
      expanded: _isOpen,
      onTap: widget.enabled
          ? () {
              _triggerFocus.requestFocus();
              _setOpen(!_isOpen);
            }
          : null,
      child: ExcludeSemantics(
        child: BeuiFocusableDetector(
          focusNode: _triggerFocus,
          enabled: widget.enabled,
          shortcuts: const {
            SingleActivator(LogicalKeyboardKey.arrowUp): _OpenSelectIntent(),
            SingleActivator(LogicalKeyboardKey.arrowDown): _OpenSelectIntent(),
            SingleActivator(LogicalKeyboardKey.enter): _OpenSelectIntent(),
            SingleActivator(LogicalKeyboardKey.numpadEnter):
                _OpenSelectIntent(),
            SingleActivator(LogicalKeyboardKey.space): _OpenSelectIntent(),
          },
          actions: {
            _OpenSelectIntent: CallbackAction<_OpenSelectIntent>(
              onInvoke: (_) {
                _setOpen(true, instant: true);
                return null;
              },
            ),
          },
          onShowFocusHighlight: (f) => setState(() => _triggerFocused = f),
          child: MouseRegion(
            onEnter: widget.enabled
                ? (_) => setState(() => _triggerHovered = true)
                : null,
            onExit: compact || widget.enabled
                ? (_) => setState(() => _triggerHovered = false)
                : null,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.enabled
                  ? () {
                      _triggerFocus.requestFocus();
                      _setOpen(!_isOpen);
                    }
                  : null,
              child: Builder(
                builder: (context) {
                  final labelStyle = compact
                      ? TextStyle(
                          fontSize: 12,
                          height: 16 / 12,
                          color: colors.mutedForeground,
                        )
                      : TextStyle(
                          fontSize: 14,
                          color: selected
                              ? colors.foreground
                              : colors.mutedForeground,
                        );
                  final labelText = selectedOption?.labelWidget != null
                      ? null
                      : _RollingLabel(
                          text: label,
                          style: labelStyle,
                          instant: _pickInstant,
                          reduce: MediaQuery.disableAnimationsOf(context),
                          maxLines: compact ? 1 : null,
                        );
                  return Opacity(
                    opacity: widget.enabled ? 1 : 0.5,
                    child: Container(
                      constraints: compact
                          ? const BoxConstraints(minHeight: 32, maxWidth: 208)
                          : const BoxConstraints(minHeight: _fieldHeight),
                      decoration: BoxDecoration(
                        color: compact
                            ? (widget.enabled && _triggerHovered
                                  ? colors.muted
                                  : const Color(0x00000000))
                            : colors.background,
                        border: compact
                            ? null
                            : Border.all(
                                color: _triggerHovered
                                    ? colors.borderStrong
                                    : colors.border,
                              ),
                        borderRadius: _triggerCorners(
                          _triggerNear(progress, radius),
                          radius,
                        ),
                      ),
                      // An outline over the pill: a shadow would fill the
                      // compact one, which has no colour of its own.
                      foregroundDecoration: BoxDecoration(
                        border: _triggerFocused
                            ? Border.all(
                                color: colors.foreground.withValues(alpha: 0.2),
                                width: 2,
                                strokeAlign: BorderSide.strokeAlignOutside,
                              )
                            : null,
                        borderRadius: _triggerCorners(
                          _triggerNear(progress, radius),
                          radius,
                        ),
                      ),
                      padding: compact
                          ? const EdgeInsets.symmetric(horizontal: 8)
                          : const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        mainAxisSize: compact
                            ? MainAxisSize.min
                            : MainAxisSize.max,
                        children: [
                          if (icon != null) ...[
                            _OptionIcon(
                              icon: icon,
                              color: colors.mutedForeground,
                              glyphSize: compact ? 14 : 16,
                            ),
                            SizedBox(width: compact ? 6 : 8),
                          ],
                          if (widget.leadingLabel case final leading?) ...[
                            Text(
                              leading,
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.mutedForeground,
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                          if (selectedOption?.labelWidget
                              case final labelWidget?)
                            Flexible(child: labelWidget)
                          else if (compact)
                            Flexible(child: labelText!)
                          else
                            Expanded(child: labelText!),
                          const SizedBox(width: 8),
                          _Chevron(
                            progress: progress,
                            color: colors.mutedForeground,
                          ),
                        ],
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

  /// The trigger's corner radii — the edge facing the panel uses [near], the
  /// other three stay at [radius].
  BorderRadius _triggerCorners(double near, double radius) {
    final r = Radius.circular(radius);
    final n = Radius.circular(near);
    return _placed.side == _Placement.top
        ? BorderRadius.only(
            topLeft: n,
            topRight: n,
            bottomLeft: r,
            bottomRight: r,
          )
        : BorderRadius.only(
            topLeft: r,
            topRight: r,
            bottomLeft: n,
            bottomRight: n,
          );
  }

  double _triggerNear(double progress, double radius) {
    final p = progress.clamp(0.0, 1.0);
    if (p < 0.2) return radius * (1 - p / 0.2);
    if (p < 0.4) return 0;
    return radius * ((p - 0.4) / 0.6);
  }

  Widget _buildPanel(
    BuildContext context,
    Animation<double> animation,
    LayerLink link,
    double progress,
  ) {
    final colors = BeuiColors.resolve(context);
    final isTop = _placed.side == _Placement.top;
    final width = _placed.maxWidth.isFinite
        ? math.min(_panelWidth, _placed.maxWidth)
        : _panelWidth;
    final offsetX = _placed.offsetX;
    // The panel hangs off the trigger's leading edge: left in LTR, right in RTL.
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final targetAnchor = isTop
        ? (rtl ? Alignment.topRight : Alignment.topLeft)
        : (rtl ? Alignment.bottomRight : Alignment.bottomLeft);
    final followerAnchor = isTop
        ? (rtl ? Alignment.bottomRight : Alignment.bottomLeft)
        : (rtl ? Alignment.topRight : Alignment.topLeft);

    return CompositedTransformFollower(
      link: link,
      showWhenUnlinked: false,
      offset: Offset(offsetX, 0),
      targetAnchor: targetAnchor,
      followerAnchor: followerAnchor,
      child: Focus(
        focusNode: _panelFocus,
        skipTraversal: true,
        descendantsAreFocusable: _isOpen,
        descendantsAreTraversable: _isOpen,
        includeSemantics: false,
        onKeyEvent: _onPanelKeyDefault,
        child: SizedBox(
          width: width,
          child: AnimatedBuilder(
            animation: animation,
            builder: (context, _) {
              final t = animation.value.clamp(0.0, 1.0);
              final exiting =
                  animation.status == AnimationStatus.reverse ||
                  animation.status == AnimationStatus.dismissed;
              final reduced = MediaQuery.disableAnimationsOf(context);
              final geometryProgress = reduced && exiting ? 1.0 : progress;
              final detach = ((geometryProgress - 0.4) / 0.6).clamp(0.0, 1.0);
              final opacity = reduced
                  ? exiting
                        ? 1 - beuiEaseOut.transform(1 - t)
                        : beuiEaseOut.transform(t)
                  : (progress / 0.12).clamp(0.0, 1.0);
              return _panelBody(
                colors: colors,
                reduce: reduced,
                isTop: isTop,
                width: width,
                progress: geometryProgress,
                detach: detach,
                opacity: opacity,
                rowPhase: reduced ? null : _rows.value,
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _panelBody({
    required BeuiColors colors,
    required bool reduce,
    required bool isTop,
    required double width,
    required double progress,
    required double detach,
    required double opacity,
    required double? rowPhase,
  }) {
    final gap = _gap * detach;

    final content = _OptionColumn(
      options: widget.options,
      value: _value,
      active: _active,
      colors: colors,
      clock: rowPhase,
      reduce: reduce,
      togetherReveal: true,
      rovingFocus: true,
      focusNodeForOption: _focusNodeForOption,
      stackKey: _stackKey,
      rowKeyFor: _rowKey,
      highlight: _highlight,
      glide: _glide,
      onHover: (i) {
        if (widget.options[i].enabled && _active != i) {
          _setActiveIndex(i, glide: true);
          _focusActiveAfterFrame();
        }
      },
      onTap: (i) => _select(i),
    );

    final panel = ClipRect(
      clipper: _UnfoldClipper(progress: progress, isTop: isTop),
      clipBehavior: progress.clamp(0.0, 1.0) == 1 ? Clip.none : Clip.hardEdge,
      child: Container(
        decoration: BoxDecoration(
          color: colors.background,
          border: Border.all(color: colors.border),
          borderRadius: _panelCorners(_panelRadius * detach, isTop),
          boxShadow: beuiPanelShadow,
        ),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: width,
            maxWidth: width,
            // Reserve 2px for the panel's top and bottom border.
            maxHeight: _placed.room.isFinite
                ? math.max(0.0, _placed.room - 2)
                : double.infinity,
          ),
          child: _ListScroll(child: content),
        ),
      ),
    );

    return Transform.translate(
      offset: Offset(0, isTop ? -gap : gap),
      child: Opacity(opacity: opacity.clamp(0.0, 1.0), child: panel),
    );
  }

  BorderRadius _panelCorners(double near, bool isTop) {
    final r = Radius.circular(_panelRadius);
    final n = Radius.circular(near);
    // Near edge (facing the trigger) rounds from 0→16; the far edge stays 16.
    return isTop
        ? BorderRadius.only(
            topLeft: r,
            topRight: r,
            bottomLeft: n,
            bottomRight: n,
          )
        : BorderRadius.only(
            topLeft: n,
            topRight: n,
            bottomLeft: r,
            bottomRight: r,
          );
  }
}

// ===========================================================================
// BeuiMorphSelect — the shared-layout morph variant.
// ===========================================================================

/// A select whose trigger **morphs into the panel** — instead of a detached
/// dropdown, the trigger box itself grows down into the menu and shrinks back,
/// one continuous surface. The Flutter port of beUI's `select-morph`.
///
/// The source shares a `layoutId` between the closed trigger and the open panel;
/// both are `inset-x-0` (same width), so the morph is a pure **height** grow on
/// [beuiSpringMorph] (`duration 0.5, bounce 0.22`). Ported onto [BeuiOverlay]
/// (anchored to the trigger's top-left at the trigger's width) so the panel is
/// hit-testable where it overflows the surrounding layout; the closed trigger
/// stays in the base tree as the anchor and is covered by the opaque panel while
/// open. The panel header mirrors the trigger row (seamless morph) and collapses
/// the panel when tapped; its chevron rotates 180°. Below a hairline the options
/// **stagger in** (source `staggerChildren 0.035, delayChildren 0.08`), each
/// rising 6px through a blur(3px)→0 fade. Enter springs from 0; the fold back
/// uses the shorter, bounce-free close spring.
///
/// **Controlled or uncontrolled** ([value] + [onChanged], or [defaultValue]).
/// **Keyboard**: Enter / Space / ArrowDown open without motion; Up/Down move the
/// highlight; Enter commits; Esc closes. Reduced motion keeps the height morph
/// brief and fades options without movement.
class BeuiMorphSelect extends StatefulWidget {
  /// Creates a morph select over [options].
  const BeuiMorphSelect({
    required this.options,
    this.value,
    this.defaultValue,
    this.onChanged,
    this.placeholder = 'Select',
    this.enabled = true,
    this.sound = false,
    super.key,
  });

  /// The options to choose from.
  final List<BeuiSelectOption> options;

  /// Controlled selected value. When null the select owns its state.
  final String? value;

  /// Uncontrolled initial value (used only when [value] is null).
  final String? defaultValue;

  /// Called with the chosen option's value.
  final ValueChanged<String>? onChanged;

  /// Shown in the trigger/header until a value is selected.
  final String placeholder;

  /// Whether the trigger is interactive.
  final bool enabled;

  /// Plays the open and close swishes, and a select sound on a pick. Off by
  /// default; a [BeuiSoundProvider] can mute it app-wide.
  final bool sound;

  @override
  State<BeuiMorphSelect> createState() => _BeuiMorphSelectState();
}

class _BeuiMorphSelectState extends State<BeuiMorphSelect>
    with _SelectStateMixin<BeuiMorphSelect> {
  bool _open = false;

  /// The closed trigger's focus. The panel gives it back when it closes.
  final FocusNode _morphTriggerFocus = FocusNode(
    debugLabel: 'beui_morph_select_trigger',
  );

  @override
  void dispose() {
    _morphTriggerFocus.dispose();
    super.dispose();
  }

  /// Tab closes the panel at once and gives focus back to the trigger, as the
  /// source does. Every other key is the shared list's.
  KeyEventResult _onMorphPanelKey(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.tab) {
      _setOpen(false, instant: true);
      return KeyEventResult.handled;
    }
    return _onPanelKey(node, event);
  }

  @override
  bool get _isOpenNow => _open;
  @override
  bool get _sound => widget.sound;
  @override
  List<BeuiSelectOption> get _options => widget.options;
  @override
  String? get _controlledValue => widget.value;
  @override
  String? get _defaultValue => widget.defaultValue;
  @override
  ValueChanged<String>? get _onChanged => widget.onChanged;

  double get _triggerHeight =>
      _triggerSize.height > 0 ? _triggerSize.height : _fieldHeight;

  @override
  void _setOpen(bool next, {bool quiet = false, bool instant = false}) {
    if (next == _open) return;
    if (!quiet) {
      beuiPlaySound(
        context,
        next ? BeuiSounds.open : BeuiSounds.close,
        enabled: widget.sound,
      );
    }
    if (next) {
      final sel = _selectedIndex();
      _active = sel >= 0 ? sel : _firstEnabled();
      _activeValue = _active >= 0 ? _options[_active].value : null;
      _glide = true;
      _highlight = null;
    }
    setState(() {
      _open = next;
      _instant = instant;
    });
    if (next) {
      _updateHighlight();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _open) _panelFocus.requestFocus();
        _revealActive();
      });
    } else if (_panelFocus.hasFocus) {
      _morphTriggerFocus.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _measure();
    });
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);

    final selected = _selectedIndex() >= 0;
    final label = selected
        ? widget.options[_selectedIndex()].label
        : widget.placeholder;

    return BeuiOverlay(
      open: _open,
      barrier: true,
      barrierColor: const Color(0x00000000),
      barrierDismissible: true,
      trapFocus: false,
      // Escape closes at once; an outside press folds the panel back.
      onDismiss: () => _setOpen(
        false,
        instant: HardwareKeyboard.instance.logicalKeysPressed.contains(
          LogicalKeyboardKey.escape,
        ),
      ),
      enterDuration: Duration(milliseconds: reduce ? 160 : 560),
      exitDuration: _instant
          ? Duration.zero
          : Duration(milliseconds: reduce ? 120 : 400),
      overlayBuilder: (context, animation, link) =>
          _buildPanel(context, animation, link, colors, reduce),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Off-stage measurement of the full open panel (header + list).
          Positioned(
            left: 0,
            top: 0,
            child: Offstage(
              child: _Unbounded(
                width: _panelWidth,
                child: KeyedSubtree(
                  key: _measureKey,
                  child: _morphContent(
                    colors: colors,
                    reduce: true,
                    label: label,
                    selected: selected,
                    measuring: true,
                    clock: 1,
                  ),
                ),
              ),
            ),
          ),
          // The closed trigger stays in the base tree as the anchor; the open
          // panel (opaque) covers it.
          KeyedSubtree(
            key: _triggerKey,
            child: _MorphRow(
              label: label,
              icon: _selectedIcon,
              selected: selected,
              colors: colors,
              focusNode: _morphTriggerFocus,
              open: false,
              bordered: true,
              onTap: widget.enabled ? () => _setOpen(true) : null,
              onKeyEvent: widget.enabled ? _onTriggerKey : null,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPanel(
    BuildContext context,
    Animation<double> animation,
    LayerLink link,
    BeuiColors colors,
    bool reduce,
  ) {
    final selected = _selectedIndex() >= 0;
    final label = selected
        ? widget.options[_selectedIndex()].label
        : widget.placeholder;
    final width = _panelWidth;
    final triggerH = _triggerHeight;
    // It grows down over its trigger, as far as the screen goes. The list
    // scrolls when that is not enough, and never shows less than a few rows.
    final box = _triggerKey.currentContext?.findRenderObject() as RenderBox?;
    final room = box == null || !box.hasSize
        ? double.infinity
        : math.max(
            triggerH + 3 * _rowMinHeight,
            MediaQuery.sizeOf(context).height -
                box.localToGlobal(Offset.zero).dy -
                _gap,
          );
    final panelH = _panelHeight > 0 ? math.min(_panelHeight, room) : triggerH;
    final rtl = Directionality.of(context) == TextDirection.rtl;

    Widget surface(double p, double clock) {
      final h = triggerH + (panelH - triggerH) * p;
      // The corners travel from the pill to the panel's rounded-2xl as it grows.
      final radius = _triggerRadius + (_panelRadius - _triggerRadius) * p;
      return Container(
        decoration: BoxDecoration(
          color: colors.background,
          border: Border.all(color: colors.border),
          borderRadius: BorderRadius.circular(radius),
          boxShadow: p > 0.02 ? beuiPanelShadow : null,
        ),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          height: h,
          child: OverflowBox(
            minHeight: 0,
            maxHeight: panelH,
            alignment: Alignment.topCenter,
            child: SizedBox(
              height: panelH,
              child: _morphContent(
                colors: colors,
                reduce: reduce,
                label: label,
                selected: selected,
                measuring: false,
                clock: reduce ? 1 : clock,
                morphProgress: p,
              ),
            ),
          ),
        ),
      );
    }

    return CompositedTransformFollower(
      link: link,
      showWhenUnlinked: false,
      targetAnchor: rtl ? Alignment.topRight : Alignment.topLeft,
      followerAnchor: rtl ? Alignment.topRight : Alignment.topLeft,
      child: Focus(
        focusNode: _panelFocus,
        // The active row carries focus for a screen reader.
        includeSemantics: false,
        onKeyEvent: _onMorphPanelKey,
        child: SizedBox(
          width: width,
          child: AnimatedBuilder(
            animation: animation,
            builder: (context, _) {
              final t = animation.value.clamp(0.0, 1.0);
              if (reduce) return surface(t, t);
              // The panel springs open from 0 and folds back on the close
              // spring. An instant change from the keyboard has no motion: it
              // starts at its end, as NoMotion would hold it at its start.
              return SingleMotionBuilder(
                value: _open ? 1.0 : 0.0,
                from: _instant ? 1.0 : 0.0,
                active: !_instant,
                motion: _open ? beuiSpringMorph : _morphCloseSpring,
                builder: (context, p, _) => surface(p.clamp(0.0, 1.0), p),
              );
            },
          ),
        ),
      ),
    );
  }

  /// The morph surface's content: header (mirrors the trigger, toggles closed),
  /// a hairline, and the staggering option list.
  Widget _morphContent({
    required BeuiColors colors,
    required bool reduce,
    required String label,
    required bool selected,
    required bool measuring,
    required double clock,
    double morphProgress = 1,
  }) {
    final still = reduce || measuring || _instant;
    final list = _OptionColumn(
      options: widget.options,
      value: _value,
      active: _active,
      colors: colors,
      clock: still ? null : clock,
      reduce: still,
      delayChildrenMs: 80,
      activeHasFocus: !measuring,
      stackKey: measuring ? null : _stackKey,
      rowKeyFor: measuring ? null : _rowKey,
      highlight: measuring ? null : _highlight,
      glide: _glide,
      onHover: (i) {
        if (widget.options[i].enabled && _active != i) {
          _setActiveIndex(i, glide: true);
        }
      },
      onTap: (i) => _select(i),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _MorphRow(
          label: label,
          icon: _selectedIcon,
          selected: selected,
          colors: colors,
          open: measuring ? true : _open,
          openProgress: morphProgress,
          bordered: false,
          onTap: measuring ? null : () => _setOpen(false),
        ),
        Container(height: 1, color: colors.border),
        if (measuring) list else Flexible(child: _ListScroll(child: list)),
      ],
    );
  }
}

/// The trigger / header row shared by [BeuiMorphSelect]'s closed trigger and
/// open panel header, so the morph reads as one continuous surface.
///
/// Stateful only so the **bordered** closed-trigger variant can mirror the
/// source's trigger states — `hover:border-(--color-border-strong)` and
/// `focus-visible:ring-2 ring-foreground/20`. The non-bordered header carries no
/// border, hover or ring.
class _MorphRow extends StatefulWidget {
  const _MorphRow({
    required this.label,
    required this.selected,
    required this.colors,
    required this.open,
    required this.bordered,
    this.icon,
    this.onTap,
    this.onKeyEvent,
    this.focusNode,
    this.openProgress = 1,
  });

  final String label;
  final Widget? icon;
  final bool selected;
  final BeuiColors colors;
  final bool open;
  final double openProgress;
  final bool bordered;
  final VoidCallback? onTap;
  final KeyEventResult Function(FocusNode, KeyEvent)? onKeyEvent;

  /// Focus for the closed trigger; null for the open header.
  final FocusNode? focusNode;

  @override
  State<_MorphRow> createState() => _MorphRowState();
}

class _MorphRowState extends State<_MorphRow> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    final reduce = MediaQuery.disableAnimationsOf(context);
    // When rendered as the open header, drive the chevron by the morph progress
    // so it rotates in lock-step with the grow; otherwise spring on toggle.
    final chevron = widget.open
        ? Transform.rotate(
            angle: (reduce ? 1 : widget.openProgress) * math.pi,
            child: Icon(
              LucideIcons.chevron_down,
              size: 16,
              color: colors.mutedForeground,
            ),
          )
        : _MorphChevron(open: false, color: colors.mutedForeground);

    Widget row = Container(
      constraints: const BoxConstraints(minHeight: _fieldHeight),
      decoration: widget.bordered
          ? BoxDecoration(
              color: colors.background,
              // hover:border-(--color-border-strong)
              border: Border.all(
                color: _hovered ? colors.borderStrong : colors.border,
              ),
              borderRadius: BorderRadius.circular(_triggerRadius),
              // focus-visible:ring-2 ring-foreground/20
              boxShadow: _focused
                  ? [
                      BoxShadow(
                        color: colors.foreground.withValues(alpha: 0.2),
                        spreadRadius: 2,
                      ),
                    ]
                  : null,
            )
          : null,
      // Source ROW: h-10 px-4.
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          if (widget.icon != null) ...[
            _OptionIcon(icon: widget.icon!, color: colors.mutedForeground),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Text(
              widget.label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                color: widget.selected
                    ? colors.foreground
                    : colors.mutedForeground,
              ),
            ),
          ),
          const SizedBox(width: 8),
          chevron,
        ],
      ),
    );

    // Hover tracking only matters for the bordered trigger.
    if (widget.bordered) {
      row = MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: row,
      );
    }
    if (widget.onTap != null) {
      row = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: row,
      );
    }
    if (widget.onKeyEvent != null) {
      row = Focus(
        focusNode: widget.focusNode,
        onKeyEvent: widget.onKeyEvent,
        onFocusChange: (f) => setState(() => _focused = f),
        child: row,
      );
    }
    // One button: the trigger, or the header that folds the panel again.
    return MergeSemantics(
      child: Semantics(
        button: true,
        enabled: widget.onTap != null,
        expanded: widget.open,
        child: row,
      ),
    );
  }
}

/// A [BeuiSelectOption.icon] sized and tinted to match the row it sits in.
///
/// `IconTheme` rather than a hard cast, so the slot accepts any widget while
/// an [Icon] still picks up the row's colour and configurable glyph size
/// (16px by default).
class _OptionIcon extends StatelessWidget {
  const _OptionIcon({
    required this.icon,
    required this.color,
    this.glyphSize = 16,
  });

  final Widget icon;
  final Color color;
  final double glyphSize;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 16,
    height: 16,
    child: Center(
      child: IconTheme.merge(
        data: IconThemeData(size: glyphSize, color: color),
        child: icon,
      ),
    ),
  );
}

/// The chevron glyph that rotates from the shared default-Select progress.
class _Chevron extends StatelessWidget {
  const _Chevron({required this.progress, required this.color});
  final double progress;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: progress * math.pi,
      child: Icon(LucideIcons.chevron_down, size: 16, color: color),
    );
  }
}

class _MorphChevron extends StatelessWidget {
  const _MorphChevron({required this.open, required this.color});

  final bool open;
  final Color color;

  @override
  Widget build(BuildContext context) => SingleMotionBuilder(
    value: open ? 1 : 0,
    motion: motionFor(
      context,
      beuiSpringMorph,
      isMovement: true,
      reducedFallback: beuiSpringSnap,
    ),
    builder: (context, progress, child) =>
        Transform.rotate(angle: progress * math.pi, child: child),
    child: Icon(LucideIcons.chevron_down, size: 16, color: color),
  );
}

/// The trigger's label. It rolls when the value changes: the old label rises
/// out, faster than the new one rises in, with a 2px blur that hides the
/// overlap. A pick from the keyboard, or reduced motion, swaps it at once.
class _RollingLabel extends StatelessWidget {
  const _RollingLabel({
    required this.text,
    required this.style,
    required this.instant,
    required this.reduce,
    this.maxLines,
  });

  final String text;
  final TextStyle style;
  final bool instant;
  final bool reduce;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final still = instant || reduce;
    // A keyboard pick has no roll to play: the new label is simply there.
    if (instant) {
      return Text(
        text,
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    }
    return ClipRect(
      child: AnimatedSwitcher(
        duration: instant
            ? Duration.zero
            : reduce
            ? const Duration(milliseconds: 120)
            : const Duration(milliseconds: 180),
        reverseDuration: instant
            ? Duration.zero
            : const Duration(milliseconds: 120),
        switchInCurve: beuiEaseOut,
        switchOutCurve: beuiEaseOut,
        layoutBuilder: (current, previous) => Stack(
          alignment: AlignmentDirectional.centerStart,
          children: [...previous, ?current],
        ),
        transitionBuilder: (child, animation) {
          final fade = FadeTransition(opacity: animation, child: child);
          if (still) return fade;
          // The outgoing label runs 1→0 in reverse, so it leaves upward.
          final outgoing = animation.status == AnimationStatus.reverse;
          final slide = SlideTransition(
            position: Tween<Offset>(
              begin: Offset(0, outgoing ? -0.7 : 0.7),
              end: Offset.zero,
            ).animate(animation),
            child: fade,
          );
          return AnimatedBuilder(
            animation: animation,
            child: slide,
            builder: (context, child) {
              final sigma = beuiBlurSigma(2) * (1 - animation.value);
              if (sigma < 0.05) return child!;
              return ImageFiltered(
                imageFilter: ImageFilter.blur(
                  sigmaX: sigma,
                  sigmaY: sigma,
                  tileMode: TileMode.decal,
                ),
                child: child,
              );
            },
          );
        },
        child: Text(
          text,
          key: ValueKey<String>(text),
          maxLines: maxLines,
          overflow: TextOverflow.ellipsis,
          style: style,
        ),
      ),
    );
  }
}

/// Scrolls a list too long for the screen, without stretching it at its ends.
class _ListScroll extends StatelessWidget {
  const _ListScroll({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ScrollConfiguration(
    behavior: ScrollConfiguration.of(context).copyWith(overscroll: false),
    child: SingleChildScrollView(
      physics: const ClampingScrollPhysics(),
      child: child,
    ),
  );
}

/// Lays a hidden copy of the panel out at its full height, to measure it.
class _Unbounded extends StatelessWidget {
  const _Unbounded({required this.width, required this.child});
  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) => OverflowBox(
    alignment: Alignment.topLeft,
    fit: OverflowBoxFit.deferToChild,
    minWidth: width,
    maxWidth: width,
    minHeight: 0,
    maxHeight: double.infinity,
    child: child,
  );
}

class _UnfoldClipper extends CustomClipper<Rect> {
  const _UnfoldClipper({required this.progress, required this.isTop});

  final double progress;
  final bool isTop;

  @override
  Rect getClip(Size size) {
    final p = progress.clamp(0.0, 1.0);
    final revealHeight =
        _lip + (size.height - _lip).clamp(0.0, size.height) * p;
    return isTop
        ? Rect.fromLTWH(0, size.height - revealHeight, size.width, revealHeight)
        : Rect.fromLTWH(0, 0, size.width, revealHeight);
  }

  @override
  bool shouldReclip(covariant _UnfoldClipper oldClipper) =>
      oldClipper.progress != progress || oldClipper.isTop != isTop;
}

/// Option rows with default Select's together reveal or unchanged Morph motion.
///
/// Only the visible list passes [stackKey]: the off-stage measuring copy has
/// none, so the same row keys are never used twice. The highlight is one
/// [BeuiMenuHighlight] behind the rows, positioned on [highlight].
class _OptionColumn extends StatelessWidget {
  const _OptionColumn({
    required this.options,
    required this.value,
    required this.active,
    required this.colors,
    required this.clock,
    required this.reduce,
    this.togetherReveal = false,
    this.rovingFocus = false,
    this.activeHasFocus = false,
    this.focusNodeForOption,
    this.stackKey,
    this.rowKeyFor,
    this.highlight,
    this.glide = true,
    required this.onHover,
    required this.onTap,
    this.delayChildrenMs = 50,
  });

  final List<BeuiSelectOption> options;
  final String? value;
  final int active;
  final BeuiColors colors;

  /// Normalized 0..1 enter clock. Null → no stagger (static).
  final double? clock;

  final bool reduce;
  final bool togetherReveal;
  final bool rovingFocus;

  /// Whether the active row stands for the focus that the panel itself holds.
  final bool activeHasFocus;
  final FocusNode? Function(int index)? focusNodeForOption;

  /// Marks the Stack that the highlight and row keys are measured against.
  final GlobalKey? stackKey;

  /// The key of each row's box, looked up by option value.
  final GlobalKey Function(String value)? rowKeyFor;

  /// The active row's rect in the Stack, or null when no row is active.
  final Rect? highlight;

  /// Whether the highlight glides to [highlight] (pointer) or jumps (key).
  final bool glide;

  final ValueChanged<int> onHover;
  final ValueChanged<int> onTap;
  final int delayChildrenMs;

  static const int _windowMs = 600;

  @override
  Widget build(BuildContext context) {
    final c = reduce ? null : clock;
    final list = Padding(
      padding: const EdgeInsets.all(8), // p-2
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < options.length; i++)
            _keyed(i, _wrapReveal(i, c, _row(i))),
        ],
      ),
    );
    final stack = stackKey;
    if (stack == null) return list;
    return Stack(
      key: stack,
      clipBehavior: Clip.none,
      children: [
        BeuiMenuHighlight(rect: highlight, glide: glide, reduce: reduce),
        list,
      ],
    );
  }

  /// Keys the row outside its reveal transform, so the highlight measures the
  /// row's resting place rather than its 4px travel.
  Widget _keyed(int i, Widget child) {
    final key = rowKeyFor?.call(options[i].value);
    return key == null ? child : KeyedSubtree(key: key, child: child);
  }

  Widget _wrapReveal(int i, double? c, Widget row) {
    if (c == null) return row;
    if (togetherReveal) {
      final p = c.clamp(0.0, 1.0);
      return Opacity(
        opacity: p,
        child: Transform.translate(
          key: ValueKey('beui-select-row-reveal-${options[i].value}'),
          offset: Offset(0, reduce ? 0 : -4 * (1 - p)),
          child: row,
        ),
      );
    }
    final start = (delayChildrenMs + i * _staggerMs) / _windowMs;
    const width = _itemDurMs / _windowMs;
    final p = beuiEaseOut.transform(((c - start) / width).clamp(0.0, 1.0));
    Widget child = row;
    final blur = beuiBlurSigma(3) * (1 - p);
    if (blur > 0.05) {
      child = ImageFiltered(
        imageFilter: ImageFilter.blur(
          sigmaX: blur,
          sigmaY: blur,
          tileMode: TileMode.decal,
        ),
        child: child,
      );
    }
    return Opacity(
      opacity: p,
      child: Transform.translate(offset: Offset(0, -6 * (1 - p)), child: child),
    );
  }

  Widget _row(int i) {
    final opt = options[i];
    final isSelected = opt.value == value;
    final isActive = i == active;
    final ink = colors.foreground;
    final row = MouseRegion(
      onEnter: opt.enabled ? (_) => onHover(i) : null,
      cursor: opt.enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: opt.enabled ? () => onTap(i) : null,
        child: Opacity(
          opacity: opt.enabled ? 1 : 0.5,
          // px-3 py-1.5 on an h-8 row. The highlight is drawn by the panel.
          child: Container(
            constraints: const BoxConstraints(minHeight: _rowMinHeight),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              children: [
                if (opt.icon case final icon?) ...[
                  _OptionIcon(icon: icon, color: ink),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child:
                      (togetherReveal ? opt.labelWidget : null) ??
                      Text(
                        opt.label,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14, color: ink),
                      ),
                ),
                // The selection check sits at the end of the row.
                if (isSelected) ...[
                  const SizedBox(width: 8),
                  Icon(LucideIcons.check, size: 14, color: ink),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    Widget result = Semantics(
      label: opt.label,
      button: true,
      enabled: opt.enabled,
      selected: isSelected,
      focusable: activeHasFocus && opt.enabled,
      focused: activeHasFocus && opt.enabled ? isActive : null,
      onTap: opt.enabled ? () => onTap(i) : null,
      child: ExcludeSemantics(child: row),
    );
    if (rovingFocus) {
      result = Focus(
        focusNode: focusNodeForOption?.call(i),
        canRequestFocus: opt.enabled && isActive,
        skipTraversal: !opt.enabled || !isActive,
        child: result,
      );
    }
    return result;
  }
}
