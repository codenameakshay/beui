import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, listEquals, mapEquals, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../locale/beui_locale.dart';
import '../overlay/beui_overlay.dart';
import '../sound/sound_provider.dart';
import '../sound/sounds.dart';
import '../theme/beui_colors.dart';
import '../tokens/icons.dart';
import '../tokens/motion.dart';
import '_input_modality.dart';
import '_listbox_panel.dart';
import '_option_filter.dart';
import 'menu/_menu_highlight.dart';

/// English strings of [BeuiCombobox], under the `combobox` namespace. Override
/// one through `labels`, or app-wide with `BeuiLocaleProvider`.
const beuiComboboxMessages = <String, String>{
  'valuePlaceholder': 'Select an option',
  'inputLabel': 'Search options',
  'inputPlaceholder': 'Search…',
  'listLabel': 'Options',
  'empty': 'No options found.',
};

/// Search matcher used by [BeuiCombobox].
typedef BeuiComboboxFilter =
    bool Function(String value, String query, List<String> keywords);

/// Default source-compatible filter: a trimmed query must be a subsequence of
/// the option value, label, or keywords (case-insensitive). Shared with
/// [BeuiMultiSelect].
bool beuiComboboxSubsequenceFilter(
  String value,
  String query,
  List<String> keywords,
) => beuiOptionSubsequenceMatch(value, query, keywords);

/// Searchable, grouped picker with a morphing anchored panel.
///
/// Compose [trigger] from [BeuiComboboxTrigger] and [BeuiComboboxInput], and
/// compose [content] from [BeuiComboboxContent], [BeuiComboboxList], and
/// [BeuiComboboxItem] (optionally grouped with [BeuiComboboxGroup]). Value,
/// open state, and query are independently controlled when their respective
/// arguments are supplied; otherwise each is initialized from its default and
/// managed internally.
///
/// **Keyboard**: Arrow keys open the list and then move the highlight; Home and
/// End jump to its ends while it is open; Enter picks the highlighted option
/// (or opens the list). Escape closes only the innermost open layer, through
/// [BeuiOverlay]. Tab closes the list and moves on. Closing a list by picking
/// or by Escape returns focus to the field. Keyboard opens and moves are instant.
class BeuiCombobox extends StatefulWidget {
  /// Creates a searchable combobox.
  const BeuiCombobox({
    required this.trigger,
    required this.content,
    this.value,
    this.defaultValue,
    this.onValueChange,
    this.open,
    this.defaultOpen = false,
    this.onOpenChange,
    this.query,
    this.defaultQuery = '',
    this.onQueryChange,
    this.filter = beuiComboboxSubsequenceFilter,
    this.disabled = false,
    this.sound = false,
    this.labels,
    this.width,
    super.key,
  });

  /// Trigger subtree, conventionally [BeuiComboboxTrigger].
  final Widget trigger;

  /// Portalled content subtree, conventionally [BeuiComboboxContent].
  final Widget content;

  /// Controlled selected value; null enables internal state.
  final String? value;

  /// Initial selected value for uncontrolled use.
  final String? defaultValue;

  /// Called after an item is selected.
  final ValueChanged<String>? onValueChange;

  /// Controlled visibility; null enables internal state.
  final bool? open;

  /// Initial visibility for uncontrolled use.
  final bool defaultOpen;

  /// Called when requested visibility changes.
  final ValueChanged<bool>? onOpenChange;

  /// Controlled search text; null enables internal state.
  final String? query;

  /// Initial search text for uncontrolled use.
  final String defaultQuery;

  /// Called when search text changes.
  final ValueChanged<String>? onQueryChange;

  /// Predicate called with value and [label, ...keywords].
  final BeuiComboboxFilter filter;

  /// Disables interaction.
  final bool disabled;

  /// Plays the open and close swishes, and a select sound on a pick. Off by
  /// default; a [BeuiSoundProvider] can mute it app-wide.
  final bool sound;

  /// Overrides any built-in string: `valuePlaceholder`, `inputLabel`,
  /// `inputPlaceholder`, `listLabel` and `empty`.
  final BeuiMessages? labels;

  /// Optional panel width. Defaults to the trigger width.
  final double? width;

  @override
  State<BeuiCombobox> createState() => _BeuiComboboxState();
}

class _BeuiComboboxState extends State<BeuiCombobox>
    with BeuiInputModalityAware, TickerProviderStateMixin {
  final FocusNode _inputFocus = FocusNode(debugLabel: 'beui_combobox_input');
  final TextEditingController _inputController = TextEditingController();
  final GlobalKey _triggerKey = GlobalKey();
  final GlobalKey _panelContentKey = GlobalKey();
  final GlobalKey _stackKey = GlobalKey();
  final Map<String, GlobalKey> _rowKeys = <String, GlobalKey>{};
  final Map<String, _ComboboxOption> _items = <String, _ComboboxOption>{};
  final Map<String, Set<Object>> _registrants = <String, Set<Object>>{};
  late final BeuiListboxReveal _reveal;
  String? _internalValue;
  String _internalQuery = '';
  late String _openQuery;
  bool _internalOpen = false;
  String? _activeValue;
  bool _glide = false;
  Rect? _highlight;
  double _panelHeight = 0;
  bool _registrationRefreshScheduled = false;
  int _revision = 0;

  /// Marks the hidden copy of the options.
  final GlobalKey _measureKey = GlobalKey();

  /// The query the highlight was placed under. See [_syncActive].
  String _activeQuery = '';

  /// Whether the change an owner of [BeuiCombobox.open] is about to make was
  /// asked for by the keyboard, and so skips the reveal.
  bool _instant = false;

  String? get _value => widget.value ?? _internalValue;
  String get _query => widget.query ?? _internalQuery;
  String get _listQuery => _open ? _query : _openQuery;
  bool get _open => widget.open ?? _internalOpen;

  List<_ComboboxOption> get _visibleItems => _items.values
      .where(
        (item) => widget.filter(item.value, _listQuery, <String>[
          item.label,
          ...item.keywords,
        ]),
      )
      .toList();

  List<_ComboboxOption> get _enabledItems =>
      _visibleItems.where((item) => !item.disabled).toList();

  List<String> get _enabledValues =>
      _enabledItems.map((item) => item.value).toList();

  GlobalKey _rowKey(String value) =>
      _rowKeys.putIfAbsent(value, () => GlobalKey());

  @override
  void initState() {
    super.initState();
    _internalValue = widget.defaultValue;
    _internalQuery = widget.defaultQuery;
    _internalOpen = widget.defaultOpen;
    _openQuery = _query;
    _reveal = BeuiListboxReveal(vsync: this, open: _open);
    _inputFocus.addListener(_onInputFocusChanged);
    // An open list is driven from the field, whoever opened it.
    if (_open) _focusField();
  }

  @override
  void didUpdateWidget(covariant BeuiCombobox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.open != null && widget.open != oldWidget.open) {
      _reveal.run(
        open: widget.open!,
        instant: _instant || MediaQuery.disableAnimationsOf(context),
      );
      if (widget.open! && !_inputFocus.hasFocus) _focusField();
    }
    _instant = false;
    _scheduleOrder();
  }

  @override
  void dispose() {
    _inputFocus.removeListener(_onInputFocusChanged);
    _reveal.dispose();
    _inputFocus.dispose();
    _inputController.dispose();
    super.dispose();
  }

  /// Closing when focus leaves the field covers Tab and a tap outside: the list
  /// is not focusable, so focus only ever leaves to somewhere else.
  void _onInputFocusChanged() {
    if (!_inputFocus.hasFocus && _open) _setOpen(false);
  }

  void _focusField() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _inputFocus.requestFocus();
    });
  }

  void _setQuery(String next) {
    if (widget.query == null) setState(() => _internalQuery = next);
    widget.onQueryChange?.call(next);
    final text = _open ? _query : (_items[_value]?.label ?? '');
    _inputController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    if (_open) _syncActive();
  }

  /// Opens or closes the list. A pick passes [quiet] so its own sound is the
  /// only one. [instant] skips the reveal, used by keyboard opens.
  void _setOpen(
    bool next, {
    bool restoreFocus = false,
    bool quiet = false,
    bool instant = false,
  }) {
    if (widget.disabled && next) return;
    if (next == _open) {
      if (restoreFocus) _focusField();
      return;
    }
    if (!quiet) {
      beuiPlaySound(
        context,
        next ? BeuiSounds.open : BeuiSounds.close,
        enabled: widget.sound,
      );
    }
    if (widget.open == null) {
      setState(() => _internalOpen = next);
      _reveal.run(
        open: next,
        instant: instant || MediaQuery.disableAnimationsOf(context),
      );
    } else {
      _instant = instant;
    }
    widget.onOpenChange?.call(next);
    if (next) {
      _syncActive(reset: true);
      _glide = false;
      if (!_inputFocus.hasFocus) _focusField();
      _scheduleHighlight();
    } else {
      // The highlight stays on its row while the panel folds away.
      _setQuery('');
      if (restoreFocus) _focusField();
    }
  }

  void _register(_ComboboxOption item, Object owner) {
    _registrants.putIfAbsent(item.value, () => <Object>{}).add(owner);
    final old = _items[item.value];
    if (old != null &&
        old.label == item.label &&
        old.disabled == item.disabled &&
        old.keywords.join('\u0000') == item.keywords.join('\u0000')) {
      return;
    }
    _items[item.value] = item;
    _scheduleRefresh();
  }

  /// Shows a change in the options once this frame is done.
  void _scheduleRefresh() {
    if (_registrationRefreshScheduled) return;
    _registrationRefreshScheduled = true;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        _registrationRefreshScheduled = false;
        if (!mounted) return;
        if (!_open) {
          final label = _items[_value]?.label ?? '';
          _inputController.value = TextEditingValue(
            text: label,
            selection: TextSelection.collapsed(offset: label.length),
          );
        }
        _syncOrder();
        setState(() => _revision++);
      })
      ..ensureVisualUpdate();
  }

  void _scheduleOrder() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _syncOrder()) setState(() => _revision++);
    });
  }

  /// Puts the options in the order they are shown, which the keys follow. They
  /// register in the order they were built, so a list that was sorted again, or
  /// got a row in the middle, does not match. True when that changed something.
  bool _syncOrder() {
    final shown = <String, _ComboboxOption>{};
    void visit(Element element) {
      if (element is StatefulElement &&
          element.state is _BeuiComboboxItemState) {
        final value = (element.state as _BeuiComboboxItemState).widget.value;
        if (_items[value] case final option?) shown[value] = option;
        return;
      }
      element.visitChildren(visit);
    }

    (_measureKey.currentContext as Element?)?.visitChildren(visit);
    for (final entry in _items.entries) {
      shown.putIfAbsent(entry.key, () => entry.value);
    }
    if (listEquals(shown.keys.toList(), _items.keys.toList())) return false;
    _items
      ..clear()
      ..addAll(shown);
    return true;
  }

  void _unregister(String value, Object owner) {
    final owners = _registrants[value];
    owners?.remove(owner);
    if (owners != null && owners.isNotEmpty) return;
    _registrants.remove(value);
    _items.remove(value);
    if (!mounted) return;
    if (_activeValue == value) _syncActive();
    _scheduleRefresh();
  }

  /// Resolves the highlight against the visible, enabled rows. [reset] puts it
  /// back on the selection, as opening does; otherwise it is kept if it still
  /// can be picked. A changed query always resets it: a highlight that outlived
  /// its query would take Enter from the row the user is aiming at.
  void _syncActive({bool reset = false}) {
    final enabled = _enabledValues;
    final query = _listQuery;
    final stale = query != _activeQuery;
    _activeQuery = query;
    _activeValue = reset || stale
        ? beuiRestingActiveOption(enabled: enabled, selected: _value)
        : beuiKeptActiveOption(
            current: _activeValue,
            enabled: enabled,
            selected: _value,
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
      if (!mounted || !_open) return;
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

  void _select(String value) {
    final option = _items[value];
    if (widget.disabled || option == null || option.disabled) return;
    if (widget.value == null) setState(() => _internalValue = value);
    widget.onValueChange?.call(value);
    beuiPlaySound(context, BeuiSounds.select, enabled: widget.sound);
    _setOpen(false, restoreFocus: true, quiet: true);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowUp) {
      if (!_open) {
        _setOpen(true, instant: true);
      } else {
        _moveActive(key == LogicalKeyboardKey.arrowDown ? 1 : -1);
      }
      return KeyEventResult.handled;
    } else if (_open && key == LogicalKeyboardKey.home) {
      _moveToEdge(last: false);
      return KeyEventResult.handled;
    } else if (_open && key == LogicalKeyboardKey.end) {
      _moveToEdge(last: true);
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      // Enter that commits an input-method composition is not a pick.
      if (_inputController.value.isComposingRangeValid) {
        return KeyEventResult.ignored;
      }
      if (_open && _activeValue != null) {
        _select(_activeValue!);
      } else {
        _setOpen(true, instant: true);
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final t = BeuiTranslator.of(
      context,
      'combobox',
      beuiComboboxMessages,
      widget.labels,
    );
    if (_open) {
      _openQuery = _query;
      _syncActive();
    }
    final scope = _ComboboxScope(
      state: this,
      query: _query,
      listQuery: _listQuery,
      value: _value,
      open: _open,
      disabled: widget.disabled,
      revision: _revision,
      activeValue: _activeValue,
      glide: _glide,
      highlight: _highlight,
      reduce: reduce,
      colors: colors,
      t: t,
    );

    return _ComboboxScopeProvider(
      scope: scope,
      child: TapRegion(
        groupId: this,
        onTapOutside: (_) {
          if (_open) _setOpen(false);
        },
        child: BeuiOverlay(
          open: _open,
          barrier: false,
          trapFocus: false,
          onDismiss: () => _setOpen(false, restoreFocus: true),
          enterDuration: Duration(milliseconds: reduce ? 80 : 240),
          exitDuration: Duration(milliseconds: reduce ? 80 : 600),
          overlayBuilder: (context, animation, link) =>
              _buildPanel(context, link),
          child: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              Focus(
                onKeyEvent: _onKey,
                includeSemantics: false,
                onFocusChange: (focused) {
                  if (focused && !_open) {
                    // A focus that arrived by Tab or the keyboard opens at once.
                    _setOpen(true, instant: focusFromKeyboard);
                  }
                },
                child: KeyedSubtree(key: _triggerKey, child: widget.trigger),
              ),
              // Items register while the list is closed too, so the selected
              // label shows before the first open. This copy takes no keys.
              Positioned(
                left: 0,
                top: 0,
                child: Offstage(
                  key: _measureKey,
                  child: ExcludeSemantics(
                    child: _ComboboxScopeProvider(
                      scope: scope.asMeasuring(),
                      child: SizedBox(
                        width: _measureWidth(),
                        child: widget.content,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  double _measureWidth() {
    if (widget.width != null) return widget.width!;
    final box = _triggerKey.currentContext?.findRenderObject() as RenderBox?;
    return box != null && box.hasSize ? box.size.width : 240;
  }

  Widget _buildPanel(BuildContext context, LayerLink link) {
    final settings = widget.content is BeuiComboboxContent
        ? widget.content as BeuiComboboxContent
        : null;
    WidgetsBinding.instance.addPostFrameCallback((_) => _measurePanel());
    // The rows exist only once the portal has built them, so measure the
    // highlight again on every panel build.
    _scheduleHighlight();
    return BeuiListboxPanel(
      link: link,
      reveal: _reveal,
      open: _open,
      reduce: MediaQuery.disableAnimationsOf(context),
      triggerKey: _triggerKey,
      contentKey: _panelContentKey,
      width: widget.width,
      measuredHeight: _panelHeight,
      side: settings?.side == BeuiComboboxSide.top
          ? BeuiListboxSide.top
          : BeuiListboxSide.bottom,
      align: switch (settings?.align ?? BeuiComboboxAlign.start) {
        BeuiComboboxAlign.start => BeuiListboxAlign.start,
        BeuiComboboxAlign.center => BeuiListboxAlign.center,
        BeuiComboboxAlign.end => BeuiListboxAlign.end,
      },
      sideOffset: settings?.sideOffset ?? 6,
      avoidCollisions: settings?.avoidCollisions ?? true,
      child: TapRegion(groupId: this, child: widget.content),
    );
  }
}

/// Keys an option's row so the highlight can find it. The hidden measuring copy
/// takes no key: a key may only be used once in the tree.
Widget _keyedRow(_ComboboxScope scope, String value, Widget row) {
  if (scope.measuring) return row;
  return KeyedSubtree(key: scope.state._rowKey(value), child: row);
}

@immutable
class _ComboboxOption {
  const _ComboboxOption({
    required this.value,
    required this.label,
    required this.keywords,
    required this.disabled,
  });

  final String value;
  final String label;
  final List<String> keywords;
  final bool disabled;
}

class _ComboboxScope {
  const _ComboboxScope({
    required this.state,
    required this.query,
    required this.listQuery,
    required this.value,
    required this.open,
    required this.disabled,
    required this.revision,
    required this.activeValue,
    required this.glide,
    required this.highlight,
    required this.reduce,
    required this.colors,
    required this.t,
    this.measuring = false,
  });

  final _BeuiComboboxState state;
  final String query;
  final String listQuery;
  final String? value;
  final bool open;
  final bool disabled;

  /// Goes up when the options change, which parts that count or label them read.
  final int revision;
  final String? activeValue;
  final bool glide;
  final Rect? highlight;
  final bool reduce;
  final BeuiColors colors;
  final BeuiTranslator t;

  /// True for the hidden copy that only registers options and measures them.
  final bool measuring;

  /// This scope, for the hidden measuring copy: same state, no keys.
  _ComboboxScope asMeasuring() => _ComboboxScope(
    state: state,
    query: query,
    listQuery: listQuery,
    value: value,
    open: open,
    disabled: disabled,
    revision: revision,
    activeValue: activeValue,
    glide: glide,
    highlight: highlight,
    reduce: reduce,
    colors: colors,
    t: t,
    measuring: true,
  );
}

class _ComboboxScopeProvider extends InheritedWidget {
  const _ComboboxScopeProvider({required this.scope, required super.child});
  final _ComboboxScope scope;

  static _ComboboxScope of(BuildContext context) {
    final provider = context
        .dependOnInheritedWidgetOfExactType<_ComboboxScopeProvider>();
    assert(provider != null, 'Combobox parts must be inside BeuiCombobox');
    return provider!.scope;
  }

  @override
  bool updateShouldNotify(_ComboboxScopeProvider oldWidget) =>
      scope.query != oldWidget.scope.query ||
      scope.listQuery != oldWidget.scope.listQuery ||
      scope.value != oldWidget.scope.value ||
      scope.open != oldWidget.scope.open ||
      scope.disabled != oldWidget.scope.disabled ||
      scope.revision != oldWidget.scope.revision ||
      scope.activeValue != oldWidget.scope.activeValue ||
      scope.glide != oldWidget.scope.glide ||
      scope.highlight != oldWidget.scope.highlight ||
      scope.reduce != oldWidget.scope.reduce ||
      scope.colors != oldWidget.scope.colors ||
      !mapEquals(scope.t.labels, oldWidget.scope.t.labels);
}

/// Trigger layout for a combobox: a pill that is the search field and a
/// chevron. Tapping it opens and focuses the input.
class BeuiComboboxTrigger extends StatefulWidget {
  /// Creates a trigger around [child].
  const BeuiComboboxTrigger({
    required this.child,
    this.placeholder,
    this.height = 40,
    this.radius,
    this.padding = const EdgeInsets.symmetric(horizontal: 16),
    super.key,
  });

  /// Content, usually a [BeuiComboboxInput].
  final Widget child;

  /// Optional trailing widget; defaults to a chevron.
  final Widget? placeholder;

  /// Field height. Source `h-10`.
  final double height;

  /// Corner radius. Defaults to half the height, a pill.
  final double? radius;

  /// Inner padding. Source `px-4`.
  final EdgeInsetsGeometry padding;

  @override
  State<BeuiComboboxTrigger> createState() => _BeuiComboboxTriggerState();
}

class _BeuiComboboxTriggerState extends State<BeuiComboboxTrigger> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final scope = _ComboboxScopeProvider.of(context);
    final disabled = scope.state.widget.disabled;
    return MouseRegion(
      onEnter: disabled ? null : (_) => setState(() => _hovered = true),
      onExit: disabled ? null : (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        // The field inside is the control: it opens the list on its own tap.
        excludeFromSemantics: true,
        onTap: disabled
            ? null
            : () {
                scope.state._setOpen(true);
                scope.state._focusField();
              },
        child: Opacity(
          opacity: disabled ? 0.5 : 1,
          // Listens to the field's focus on its own, so a focus change repaints
          // the ring without rebuilding the field.
          child: ListenableBuilder(
            listenable: scope.state._inputFocus,
            builder: (context, _) => Container(
              constraints: BoxConstraints(
                minHeight: widget.height,
                minWidth: 208,
              ),
              padding: widget.padding,
              decoration: BoxDecoration(
                border: Border.all(
                  color: _hovered && !disabled
                      ? scope.colors.borderStrong
                      : scope.colors.border,
                ),
                borderRadius: BorderRadius.circular(
                  widget.radius ?? widget.height / 2,
                ),
              ),
              // focus-within:ring-2 ring-foreground/20, a 2px stroke outside the
              // pill: its fill is clear, so a shadow would show through. The decoration is always present
              // and only its border changes: adding or removing it would
              // re-parent the field and drop its text input on focus.
              foregroundDecoration: BoxDecoration(
                border: scope.state._inputFocus.hasFocus
                    ? Border.all(
                        color: scope.colors.foreground.withValues(alpha: 0.2),
                        width: 2,
                        strokeAlign: BorderSide.strokeAlignOutside,
                      )
                    : null,
                borderRadius: BorderRadius.circular(
                  widget.radius ?? widget.height / 2,
                ),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(child: widget.child),
                  const SizedBox(width: 12),
                  widget.placeholder ??
                      Icon(
                        LucideIcons.chevrons_up_down,
                        size: 16,
                        color: scope.colors.mutedForeground,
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

/// Search input; focus stays here while Arrow keys move the active option.
class BeuiComboboxInput extends StatelessWidget {
  /// Creates a searchable field.
  const BeuiComboboxInput({
    this.label,
    this.hintText,
    this.keywords,
    super.key,
  });

  /// Accessible label. Defaults to the `inputLabel` string.
  final String? label;

  /// Empty-field hint. Defaults to the `inputPlaceholder` string.
  final String? hintText;

  /// Optional semantic text for screen readers.
  final String? keywords;

  @override
  Widget build(BuildContext context) {
    final scope = _ComboboxScopeProvider.of(context);
    final state = scope.state;
    final selectedLabel = state._items[scope.value]?.label;
    final text = scope.open ? scope.query : (selectedLabel ?? '');
    if (state._inputController.text != text) {
      state._inputController.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
    final fieldLabel = label ?? scope.t('inputLabel');
    // Text stays 16px on touch so focusing the field does not zoom or reflow.
    final touch =
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.android;
    // One node: the name, the text and whether the list is open.
    return MergeSemantics(
      child: Semantics(
        label: keywords == null ? fieldLabel : '$fieldLabel, $keywords',
        expanded: scope.open,
        child: TextField(
          groupId: state,
          controller: state._inputController,
          focusNode: state._inputFocus,
          enabled: !state.widget.disabled,
          onTap: () => state._setOpen(true),
          onChanged: (query) {
            state._setOpen(true);
            state._setQuery(query);
          },
          style: TextStyle(
            fontSize: touch ? 16 : 14,
            color: scope.colors.foreground,
          ),
          decoration: InputDecoration(
            isDense: true,
            border: InputBorder.none,
            hintText: hintText ?? scope.t('inputPlaceholder'),
            hintStyle: TextStyle(color: scope.colors.mutedForeground),
            prefixIcon: Icon(
              LucideIcons.search,
              size: 16,
              color: scope.colors.mutedForeground,
            ),
            prefixIconConstraints: const BoxConstraints(minWidth: 24),
            contentPadding: const EdgeInsets.symmetric(vertical: 10),
          ),
        ),
      ),
    );
  }
}

/// Portal content wrapper. [side], [align], [sideOffset], and collision
/// avoidance are source-compatible placement controls.
class BeuiComboboxContent extends StatelessWidget {
  /// Creates the panel content.
  const BeuiComboboxContent({
    required this.child,
    this.side = BeuiComboboxSide.bottom,
    this.align = BeuiComboboxAlign.start,
    this.sideOffset = 6,
    this.avoidCollisions = true,
    super.key,
  });

  /// Panel list and related content.
  final Widget child;

  /// Preferred panel side.
  final BeuiComboboxSide side;

  /// Alignment relative to the trigger.
  final BeuiComboboxAlign align;

  /// Gap from the trigger.
  final double sideOffset;

  /// Whether to flip near a viewport edge.
  final bool avoidCollisions;

  @override
  Widget build(BuildContext context) => child;
}

/// Preferred side of the combobox panel.
enum BeuiComboboxSide { bottom, top }

/// Horizontal alignment of the panel.
enum BeuiComboboxAlign { start, center, end }

/// Scrollable listbox for [BeuiComboboxItem]s. Its padding is `p-2` (8px), and
/// the highlight glides between rows behind them.
class BeuiComboboxList extends StatelessWidget {
  /// Creates an options list.
  const BeuiComboboxList({
    required this.children,
    this.ariaLabel,
    this.maxHeight = 256,
    super.key,
  });

  /// Option and group widgets.
  final List<Widget> children;

  /// Accessible list label. Defaults to the `listLabel` string.
  final String? ariaLabel;

  /// Maximum scrolling height.
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    final scope = _ComboboxScopeProvider.of(context);
    final state = scope.state;
    if (scope.measuring) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      );
    }
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: ariaLabel ?? scope.t('listLabel'),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        // The highlight scrolls with its row.
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(8),
          child: Stack(
            key: state._stackKey,
            clipBehavior: Clip.none,
            children: <Widget>[
              BeuiMenuHighlight(
                rect: scope.highlight,
                color: scope.colors.muted,
                glide: scope.glide,
                reduce: scope.reduce,
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One selectable option.
class BeuiComboboxItem extends StatefulWidget {
  /// Creates an option with [value] and visible [child].
  const BeuiComboboxItem({
    required this.value,
    required this.child,
    this.textValue,
    this.keywords = const <String>[],
    this.disabled = false,
    this.onSelect,
    super.key,
  });

  /// Unique selected value.
  final String value;

  /// Option row content.
  final Widget child;

  /// Search/display label (defaults to [value]).
  final String? textValue;

  /// Additional search strings.
  final List<String> keywords;

  /// Dims the option and excludes it from selection and the highlight.
  final bool disabled;

  /// Optional selection callback.
  final ValueChanged<String>? onSelect;

  @override
  State<BeuiComboboxItem> createState() => _BeuiComboboxItemState();
}

class _BeuiComboboxItemState extends State<BeuiComboboxItem> {
  late _BeuiComboboxState _owner;

  String get _label => widget.textValue ?? widget.value;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = _ComboboxScopeProvider.of(context);
    _owner = scope.state;
    scope.state._register(
      _ComboboxOption(
        value: widget.value,
        label: _label,
        keywords: widget.keywords,
        disabled: widget.disabled,
      ),
      this,
    );
  }

  @override
  void didUpdateWidget(BeuiComboboxItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      _owner._unregister(oldWidget.value, this);
    }
    if (oldWidget.value != widget.value ||
        oldWidget.textValue != widget.textValue ||
        oldWidget.disabled != widget.disabled ||
        oldWidget.keywords != widget.keywords) {
      _owner._register(
        _ComboboxOption(
          value: widget.value,
          label: _label,
          keywords: widget.keywords,
          disabled: widget.disabled,
        ),
        this,
      );
    }
  }

  @override
  void dispose() {
    // A disposed item may be part of a subtree being replaced; unregister is
    // deferred so it never mutates an ancestor during its build.
    final owner = _owner;
    final value = widget.value;
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => owner._unregister(value, this),
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scope = _ComboboxScopeProvider.of(context);
    final state = scope.state;
    final visible = state.widget.filter(widget.value, scope.listQuery, <String>[
      _label,
      ...widget.keywords,
    ]);
    if (!visible) return const SizedBox.shrink();
    final disabled = widget.disabled;
    final active = scope.activeValue == widget.value;
    final selected = scope.value == widget.value;
    final reduce = scope.reduce;
    void pick() {
      widget.onSelect?.call(widget.value);
      if (state.mounted) state._select(widget.value);
    }

    return Semantics(
      button: true,
      inMutuallyExclusiveGroup: true,
      selected: selected,
      enabled: !disabled,
      label: _label,
      onTap: disabled ? null : pick,
      child: ExcludeSemantics(
        child: MouseRegion(
          onHover: disabled
              ? null
              : (_) => state._setActive(widget.value, glide: true),
          cursor: disabled
              ? SystemMouseCursors.basic
              : SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: disabled ? null : pick,
            child: Opacity(
              opacity: disabled ? 0.45 : 1,
              child: _keyedRow(
                scope,
                widget.value,
                Container(
                  constraints: const BoxConstraints(minHeight: 32),
                  // px-3 py-1.5 on a 32px row.
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        // A pointer glides the highlight, so the colour fades
                        // over 150ms. A key moves it at once.
                        child: AnimatedDefaultTextStyle(
                          duration: Duration(
                            milliseconds: scope.glide ? 150 : 0,
                          ),
                          curve: beuiEaseOut,
                          style: DefaultTextStyle.of(context).style.merge(
                            TextStyle(
                              fontSize: 14,
                              color: active
                                  ? scope.colors.foreground
                                  : scope.colors.mutedForeground,
                            ),
                          ),
                          child: widget.child,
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
                            scale: selected ? 1 : 0.82,
                            duration: Duration(milliseconds: reduce ? 0 : 140),
                            curve: beuiEaseOut,
                            child: Center(
                              child: Icon(
                                LucideIcons.check,
                                size: 16,
                                color: scope.colors.foreground,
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

/// Group wrapper for related options.
class BeuiComboboxGroup extends StatelessWidget {
  /// Creates a labeled/unlabeled option group.
  const BeuiComboboxGroup({required this.children, this.label, super.key});

  /// Group rows.
  final List<Widget> children;

  /// Optional group heading.
  final String? label;

  @override
  Widget build(BuildContext context) {
    final scope = _ComboboxScopeProvider.of(context);
    final options = children.whereType<BeuiComboboxItem>().toList();
    if (options.isNotEmpty &&
        !options.any(
          (item) => scope.state.widget.filter(
            item.value,
            scope.listQuery,
            <String>[item.textValue ?? item.value, ...item.keywords],
          ),
        )) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (label != null) BeuiComboboxLabel(label!),
          ...children,
        ],
      ),
    );
  }
}

/// Group heading: `text-[11px]`, medium, tracked uppercase.
class BeuiComboboxLabel extends StatelessWidget {
  /// Creates a label.
  const BeuiComboboxLabel(this.text, {super.key});

  /// Heading text.
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    return Padding(
      // px-3 py-1.5
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          color: colors.mutedForeground,
          fontSize: 11,
          fontWeight: FontWeight.w500,
          letterSpacing: 1.32,
        ),
      ),
    );
  }
}

/// Empty-results message, shown when no option matches the query.
class BeuiComboboxEmpty extends StatelessWidget {
  /// Creates the empty status message.
  const BeuiComboboxEmpty({this.child, super.key});

  /// Message content. Defaults to the `empty` string.
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final scope = _ComboboxScopeProvider.of(context);
    final visible = scope.state._visibleItems.isNotEmpty;
    if (visible) return const SizedBox.shrink();
    return Semantics(
      liveRegion: true,
      child: Padding(
        // px-3 py-8
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 32),
        child: Center(
          child:
              child ??
              Text(
                scope.t('empty'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: scope.colors.mutedForeground,
                ),
              ),
        ),
      ),
    );
  }
}

/// Visual separator between groups.
class BeuiComboboxSeparator extends StatelessWidget {
  /// Creates a separator.
  const BeuiComboboxSeparator({super.key});
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    // `-mx-1 my-1 h-px`: 4px past the rows on both sides.
    child: SizedBox(
      height: 9,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: -4,
            right: -4,
            top: 4,
            height: 1,
            child: ColoredBox(color: BeuiColors.resolve(context).border),
          ),
        ],
      ),
    ),
  );
}

/// Displays the selected label or [placeholder].
class BeuiComboboxValue extends StatelessWidget {
  /// Creates a selected-value label.
  const BeuiComboboxValue({this.placeholder, super.key});

  /// Text shown when no selection exists. Defaults to the `valuePlaceholder`
  /// string.
  final String? placeholder;

  @override
  Widget build(BuildContext context) {
    final scope = _ComboboxScopeProvider.of(context);
    final label =
        scope.state._items[scope.value]?.label ??
        placeholder ??
        scope.t('valuePlaceholder');
    return Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: scope.value == null
            ? scope.colors.mutedForeground
            : scope.colors.foreground,
      ),
    );
  }
}
