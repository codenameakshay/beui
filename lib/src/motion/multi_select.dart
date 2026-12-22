import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../locale/beui_locale.dart';
import '../overlay/beui_overlay.dart';
import '../theme/beui_colors.dart';
import '../tokens/icons.dart';
import '../tokens/motion.dart';
import '_listbox_panel.dart';
import '_option_filter.dart';
import 'menu/_menu_highlight.dart';

/// English strings of [BeuiMultiSelect], under the `multiSelect` namespace.
/// Override one through `labels`, or app-wide with `BeuiLocaleProvider`.
const _multiSelectMessages = <String, String>{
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
    with TickerProviderStateMixin {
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
      // A focus that arrived by Tab or the keyboard opens at once.
      _setOpen(
        true,
        instant:
            FocusManager.instance.highlightMode ==
            FocusHighlightMode.traditional,
      );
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
    if (restoreFocus) _inputFocus.requestFocus();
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
          Scrollable.ensureVisible(rowContext, duration: Duration.zero);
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
      _multiSelectMessages,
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
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      BeuiMultiSelectValue(placeholder: widget.placeholder),
                      BeuiMultiSelectInput(
                        controller: _controller,
                        focusNode: _inputFocus,
                        onKeyEvent: _onKey,
                        hintText: widget.searchHint,
                      ),
                    ],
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
    final colors = BeuiColors.resolve(context);
    if (state._values.isEmpty && !state._isOpen) {
      return Text(
        placeholder ?? state.translator('valuePlaceholder'),
        style: TextStyle(color: colors.mutedForeground, fontSize: 14),
      );
    }
    if (state._values.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        for (final value in state._values)
          _MultiSelectToken(
            key: ValueKey('beui_multi_select_token_$value'),
            value: value,
            label:
                state.widget.items
                    .where((item) => item.value == value)
                    .firstOrNull
                    ?.label ??
                value,
          ),
      ],
    );
  }
}

class _MultiSelectToken extends StatelessWidget {
  const _MultiSelectToken({
    required this.value,
    required this.label,
    super.key,
  });
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final state = _MultiSelectScope.of(context).state;
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    return AnimatedSize(
      duration: reduce ? Duration.zero : const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      child: Container(
        // h-7 rounded-full px-2.5 text-xs font-medium, the remove button at the
        // end.
        height: 28,
        constraints: const BoxConstraints(maxWidth: 180),
        padding: const EdgeInsets.only(left: 10, right: 4),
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
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: colors.foreground,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            MergeSemantics(
              child: Semantics(
                label: state.translator('removeValue', <String, Object>{
                  'label': label,
                }),
                child: IconButton(
                  onPressed: state.widget.disabled
                      ? null
                      : () {
                          state._removeChip(value);
                        },
                  icon: const Icon(LucideIcons.x, size: 12),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 20,
                    height: 20,
                  ),
                  color: colors.mutedForeground,
                ),
              ),
            ),
          ],
        ),
      ),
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
          style: TextStyle(color: colors.foreground, fontSize: touch ? 16 : 14),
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
            : NotificationListener<ScrollNotification>(
                onNotification: (_) {
                  WidgetsBinding.instance.addPostFrameCallback(
                    (_) => state._scheduleHighlight(),
                  );
                  return false;
                },
                child: Stack(
                  key: stackKey,
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    BeuiMenuHighlight(
                      rect: highlight,
                      glide: glide,
                      reduce: reduce,
                    ),
                    SingleChildScrollView(
                      padding: const EdgeInsets.all(8),
                      child: rows,
                    ),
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
                        child: Text(
                          option.label,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            color: emphasised
                                ? colors.foreground
                                : colors.mutedForeground,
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
