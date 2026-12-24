import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, precisionErrorTolerance, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../locale/beui_locale.dart';
import '../overlay/beui_overlay.dart';
import '../theme/beui_colors.dart';
import '../tokens/icons.dart';
import '../tokens/motion.dart';
import '_engine.dart';
import '_input_modality.dart';
import '_listbox_panel.dart';
import '_option_filter.dart';
import 'menu/_menu_highlight.dart';
import 'micro/_micro_button.dart';

/// English strings of [BeuiMultiSelect], under the `multiSelect` namespace.
/// Override one through `labels`, or app-wide with `BeuiLocaleProvider`.
const beuiMultiSelectMessages = <String, String>{
  'valuePlaceholder': 'Select options',
  'removeValue': 'Remove {label}',
  'inputLabel': 'Search options',
  'inputPlaceholder': 'Search…',
  'listLabel': 'Options',
  'empty': 'No options found.',
};

/// One option displayed by [BeuiMultiSelect].
@immutable
class BeuiMultiSelectOption {
  /// Creates an option with its submitted [value] and visible [label].
  const BeuiMultiSelectOption({
    required this.value,
    required this.label,
    this.keywords = const [],
    this.disabled = false,
    this.leading,
  });

  /// Stable value included in the selected values list.
  final String value;

  /// Human-readable label displayed in the list and token.
  final String label;

  /// Extra searchable text.
  final List<String> keywords;

  /// Whether this option can be selected.
  final bool disabled;

  /// Optional leading content, such as a colored dot or avatar.
  final Widget? leading;
}

/// Searchable multi-select with removable tokens and an anchored option panel.
///
/// Supply [value] and [onChanged] for controlled use, or leave [value] null and
/// seed [defaultValue] for internal state. [open] and [query] follow the same
/// controlled/uncontrolled convention. Selecting an item toggles it without
/// closing the list.
///
/// **Keyboard**: Arrow keys open the list and then move the highlight; Home and
/// End jump to its ends while it is open; Enter toggles the highlighted option
/// (or opens the list); Backspace on an empty search removes the last token.
/// Escape closes only the innermost open layer, through [BeuiOverlay]. Keyboard
/// opens and moves are instant.
class BeuiMultiSelect extends StatefulWidget {
  /// Creates a multi-select over [items].
  const BeuiMultiSelect({
    required this.items,
    this.value,
    this.defaultValue = const [],
    this.onChanged,
    this.open,
    this.defaultOpen = false,
    this.onOpenChanged,
    this.query,
    this.defaultQuery = '',
    this.onQueryChanged,
    this.disabled = false,
    this.placeholder,
    this.searchHint,
    this.emptyLabel,
    this.filter,
    this.labels,
    this.sideOffset = 6,
    this.avoidCollisions = true,
    super.key,
  });

  /// Options in display order.
  final List<BeuiMultiSelectOption> items;

  /// Controlled selected values. When null, [defaultValue] seeds internal state.
  final List<String>? value;

  /// Initial selections in uncontrolled mode.
  final List<String> defaultValue;

  /// Called whenever the selection changes.
  final ValueChanged<List<String>>? onChanged;

  /// Controlled panel visibility.
  final bool? open;

  /// Initial panel visibility in uncontrolled mode.
  final bool defaultOpen;

  /// Called whenever panel visibility changes.
  final ValueChanged<bool>? onOpenChanged;

  /// Controlled search query.
  final String? query;

  /// Initial query in uncontrolled mode.
  final String defaultQuery;

  /// Called whenever the query changes.
  final ValueChanged<String>? onQueryChanged;

  /// Disable the trigger and all selection/removal actions.
  final bool disabled;

  /// Placeholder shown when there are no selected values. Defaults to the
  /// `valuePlaceholder` string.
  final String? placeholder;

  /// Search field hint. Defaults to the `inputPlaceholder` string.
  final String? searchHint;

  /// Status text shown when filtering has no matches. Defaults to the `empty`
  /// string.
  final String? emptyLabel;

  /// Optional custom filter. Receives option, query. Defaults to a subsequence
  /// match over the value, the label and the keywords, the same rule as
  /// [BeuiCombobox].
  final bool Function(BeuiMultiSelectOption option, String query)? filter;

  /// Overrides any built-in string: `valuePlaceholder`, `removeValue` (with
  /// `{label}`), `inputLabel`, `inputPlaceholder`, `listLabel` and `empty`.
  final BeuiMessages? labels;

  /// Gap between the field and the panel at rest, in logical pixels.
  final double sideOffset;

  /// Whether the panel flips above the field when there is more room there.
  final bool avoidCollisions;

  @override
  State<BeuiMultiSelect> createState() => _BeuiMultiSelectState();
}

class _BeuiMultiSelectState extends State<BeuiMultiSelect>
    with BeuiInputModalityAware, TickerProviderStateMixin {
  final LayerLink _link = LayerLink();
  final GlobalKey _triggerKey = GlobalKey();
  final GlobalKey _panelContentKey = GlobalKey();
  final GlobalKey _stackKey = GlobalKey();
  final Map<String, GlobalKey> _rowKeys = <String, GlobalKey>{};
  FocusNode? _lastPrimaryFocus;
  final FocusNode _inputFocus = FocusNode(debugLabel: 'beui_multi_select');
  late final TextEditingController _controller;
  late final BeuiListboxReveal _reveal;
  late List<String> _internalValues;
  late bool _internalOpen;
  late String _internalQuery;
  late BeuiTranslator _translator;
  String? _activeValue;
  bool _glide = false;
  Rect? _highlight;
  double _panelHeight = 0;
  int _focusIntent = 0;
  String _openQuery = '';

  /// The query the highlight was placed under. See [_syncActive].
  String _activeQuery = '';

  /// Whether the change an owner of [BeuiMultiSelect.open] is about to make was
  /// asked for by the keyboard, and so skips the reveal.
  bool _instant = false;
  bool _quietFocus = false;

  bool get _isOpen => widget.open ?? _internalOpen;
  String get _query => widget.query ?? _internalQuery;

  /// The query the list filters by. Closing clears [_query] while the panel is
  /// still folding away, so it keeps the one it was open with.
  String get _listQuery => _isOpen ? _query : _openQuery;
  List<String> get _values => widget.value ?? _internalValues;
  bool get _reduceMotion => MediaQuery.disableAnimationsOf(context);

  /// The translator resolved by the last build, for the parts that build later.
  BeuiTranslator get translator => _translator;

  GlobalKey rowKey(String value) =>
      _rowKeys.putIfAbsent(value, () => GlobalKey());

  List<BeuiMultiSelectOption> get _visibleItems {
    final query = _listQuery;
    return widget.items
        .where(
          (item) =>
              query.trim().isEmpty ||
              (widget.filter?.call(item, query) ??
                  beuiOptionSubsequenceMatch(item.value, query, <String>[
                    item.label,
                    ...item.keywords,
                  ])),
        )
        .toList(growable: false);
  }

  List<String> get _enabledValues => _visibleItems
      .where((item) => !item.disabled)
      .map((item) => item.value)
      .toList(growable: false);

  @override
  void initState() {
    super.initState();
    _internalValues = List<String>.of(widget.defaultValue);
    _internalOpen = widget.defaultOpen;
    _internalQuery = widget.defaultQuery;
    _controller = TextEditingController(text: widget.query ?? _internalQuery);
    _reveal = BeuiListboxReveal(vsync: this, open: _isOpen);
    _lastPrimaryFocus = FocusManager.instance.primaryFocus;
    FocusManager.instance.addListener(_onFocusChanged);
  }

  @override
  void didUpdateWidget(covariant BeuiMultiSelect oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.open != null && widget.open != oldWidget.open) {
      _reveal.run(open: widget.open!, instant: _instant || _reduceMotion);
    }
    _instant = false;
    if (widget.disabled ||
        (oldWidget.open != widget.open && widget.open == false)) {
      _focusIntent++;
    }
    if (widget.disabled && !oldWidget.disabled && _isOpen) {
      // Its owner is told, and may be building now.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.disabled) _setOpen(false);
      });
    }
    final next = widget.query ?? _internalQuery;
    if (_controller.text != next) {
      _controller.value = TextEditingValue(text: next);
    }
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_onFocusChanged);
    _reveal.dispose();
    _controller.dispose();
    _inputFocus.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    final focus = FocusManager.instance.primaryFocus;
    if (focus == _lastPrimaryFocus) return;
    _lastPrimaryFocus = focus;
    if (focus == _inputFocus) {
      final quiet = _quietFocus;
      _quietFocus = false;
      // A focus that arrived by Tab or the keyboard opens at once.
      if (!quiet) _setOpen(true, instant: focusFromKeyboard);
      return;
    }
    if (focus == null || focus is FocusScopeNode) return;
    var inside = false;
    focus.context?.visitAncestorElements((element) {
      inside =
          element == _triggerKey.currentContext ||
          element == _panelContentKey.currentContext;
      return !inside;
    });
    if (!inside) {
      _focusIntent++;
      if (_isOpen) _setOpen(false);
    }
  }

  /// Opens or closes the panel. [instant] skips the reveal, used by keyboard
  /// opens. Closing clears the search and returns focus when [restoreFocus].
  void _setOpen(bool open, {bool restoreFocus = false, bool instant = false}) {
    if (widget.disabled && open) return;
    if (open == _isOpen) {
      if (restoreFocus) _inputFocus.requestFocus();
      return;
    }
    if (widget.open == null) {
      setState(() => _internalOpen = open);
      _reveal.run(open: open, instant: instant || _reduceMotion);
    } else {
      _instant = instant;
    }
    widget.onOpenChanged?.call(open);
    if (open) {
      _syncActive(reset: true);
      _glide = false;
      _scheduleHighlight();
    } else {
      _focusIntent++;
      // The highlight stays on its row while the panel folds away.
      _setQuery('');
    }
    if (restoreFocus) {
      // Coming back to the field after Escape must not open the list again.
      _quietFocus = !open && !_inputFocus.hasFocus;
      _inputFocus.requestFocus();
    }
  }

  void _setQuery(String query) {
    if (widget.query == null) setState(() => _internalQuery = query);
    widget.onQueryChanged?.call(query);
    final effectiveQuery = widget.query ?? query;
    if (_controller.text != effectiveQuery) {
      _controller.value = TextEditingValue(
        text: effectiveQuery,
        selection: TextSelection.collapsed(offset: effectiveQuery.length),
      );
    }
    if (_isOpen) _syncActive();
  }

  /// Resolves the highlight against the visible, enabled rows. [reset] puts it
  /// on the first selection, as opening does, and so does a changed query: a
  /// highlight that outlived its query would take Enter from the row the user is
  /// aiming at.
  void _syncActive({bool reset = false}) {
    final enabled = _enabledValues;
    final query = _listQuery;
    final stale = query != _activeQuery;
    _activeQuery = query;
    _activeValue = reset || stale
        ? beuiRestingActiveOption(
            enabled: enabled,
            selected: _values.firstOrNull,
          )
        : beuiKeptActiveOption(
            current: _activeValue,
            enabled: enabled,
            selected: _values.firstOrNull,
          );
  }

  /// Moves the highlight to [value]. A pointer glides it there; a key jumps it
  /// and keeps the row in view.
  void _setActive(String? value, {required bool glide}) {
    if (value == _activeValue && glide == _glide) return;
    setState(() {
      _activeValue = value;
      _glide = glide;
    });
    _scheduleHighlight(keepInView: !glide);
  }

  /// Measures the highlight once the frame has laid the rows out, and scrolls
  /// the active row into view when [keepInView] is set.
  void _scheduleHighlight({bool keepInView = false, int attempt = 0}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_isOpen) return;
      final active = _activeValue;
      if (keepInView && active != null) {
        final rowContext = _rowKeys[active]?.currentContext;
        if (rowContext != null) {
          beuiMenuReveal(rowContext);
        }
      }
      final key = active == null ? null : _rowKeys[active];
      final next = key == null ? null : beuiMenuRowRect(key, _stackKey);
      if (next == null && key != null && attempt < 6) {
        _scheduleHighlight(keepInView: keepInView, attempt: attempt + 1);
        return;
      }
      if (next != _highlight) setState(() => _highlight = next);
    });
  }

  void _measurePanel() {
    final box =
        _panelContentKey.currentContext?.findRenderObject() as RenderBox?;
    if (box != null &&
        box.hasSize &&
        (box.size.height - _panelHeight).abs() > 0.5) {
      _panelHeight = box.size.height;
      if (mounted) setState(() {});
    }
  }

  void _moveActive(int delta) {
    _setActive(
      beuiSteppedActiveOption(
        current: _activeValue,
        enabled: _enabledValues,
        delta: delta,
      ),
      glide: false,
    );
  }

  void _moveToEdge({required bool last}) {
    _setActive(
      beuiEdgeActiveOption(enabled: _enabledValues, last: last),
      glide: false,
    );
  }

  void _toggleValue(String value) {
    final option = widget.items
        .where((item) => item.value == value)
        .firstOrNull;
    if (widget.disabled || option == null || option.disabled) return;
    final next = _values.contains(value)
        ? _values.where((entry) => entry != value).toList()
        : [..._values, value];
    if (widget.value == null) setState(() => _internalValues = next);
    widget.onChanged?.call(List<String>.unmodifiable(next));
    _setQuery('');
    _inputFocus.requestFocus();
  }

  void _removeChip(String value) {
    final previousFocus = FocusManager.instance.primaryFocus;
    final externalFocus =
        previousFocus != null &&
        previousFocus is! FocusScopeNode &&
        previousFocus != _inputFocus &&
        previousFocus.context
                ?.findAncestorStateOfType<_BeuiMultiSelectState>() !=
            this;
    // Make a same-node owner request observable before scheduling chip focus.
    if (externalFocus) {
      _inputFocus.requestFocus();
      FocusManager.instance.applyFocusChangesIfNeeded();
    }
    final intent = ++_focusIntent;
    _removeValue(value);
    if (!externalFocus && !_isOpen && _inputFocus.hasFocus) _setOpen(true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.disabled || intent != _focusIntent) return;
      final focus = FocusManager.instance.primaryFocus;
      final focusWithinSelect =
          focus?.context?.findAncestorStateOfType<_BeuiMultiSelectState>() ==
          this;
      final removedFocus =
          focus == null || (focus is FocusScopeNode && focus == previousFocus);
      if (!removedFocus && focus != _inputFocus && !focusWithinSelect) {
        return;
      }
      _inputFocus.requestFocus();
    });
  }

  void _removeValue(String value) {
    if (widget.disabled || !_values.contains(value)) return;
    final next = _values.where((entry) => entry != value).toList();
    if (widget.value == null) setState(() => _internalValues = next);
    widget.onChanged?.call(List<String>.unmodifiable(next));
  }

  /// Keys the field's input. Escape is not handled here: [BeuiOverlay] closes
  /// the innermost open layer.
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.backspace &&
        _query.isEmpty &&
        _values.isNotEmpty) {
      _removeValue(_values.last);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowUp) {
      if (!_isOpen) {
        _setOpen(true, instant: true);
      } else {
        _moveActive(key == LogicalKeyboardKey.arrowDown ? 1 : -1);
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.home && _isOpen) {
      _moveToEdge(last: false);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.end && _isOpen) {
      _moveToEdge(last: true);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      // Enter that commits an input-method composition is not a pick.
      if (_controller.value.isComposingRangeValid) {
        return KeyEventResult.ignored;
      }
      if (!_isOpen) {
        _setOpen(true, instant: true);
      } else if (_activeValue != null) {
        _toggleValue(_activeValue!);
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    _translator = BeuiTranslator.of(
      context,
      'multiSelect',
      beuiMultiSelectMessages,
      widget.labels,
    );
    if (_isOpen) {
      _openQuery = _query;
      _syncActive();
    }
    return _MultiSelectScope(
      state: this,
      child: TapRegion(
        groupId: this,
        onTapOutside: (_) {
          _focusIntent++;
          if (_isOpen) _setOpen(false);
        },
        child: BeuiOverlay(
          open: _isOpen,
          onDismiss: () => _setOpen(false, restoreFocus: true),
          barrier: false,
          trapFocus: false,
          barrierBlur: 0,
          enterDuration: const Duration(milliseconds: 240),
          exitDuration: Duration(milliseconds: _reduceMotion ? 80 : 600),
          overlayBuilder: (context, animation, link) => _buildPanel(context),
          child: BeuiMultiSelectTrigger(
            key: _triggerKey,
            link: _link,
            child: Row(
              children: [
                Expanded(
                  child: _MultiSelectFlow(
                    state: this,
                    placeholder: widget.placeholder,
                    input: BeuiMultiSelectInput(
                      controller: _controller,
                      focusNode: _inputFocus,
                      onKeyEvent: _onKey,
                      hintText: widget.searchHint,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  LucideIcons.chevrons_up_down,
                  size: 16,
                  color: BeuiColors.resolve(context).mutedForeground,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPanel(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _measurePanel());
    // The rows exist only once the portal has built them, so measure the
    // highlight again on every panel build.
    _scheduleHighlight();
    return BeuiListboxPanel(
      link: _link,
      reveal: _reveal,
      open: _isOpen,
      reduce: _reduceMotion,
      triggerKey: _triggerKey,
      contentKey: _panelContentKey,
      sideOffset: widget.sideOffset,
      avoidCollisions: widget.avoidCollisions,
      measuredHeight: _panelHeight,
      child: TapRegion(
        groupId: this,
        child: BeuiMultiSelectContent(
          child: BeuiMultiSelectList(
            items: _visibleItems,
            activeIndex: _visibleItems.indexWhere(
              (item) => item.value == _activeValue,
            ),
            emptyLabel: widget.emptyLabel,
            stackKey: _stackKey,
            highlight: _highlight,
            glide: _glide,
            reduce: _reduceMotion,
          ),
        ),
      ),
    );
  }
}

/// Trigger surface for a [BeuiMultiSelect]: a pill that holds the tokens and the
/// search field.
class BeuiMultiSelectTrigger extends StatefulWidget {
  /// Creates a trigger around [child].
  const BeuiMultiSelectTrigger({required this.child, this.link, super.key});

  /// Trigger contents.
  final Widget child;

  /// Optional layer link used by the root's anchored overlay.
  final LayerLink? link;

  @override
  State<BeuiMultiSelectTrigger> createState() => _BeuiMultiSelectTriggerState();
}

class _BeuiMultiSelectTriggerState extends State<BeuiMultiSelectTrigger> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final scope = _MultiSelectScope.of(context);
    final colors = BeuiColors.resolve(context);
    final state = scope.state;
    return CompositedTransformTarget(
      link: widget.link ?? state._link,
      child: MouseRegion(
        onEnter: state.widget.disabled
            ? null
            : (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          // The field inside is the control: it opens the list on its own tap.
          excludeFromSemantics: true,
          onTap: state.widget.disabled
              ? null
              : () {
                  state._setOpen(true);
                  state._inputFocus.requestFocus();
                },
          // The field's ring is listened to on its own, so a focus change
          // repaints it without rebuilding the tokens and the input.
          child: ListenableBuilder(
            listenable: state._inputFocus,
            builder: (context, _) => Opacity(
              opacity: state.widget.disabled ? .5 : 1,
              child: Container(
                constraints: const BoxConstraints(minHeight: 44, minWidth: 208),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  border: Border.all(
                    color: _hovered && !state.widget.disabled
                        ? colors.borderStrong
                        : colors.border,
                  ),
                  // rounded-[22px]: a pill on the 44px field.
                  borderRadius: BorderRadius.circular(22),
                ),
                // focus-within:ring-2 ring-foreground/20, a 2px stroke
                // outside the field.
                // The decoration is always present so the children never
                // re-parent when the ring appears.
                foregroundDecoration: BoxDecoration(
                  border: state._inputFocus.hasFocus
                      ? Border.all(
                          color: colors.foreground.withValues(alpha: .2),
                          width: 2,
                          strokeAlign: BorderSide.strokeAlignOutside,
                        )
                      : null,
                  borderRadius: BorderRadius.circular(22),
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

/// Selected values rendered as removable chips inside [BeuiMultiSelectTrigger].
class BeuiMultiSelectValue extends StatelessWidget {
  /// Creates the token collection and its empty [placeholder].
  const BeuiMultiSelectValue({this.placeholder, super.key});

  /// Text shown when no values are selected. Defaults to the
  /// `valuePlaceholder` string.
  final String? placeholder;

  @override
  Widget build(BuildContext context) {
    final state = _MultiSelectScope.of(context).state;
    return _MultiSelectFlow(
      state: state,
      placeholder: placeholder,
      input: null,
    );
  }
}

/// The chips, the placeholder and the search input on one wrapping line, the
/// way the source's flex-wrap lays them out. A removed chip stays drawn where
/// it was while a wipe takes it away, and the others glide to their new places.
class _MultiSelectFlow extends StatefulWidget {
  const _MultiSelectFlow({
    required this.state,
    required this.placeholder,
    required this.input,
  });

  final _BeuiMultiSelectState state;
  final String? placeholder;
  final Widget? input;

  @override
  State<_MultiSelectFlow> createState() => _MultiSelectFlowState();
}

/// A removed chip that is still being wiped out, drawn where it was.
class _LeavingChip {
  _LeavingChip({
    required this.value,
    required this.label,
    required this.origin,
    required this.size,
  });

  final String value;
  final String label;

  /// Top-left corner, in the flow's coordinates, where the chip was drawn.
  final Offset origin;
  final Size size;
}

class _MultiSelectFlowState extends State<_MultiSelectFlow> {
  final Map<String, GlobalKey> _chipKeys = <String, GlobalKey>{};
  final GlobalKey _inputKey = GlobalKey();
  final GlobalKey _stackKey = GlobalKey();
  final List<_LeavingChip> _leaving = <_LeavingChip>[];
  List<String> _previous = const <String>[];
  bool _built = false;

  String _labelFor(String value) =>
      widget.state.widget.items
          .where((item) => item.value == value)
          .firstOrNull
          ?.label ??
      value;

  /// Finds the chips that [values] drop. They are still laid out where they
  /// were, so their place is read here, before the flow is rebuilt. Under
  /// reduced motion nothing leaves: the chip is removed at once.
  void _collectLeaving(List<String> values, bool reduce) {
    for (final value in _previous) {
      if (values.contains(value)) continue;
      final render = _chipKeys
          .remove(value)
          ?.currentContext
          ?.findRenderObject();
      if (reduce || render is! _RenderFlip || !render.hasSize) {
        continue;
      }
      // Where the chip is drawn now, in the flow's own coordinates.
      final origin = render.place + render.visual;
      _leaving.add(
        _LeavingChip(
          value: value,
          label: _labelFor(value),
          origin: origin,
          size: render.size,
        ),
      );
    }
  }

  void _finishLeaving(_LeavingChip chip) {
    if (!mounted) return;
    setState(() => _leaving.remove(chip));
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final values = state._values;
    // Chips on the first build are already there, so they do not enter.
    final animateIn = _built;
    _built = true;
    _collectLeaving(values, reduce);
    // A value that comes back while its chip is still leaving takes the chip
    // back: the leaving copy goes, and the new chip enters.
    _leaving.removeWhere((chip) => values.contains(chip.value));
    _previous = List<String>.of(values);
    final showPlaceholder = values.isEmpty && !state._isOpen;
    final input = widget.input;
    return Stack(
      key: _stackKey,
      clipBehavior: Clip.none,
      // Passes the field's own width on, so the wrap fills the line. A chip
      // that glides starts where it was drawn, which can lie outside the new
      // line, and hit testing stops at a box's edge. (No LayoutBuilder: it
      // cannot be measured, and dialogs measure their content.)
      fit: StackFit.passthrough,
      children: [
        _ChipLine(
          grow: input != null,
          textDirection: Directionality.of(context),
          children: [
            if (showPlaceholder)
              Text(
                widget.placeholder ?? state.translator('valuePlaceholder'),
                key: const ValueKey('multi-select-placeholder'),
                style: TextStyle(color: colors.mutedForeground, fontSize: 14),
              ),
            for (final value in values)
              _Flip(
                key: _chipKeys.putIfAbsent(value, () => GlobalKey()),
                flow: _stackKey,
                reduce: reduce,
                child: _MultiSelectToken(
                  key: ValueKey('beui_multi_select_token_$value'),
                  value: value,
                  label: _labelFor(value),
                  animateIn: animateIn,
                ),
              ),
            if (input != null)
              _Flip(
                key: _inputKey,
                flow: _stackKey,
                reduce: reduce,
                child: input,
              ),
          ],
        ),
        for (final chip in _leaving)
          Positioned(
            key: ValueKey('beui_multi_select_leaving_${chip.value}'),
            left: chip.origin.dx,
            top: chip.origin.dy,
            child: _LeavingChipView(
              label: chip.label,
              size: chip.size,
              onDone: () => _finishLeaving(chip),
            ),
          ),
      ],
    );
  }
}

/// The source's `flex flex-wrap gap-1.5`. With [grow] the last child is the
/// search field, `min-w-20 flex-1`: it fills what its line has left, and only
/// takes a line of its own when that is less than 80px.
class _ChipLine extends MultiChildRenderObjectWidget {
  const _ChipLine({
    required this.grow,
    required this.textDirection,
    required super.children,
  });

  final bool grow;
  final TextDirection textDirection;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderChipLine(grow, textDirection);

  @override
  void updateRenderObject(BuildContext context, _RenderChipLine renderObject) =>
      renderObject
        ..grow = grow
        ..textDirection = textDirection;
}

class _ChipLineParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderChipLine extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _ChipLineParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _ChipLineParentData> {
  _RenderChipLine(this._grow, this._textDirection);

  static const double _gap = 6;
  static const double _minField = 80;

  bool _grow;
  set grow(bool value) {
    if (_grow == value) return;
    _grow = value;
    markNeedsLayout();
  }

  TextDirection _textDirection;
  set textDirection(TextDirection value) {
    if (_textDirection == value) return;
    _textDirection = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _ChipLineParentData) {
      child.parentData = _ChipLineParentData();
    }
  }

  /// Lays the children out with [lay] and returns the size they need. [place]
  /// is told where each one goes, and the constraints it was laid out with.
  Size _run(
    BoxConstraints constraints,
    ChildLayouter lay, {
    void Function(RenderBox child, BoxConstraints constraints, Offset offset)?
    place,
  }) {
    final max = constraints.maxWidth;
    final lines = <List<(RenderBox, BoxConstraints, Size)>>[[]];
    // Where the line has got to, with the gap before the next child.
    var x = 0.0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      var box = BoxConstraints(maxWidth: max);
      if (_grow && child == lastChild && max.isFinite) {
        final rest = max - x;
        box = BoxConstraints.tightFor(width: rest >= _minField ? rest : max);
      }
      final size = lay(child, box);
      if (x > 0 && x + size.width > max + precisionErrorTolerance) {
        lines.add([]);
        x = 0;
      }
      x += size.width + _gap;
      lines.last.add((child, box, size));
    }
    var width = 0.0;
    var height = 0.0;
    final spans = <(double, double)>[];
    for (final line in lines) {
      if (line.isEmpty) continue;
      if (spans.isNotEmpty) height += _gap;
      var tallest = 0.0;
      var wide = _gap * (line.length - 1);
      for (final (_, _, size) in line) {
        tallest = math.max(tallest, size.height);
        wide += size.width;
      }
      spans.add((height, tallest));
      height += tallest;
      width = math.max(width, wide);
    }
    final total = constraints.constrain(Size(width, height));
    if (place != null) {
      for (final (i, (top, tallest)) in spans.indexed) {
        var start = 0.0;
        for (final (child, box, size) in lines[i]) {
          place(
            child,
            box,
            Offset(
              _textDirection == TextDirection.ltr
                  ? start
                  : total.width - start - size.width,
              top + (tallest - size.height) / 2,
            ),
          );
          start += size.width + _gap;
        }
      }
    }
    return total;
  }

  @override
  void performLayout() => size = _run(
    constraints,
    ChildLayoutHelper.layoutChild,
    place: (child, _, offset) =>
        (child.parentData! as _ChipLineParentData).offset = offset,
  );

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      _run(constraints, ChildLayoutHelper.dryLayoutChild);

  @override
  double? computeDryBaseline(
    BoxConstraints constraints,
    TextBaseline baseline,
  ) {
    double? highest;
    _run(
      constraints,
      ChildLayoutHelper.dryLayoutChild,
      place: (child, box, offset) {
        final own = child.getDryBaseline(box, baseline);
        if (own == null) return;
        highest = math.min(highest ?? double.infinity, own + offset.dy);
      },
    );
    return highest;
  }

  double _widths(double Function(RenderBox child) of, {required bool sum}) {
    var total = 0.0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      final field = _grow && child == lastChild;
      final width = math.max(of(child), field ? _minField : 0.0);
      total = sum
          ? total + (child == firstChild ? 0 : _gap) + width
          : math.max(total, width);
    }
    return total;
  }

  @override
  double computeMinIntrinsicWidth(double height) =>
      _widths((c) => c.getMinIntrinsicWidth(double.infinity), sum: false);

  @override
  double computeMaxIntrinsicWidth(double height) =>
      _widths((c) => c.getMaxIntrinsicWidth(double.infinity), sum: true);

  @override
  double computeMinIntrinsicHeight(double width) =>
      getDryLayout(BoxConstraints(maxWidth: width)).height;

  @override
  double computeMaxIntrinsicHeight(double width) =>
      computeMinIntrinsicHeight(width);

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) =>
      defaultComputeDistanceToHighestActualBaseline(baseline);

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

/// A removed chip, wiped away from its start edge over 160ms on the ease-out,
/// then removed. It takes no taps, focus or semantics while it leaves.
class _LeavingChipView extends StatelessWidget {
  const _LeavingChipView({
    required this.label,
    required this.size,
    required this.onDone,
  });

  final String label;
  final Size size;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return SizedBox(
      width: size.width,
      height: size.height,
      child: MicroTween(
        target: 1,
        from: 0,
        animateOnMount: true,
        motion: const CurvedMotion(Duration(milliseconds: 160), beuiEaseOut),
        onSettled: onDone,
        builder: (context, progress) => ClipPath(
          clipper: _WipeClipper(progress: progress, rtl: rtl),
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: ExcludeFocus(
                child: _ChipBody(
                  label: label,
                  remove: const _RemoveButton(
                    semanticsLabel: '',
                    onRemove: null,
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

/// Keeps the visible part of a leaving chip. The source's
/// `inset(0 0 0 p%)` removes from the left, and the mirror in right-to-left.
/// The clip has the source's 0.5rem corners.
class _WipeClipper extends CustomClipper<Path> {
  const _WipeClipper({required this.progress, required this.rtl});

  final double progress;
  final bool rtl;

  @override
  Path getClip(Size size) {
    final p = progress.clamp(0.0, 1.0);
    final rect = Rect.fromLTRB(
      rtl ? 0 : size.width * p,
      0,
      rtl ? size.width * (1 - p) : size.width,
      size.height,
    );
    return Path()
      ..addRRect(RRect.fromRectAndRadius(rect, const Radius.circular(8)));
  }

  @override
  bool shouldReclip(_WipeClipper oldClipper) =>
      oldClipper.progress != progress || oldClipper.rtl != rtl;
}

/// The enter motion of a chip: opacity 0 to 1 over 180ms on the ease-out, and
/// `translateY(6px) scale(.92)` to rest on the swap spring. Reduced motion keeps
/// a 150ms fade and no movement.
///
/// The shape of this tree never changes, and [animate] is read only on mount,
/// so a chip that was there on the first build does not play its entrance when
/// a later chip is added.
class _EnterMotion extends StatelessWidget {
  const _EnterMotion({
    required this.animate,
    required this.reduce,
    required this.child,
  });

  final bool animate;
  final bool reduce;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MicroTween(
      target: 1,
      from: 0,
      animateOnMount: animate,
      motion: CurvedMotion(
        Duration(milliseconds: reduce ? 150 : 180),
        beuiEaseOut,
      ),
      builder: (context, opacity) => Opacity(
        opacity: opacity.clamp(0.0, 1.0),
        child: MicroTween(
          target: 0,
          from: reduce ? null : 6,
          animateOnMount: animate,
          motion: beuiSpringSwap,
          builder: (context, dy) => Transform.translate(
            offset: Offset(0, dy),
            child: MicroTween(
              target: 1,
              from: reduce ? null : .92,
              animateOnMount: animate,
              motion: beuiSpringSwap,
              builder: (context, scale) =>
                  Transform.scale(scale: scale, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

/// The chip itself: h-7, a `muted` pill with 10px on both sides. The label
/// ellipsizes. The remove button sits 4px into the end padding (`-mr-1`), so
/// no space is left after the X.
class _ChipBody extends StatelessWidget {
  const _ChipBody({required this.label, required this.remove});

  final String label;
  final Widget remove;

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 28),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: colors.muted,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colors.foreground,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 4),
          // The 20px button takes a 16px slot and overflows it by 4px at the
          // end: the -mr-1.
          SizedBox(
            width: 16,
            height: 20,
            child: OverflowBox(
              alignment: AlignmentDirectional.centerStart,
              minWidth: 20,
              maxWidth: 20,
              minHeight: 20,
              maxHeight: 20,
              child: remove,
            ),
          ),
        ],
      ),
    );
  }
}

class _MultiSelectToken extends StatelessWidget {
  const _MultiSelectToken({
    required this.value,
    required this.label,
    required this.animateIn,
    super.key,
  });

  final String value;
  final String label;
  final bool animateIn;

  @override
  Widget build(BuildContext context) {
    final state = _MultiSelectScope.of(context).state;
    final reduce = MediaQuery.disableAnimationsOf(context);
    return _EnterMotion(
      animate: animateIn,
      reduce: reduce,
      child: _ChipBody(
        label: label,
        remove: _RemoveButton(
          semanticsLabel: state.translator('removeValue', <String, Object>{
            'label': label,
          }),
          onRemove: state.widget.disabled
              ? null
              : () => state._removeChip(value),
        ),
      ),
    );
  }
}

/// The round remove button on a chip: 20px, with a muted X of 12px. On hover
/// it fills with foreground at 10% and the X turns foreground, both over 150ms.
/// A 2px ring shows for keyboard focus only. Enter and Space remove.
class _RemoveButton extends StatefulWidget {
  const _RemoveButton({required this.semanticsLabel, required this.onRemove});

  /// Spoken name of the button, such as "Remove Design".
  final String semanticsLabel;

  /// Removes the chip. Null disables the button.
  final VoidCallback? onRemove;

  @override
  State<_RemoveButton> createState() => _RemoveButtonState();
}

class _RemoveButtonState extends State<_RemoveButton>
    with BeuiInputModalityAware {
  // transition-colors uses the source's default ease.
  static const Cubic _curve = Cubic(0.4, 0, 0.2, 1);

  bool _hovered = false;
  bool _focused = false;

  @override
  void onModalityChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final enabled = widget.onRemove != null;
    final hovered = _hovered && enabled;
    // focus-visible: the ring shows for keyboard focus only.
    final ring = _focused && focusFromKeyboard;
    final fill = colors.foreground.withValues(alpha: hovered ? .1 : 0);
    final glyph = hovered ? colors.foreground : colors.mutedForeground;
    return Semantics(
      // A container of its own, so its label is not merged into the field's
      // even when it has no tap action (disabled).
      container: true,
      button: true,
      enabled: enabled,
      label: widget.semanticsLabel,
      onTap: widget.onRemove,
      child: ExcludeSemantics(
        child: MouseRegion(
          cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
          onEnter: enabled ? (_) => setState(() => _hovered = true) : null,
          onExit: (_) => setState(() => _hovered = false),
          child: Focus(
            canRequestFocus: enabled,
            onFocusChange: (focused) => setState(() => _focused = focused),
            onKeyEvent: (node, event) {
              final onRemove = widget.onRemove;
              if (onRemove == null || event is! KeyDownEvent) {
                return KeyEventResult.ignored;
              }
              final key = event.logicalKey;
              if (key == LogicalKeyboardKey.enter ||
                  key == LogicalKeyboardKey.numpadEnter ||
                  key == LogicalKeyboardKey.space) {
                onRemove();
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onRemove,
              child: Container(
                width: 20,
                height: 20,
                foregroundDecoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: ring
                      ? Border.all(
                          color: colors.ring,
                          width: 2,
                          strokeAlign: BorderSide.strokeAlignOutside,
                        )
                      : null,
                ),
                // The fill and the X colour are each tweened to their target,
                // so a hover animates from wherever the last one stopped.
                child: TweenAnimationBuilder<Color?>(
                  tween: ColorTween(end: fill),
                  duration: const Duration(milliseconds: 150),
                  curve: _curve,
                  builder: (context, fillColor, _) =>
                      TweenAnimationBuilder<Color?>(
                        tween: ColorTween(end: glyph),
                        duration: const Duration(milliseconds: 150),
                        curve: _curve,
                        builder: (context, glyphColor, _) => DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: fillColor,
                          ),
                          child: Center(
                            child: Icon(
                              LucideIcons.x,
                              size: 12,
                              color: glyphColor,
                            ),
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
}

/// Glides its child from where it was in its flow to where the layout now puts
/// it, on the layout spring. A child that was not laid out before does not
/// move. Under reduced motion it jumps.
///
/// The offset is applied in paint, so a move shows in the frame it happens in.
class _Flip extends StatefulWidget {
  const _Flip({
    required this.flow,
    required this.reduce,
    required this.child,
    super.key,
  });

  /// Marks the flow that places are measured in.
  final GlobalKey flow;

  final bool reduce;
  final Widget child;

  @override
  State<_Flip> createState() => _FlipState();
}

class _FlipState extends State<_Flip> with TickerProviderStateMixin {
  late final SingleMotionController _x;
  late final SingleMotionController _y;
  _RenderFlip? _render;
  Offset? _pending;
  bool _scheduled = false;

  @override
  void initState() {
    super.initState();
    _x = SingleMotionController(
      motion: beuiSpringLayout,
      vsync: this,
      initialValue: 0,
    );
    _y = SingleMotionController(
      motion: beuiSpringLayout,
      vsync: this,
      initialValue: 0,
    );
    _x.addListener(_onTick);
    _y.addListener(_onTick);
  }

  @override
  void dispose() {
    _x.dispose();
    _y.dispose();
    super.dispose();
  }

  void _onTick() => _render?.setVisual(Offset(_x.value, _y.value));

  /// Starts a glide from [start]. Runs after the frame, since the controllers
  /// cannot change while the frame is painted.
  void _onMoved(Offset start) {
    _pending = start;
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      final from = _pending;
      _pending = null;
      if (!mounted || from == null) return;
      _x.value = from.dx;
      _y.value = from.dy;
      if (from == Offset.zero) return;
      _x.animateTo(0).ignore();
      _y.animateTo(0).ignore();
    });
  }

  @override
  Widget build(BuildContext context) =>
      _FlipBox(state: this, reduce: widget.reduce, child: widget.child);
}

class _FlipBox extends SingleChildRenderObjectWidget {
  const _FlipBox({
    required this.state,
    required this.reduce,
    required super.child,
  });

  final _FlipState state;
  final bool reduce;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderFlip(state, reduce);

  @override
  void updateRenderObject(BuildContext context, _RenderFlip renderObject) {
    renderObject.reduce = reduce;
  }
}

class _RenderFlip extends RenderProxyBox {
  _RenderFlip(this._owner, this._reduce);

  final _FlipState _owner;
  bool _reduce;

  /// The offset this box is drawn at, beyond its layout place.
  Offset visual = Offset.zero;

  /// Where this box sat in the flow, without [visual], when last painted.
  Offset? _last;

  set reduce(bool value) {
    if (_reduce == value) return;
    _reduce = value;
    markNeedsPaint();
  }

  void setVisual(Offset value) {
    if (value == visual) return;
    visual = value;
    markNeedsPaint();
    // The semantics rectangles of the chip's controls are measured through
    // this offset, so a glide must refresh them as well.
    markNeedsSemanticsUpdate();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _owner._render = this;
  }

  @override
  void detach() {
    if (_owner._render == this) _owner._render = null;
    super.detach();
  }

  /// The box's place in the flow, without its own [visual] offset. Never its
  /// place on screen: scrolling the page moves that, and is not a re-flow.
  Offset get place => localToGlobal(
    Offset.zero,
    ancestor: _owner.widget.flow.currentContext?.findRenderObject(),
  );

  @override
  void paint(PaintingContext context, Offset offset) {
    final now = place;
    final last = _last;
    _last = now;
    if (_reduce) {
      if (visual != Offset.zero) {
        visual = Offset.zero;
        markNeedsSemanticsUpdate();
        _owner._onMoved(Offset.zero);
      }
    } else if (last != null && (now - last).distance > .5) {
      // Drawn where it was last frame, then glides to its new place.
      final start = last + visual - now;
      visual = start;
      markNeedsSemanticsUpdate();
      _owner._onMoved(start);
    }
    final child = this.child;
    if (child != null) context.paintChild(child, offset + visual);
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    transform.translateByDouble(visual.dx, visual.dy, 0, 1);
  }

  /// Hits the child where it is drawn, not where it is laid out.
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final child = this.child;
    if (child == null) return false;
    return result.addWithPaintOffset(
      offset: visual,
      position: position,
      hitTest: (result, position) => child.hitTest(result, position: position),
    );
  }
}

/// Search input with combobox semantics and keyboard interaction.
class BeuiMultiSelectInput extends StatelessWidget {
  /// Creates the search field.
  const BeuiMultiSelectInput({
    this.controller,
    this.focusNode,
    this.onKeyEvent,
    this.hintText,
    this.showIcon = false,
    super.key,
  });

  /// Optional text controller; the root supplies its controlled controller.
  final TextEditingController? controller;

  /// Optional focus node.
  final FocusNode? focusNode;

  /// Keyboard handler.
  final FocusOnKeyEventCallback? onKeyEvent;

  /// Hint shown while no text is entered. Defaults to the `inputPlaceholder`
  /// string.
  final String? hintText;

  /// Whether to show a search glyph.
  final bool showIcon;

  @override
  Widget build(BuildContext context) {
    final state = _MultiSelectScope.of(context).state;
    final colors = BeuiColors.resolve(context);
    // Text stays 16px on touch so focusing the field does not zoom or reflow.
    final touch =
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.android;
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 48, maxWidth: 190),
      child: Focus(
        skipTraversal: true,
        onKeyEvent: onKeyEvent,
        includeSemantics: false,
        // One node: the name, the text and whether the list is open.
        child: MergeSemantics(
          child: Semantics(
            label: state.translator('inputLabel'),
            expanded: state._isOpen,
            child: TextField(
              groupId: state,
              controller: controller ?? state._controller,
              focusNode: focusNode ?? state._inputFocus,
              enabled: !state.widget.disabled,
              onTap: () => state._setOpen(true),
              onChanged: (query) {
                state._setQuery(query);
                if (!state._isOpen) state._setOpen(true);
              },
              textInputAction: TextInputAction.search,
              autocorrect: false,
              enableSuggestions: false,
              style: TextStyle(
                color: colors.foreground,
                fontSize: touch ? 16 : 14,
              ),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                contentPadding: EdgeInsets.zero,
                hintText: state._values.isEmpty
                    ? (hintText ?? state.translator('inputPlaceholder'))
                    : '',
                hintStyle: TextStyle(color: colors.mutedForeground),
                prefixIcon: showIcon
                    ? const Icon(LucideIcons.search, size: 14)
                    : null,
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 20,
                  minHeight: 20,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The panel's content wrapper. The anchored, revealed panel is provided by
/// [BeuiMultiSelect]; this widget only passes its [child] through.
class BeuiMultiSelectContent extends StatelessWidget {
  /// Creates a content wrapper around [child].
  const BeuiMultiSelectContent({required this.child, super.key});

  /// Panel content.
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// Scrollable, multi-select option list: `p-2` padding, 256px at most, with the
/// highlight gliding behind the rows.
class BeuiMultiSelectList extends StatelessWidget {
  /// Creates a list for [items].
  const BeuiMultiSelectList({
    required this.items,
    this.activeIndex = -1,
    this.emptyLabel,
    this.ariaLabel,
    this.stackKey,
    this.highlight,
    this.glide = false,
    this.reduce = false,
    super.key,
  });

  /// Options to show.
  final List<BeuiMultiSelectOption> items;

  /// Keyboard-highlighted row, as an index into [items].
  final int activeIndex;

  /// Empty search result message. Defaults to the `empty` string.
  final String? emptyLabel;

  /// Accessible name. Defaults to the `listLabel` string.
  final String? ariaLabel;

  /// Marks the stack the highlight is measured in.
  final GlobalKey? stackKey;

  /// The highlight rect in that stack, or null for none.
  final Rect? highlight;

  /// Whether the highlight glides to [highlight] or jumps.
  final bool glide;

  /// Reduced motion: the highlight jumps.
  final bool reduce;

  @override
  Widget build(BuildContext context) {
    final state = _MultiSelectScope.of(context).state;
    final t = state.translator;
    // The listbox exists even with no matches, as upstream's does; the empty
    // message sits inside it.
    final empty = Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 32),
        child: Center(
          child: Text(
            emptyLabel ?? t('empty'),
            style: TextStyle(
              fontSize: 14,
              color: BeuiColors.resolve(context).mutedForeground,
            ),
          ),
        ),
      ),
    );
    final rows = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < items.length; i++)
          BeuiMultiSelectItem(
            option: items[i],
            active: i == activeIndex,
            selected: state._values.contains(items[i].value),
            onSelect: state._toggleValue,
          ),
      ],
    );
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: ariaLabel ?? t('listLabel'),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 256),
        child: items.isEmpty
            ? empty
            // The highlight scrolls with its row.
            : SingleChildScrollView(
                padding: const EdgeInsets.all(8),
                child: Stack(
                  key: stackKey,
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    BeuiMenuHighlight(
                      rect: highlight,
                      glide: glide,
                      reduce: reduce,
                    ),
                    rows,
                  ],
                ),
              ),
      ),
    );
  }
}

/// Selectable row used by [BeuiMultiSelectList].
class BeuiMultiSelectItem extends StatefulWidget {
  /// Creates an item row.
  const BeuiMultiSelectItem({
    required this.option,
    this.active = false,
    this.selected = false,
    this.onSelect,
    super.key,
  });

  /// Option represented by this row.
  final BeuiMultiSelectOption option;

  /// Whether keyboard navigation highlights this item.
  final bool active;

  /// Whether this item is selected.
  final bool selected;

  /// Optional selection callback. Defaults to the enclosing multi-select.
  final ValueChanged<String>? onSelect;

  @override
  State<BeuiMultiSelectItem> createState() => _BeuiMultiSelectItemState();
}

class _BeuiMultiSelectItemState extends State<BeuiMultiSelectItem> {
  @override
  Widget build(BuildContext context) {
    final state = _MultiSelectScope.of(context).state;
    final colors = BeuiColors.resolve(context);
    final option = widget.option;
    final selected = widget.selected;
    final reduce = state._reduceMotion;
    final emphasised = widget.active || selected;
    void pick() => (widget.onSelect ?? state._toggleValue)(option.value);

    return Semantics(
      button: true,
      selected: selected,
      enabled: !option.disabled,
      label: option.label,
      onTap: option.disabled ? null : pick,
      child: ExcludeSemantics(
        child: MouseRegion(
          onHover: option.disabled
              ? null
              : (_) => state._setActive(option.value, glide: true),
          cursor: option.disabled
              ? SystemMouseCursors.basic
              : SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: option.disabled ? null : pick,
            child: Opacity(
              opacity: option.disabled ? .45 : 1,
              child: KeyedSubtree(
                key: state.rowKey(option.value),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 32),
                  // px-3 py-1.5 on a 32px row.
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      if (option.leading != null) ...[
                        option.leading!,
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        // A pointer glides the highlight, so the colour fades
                        // over 150ms. A key moves it at once.
                        child: AnimatedDefaultTextStyle(
                          duration: Duration(
                            milliseconds: state._glide ? 150 : 0,
                          ),
                          curve: beuiEaseOut,
                          style: DefaultTextStyle.of(context).style.merge(
                            TextStyle(
                              fontSize: 14,
                              color: emphasised
                                  ? colors.foreground
                                  : colors.mutedForeground,
                            ),
                          ),
                          child: Text(
                            option.label,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      // The selection check sits at the end of the row.
                      SizedBox(
                        width: 20,
                        height: 20,
                        child: AnimatedOpacity(
                          opacity: selected ? 1 : 0,
                          duration: Duration(milliseconds: reduce ? 0 : 140),
                          curve: beuiEaseOut,
                          child: AnimatedScale(
                            scale: selected ? 1 : .82,
                            duration: Duration(milliseconds: reduce ? 0 : 140),
                            curve: beuiEaseOut,
                            child: Center(
                              child: Icon(
                                LucideIcons.check,
                                size: 16,
                                color: colors.foreground,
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
    );
  }
}

class _MultiSelectScope extends InheritedWidget {
  const _MultiSelectScope({required this.state, required super.child});
  final _BeuiMultiSelectState state;

  static _MultiSelectScope of(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<_MultiSelectScope>();
    assert(
      scope != null,
      'Multi-select parts must be used inside BeuiMultiSelect',
    );
    return scope!;
  }

  @override
  bool updateShouldNotify(_MultiSelectScope oldWidget) =>
      oldWidget.state != state;
}
