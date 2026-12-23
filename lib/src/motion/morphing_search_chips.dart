import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../locale/beui_locale.dart';
import '../overlay/beui_overlay.dart';
import '../theme/beui_colors.dart';
import '../tokens/icons.dart';
import '../tokens/motion.dart';
import '_announcer.dart';
import '_engine.dart';
import '_title_hint.dart';
import '_spinner.dart';
import '_press_target.dart';
import 'search_recents_storage.dart';

/// English strings of [BeuiMorphingSearchChips], under the
/// `morphingSearchChips` namespace. Override one through `labels`, or app-wide
/// with `BeuiLocaleProvider`. `{term}` and `{max}` are filled in.
const beuiMorphingSearchChipsMessages = <String, String>{
  'placeholder': 'Search',
  'label': 'Search',
  'suggestions': 'Suggestions',
  'recent': 'Recent',
  'recentSearches': 'Recent searches',
  'clear': 'Clear',
  'searching': 'Searching…',
  'removeFilter': 'Remove filter {term}',
  'hint':
      'Enter adds a filter. Backspace at the start of the field selects the '
      'last filter, and again removes it. Delete removes the highlighted recent '
      'search.',
  'filterLimit': 'Up to {max} filters',
  'filterAdded': 'Added filter {term}',
  'filterRemoved': 'Removed filter {term}',
  'recentRemoved': 'Removed {term} from recent searches',
  'recentsCleared': 'Cleared recent searches',
  'filterMarked': '{term} selected. Press Backspace again to remove it.',
};

/// Direction in which the suggestions surface opens.
enum BeuiMorphingSearchChipsSide { auto, bottom, top }

/// One suggestion or recent search in the panel: a 40px row with a rounded
/// highlight while it is the active row (source `h-10 rounded-full`).
class _SearchRow extends StatelessWidget {
  const _SearchRow({
    required this.title,
    required this.label,
    required this.recent,
    required this.active,
    required this.colors,
    required this.onTap,
    required this.onHover,
    required this.onRemove,
    super.key,
  });

  final TextSpan title;
  final String label;

  /// A recent search: a clock, and a cross that forgets it.
  final bool recent;
  final bool active;
  final BeuiColors colors;
  final VoidCallback onTap;
  final VoidCallback onHover;
  final VoidCallback onRemove;

  /// `h-10`, and taller for large text.
  static double extentOf(BuildContext context) =>
      math.max(40, MediaQuery.textScalerOf(context).scale(20) + 12);

  @override
  Widget build(BuildContext context) {
    return Semantics(
      key: ValueKey('beui-search-row-$label'),
      button: true,
      selected: active,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onHover: (_) => onHover(),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            height: extentOf(context),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Icon(
                  recent ? LucideIcons.clock : LucideIcons.search,
                  size: 16,
                  color: colors.mutedForeground,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text.rich(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      height: 20 / 14,
                      color: colors.foreground,
                    ),
                  ),
                ),
                // For the pointer only: Delete does this from the keyboard.
                if (recent) _RemoveRecent(colors: colors, onRemove: onRemove),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RemoveRecent extends StatefulWidget {
  const _RemoveRecent({required this.colors, required this.onRemove});
  final BeuiColors colors;
  final VoidCallback onRemove;
  @override
  State<_RemoveRecent> createState() => _RemoveRecentState();
}

class _RemoveRecentState extends State<_RemoveRecent> {
  bool _hovered = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _hovered = true),
    onExit: (_) => setState(() => _hovered = false),
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onRemove,
      child: _RemoveFace(hovered: _hovered, colors: widget.colors),
    ),
  );
}

/// The round cross on a filter and on a recent search.
class _RemoveFace extends StatelessWidget {
  const _RemoveFace({required this.hovered, required this.colors});
  final bool hovered;
  final BeuiColors colors;
  @override
  Widget build(BuildContext context) => Container(
    width: 28,
    height: 28,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: hovered ? colors.foreground.withValues(alpha: .1) : null,
    ),
    child: Icon(
      LucideIcons.x,
      size: 14,
      color: hovered ? colors.foreground : colors.mutedForeground,
    ),
  );
}

/// One filter in the bar. Not exported: tests find filters by it.
class BeuiSearchChipPill extends StatelessWidget {
  /// Wraps the pill.
  const BeuiSearchChipPill({required this.child, super.key});

  /// The pill.
  final Widget child;
  @override
  Widget build(BuildContext context) => child;
}

/// A docked search field with removable filters and recent/suggested terms.
class BeuiMorphingSearchChips extends StatefulWidget {
  /// Creates a chip search field.
  const BeuiMorphingSearchChips({
    this.chips,
    this.defaultChips = const [],
    this.onChipsChange,
    this.query,
    this.defaultQuery = '',
    this.onQueryChange,
    this.recents,
    this.defaultRecents = const [],
    this.onRecentsChange,
    this.storageKey,
    this.maxRecents = 5,
    this.suggestions = const [],
    this.filter,
    this.maxSuggestions = 6,
    this.loading = false,
    this.maxChips,
    this.normalize,
    this.emptyState,
    this.side = BeuiMorphingSearchChipsSide.top,
    this.open,
    this.defaultOpen = false,
    this.onOpenChange,
    this.disabled = false,
    this.name,
    this.placeholder,
    this.label,
    this.actions,
    this.labels,
    super.key,
  });

  /// Active filters. When set, state is controlled by the caller.
  final List<String>? chips;

  /// Initial filters in uncontrolled mode.
  final List<String> defaultChips;

  /// Called when filters change.
  final ValueChanged<List<String>>? onChipsChange;

  /// Controlled query text.
  final String? query;

  /// Initial query text.
  final String defaultQuery;

  /// Called when query changes.
  final ValueChanged<String>? onQueryChange;

  /// Controlled recent terms.
  final List<String>? recents;

  /// Initial recents.
  final List<String> defaultRecents;

  /// Called when recents change.
  final ValueChanged<List<String>>? onRecentsChange;

  /// Persistence key for uncontrolled recents. Web uses localStorage; other
  /// platforms keep them in process memory. An empty key disables persistence.
  final String? storageKey;

  /// Maximum recent terms to keep.
  final int maxRecents;

  /// Available suggestions.
  final List<String> suggestions;

  /// Custom match function, or false to show suggestions without filtering.
  final Object? filter;

  /// Maximum suggestion matches (the typed query row is additional).
  final int maxSuggestions;

  /// Whether suggestions are loading.
  final bool loading;

  /// Maximum number of selected chips.
  final int? maxChips;

  /// Normalizes a term or returns null to reject it.
  final String? Function(String term)? normalize;

  /// Optional content shown with no query and no recents.
  final Widget? emptyState;

  /// Panel direction. Auto flips down when less than 320px is available above.
  final BeuiMorphingSearchChipsSide side;

  /// Controlled open state.
  final bool? open;

  /// Initial open state.
  final bool defaultOpen;

  /// Called when open state changes.
  final ValueChanged<bool>? onOpenChange;

  /// Disables interaction.
  final bool disabled;

  /// Form field name for hidden chip values.
  final String? name;

  /// Search hint. Null uses the `placeholder` string from [labels], or "Search".
  final String? placeholder;

  /// Accessible input label. Null uses the `label` string from [labels], or
  /// "Search".
  final String? label;

  /// Optional trailing controls.
  final Widget? actions;

  /// Overrides for the built-in strings. Keys are listed in the library's
  /// English defaults; `placeholder` and `label` here lose to the parameters.
  final BeuiMessages? labels;

  @override
  State<BeuiMorphingSearchChips> createState() =>
      _BeuiMorphingSearchChipsState();
}

const _chipsEnter = SpringMotion(
  SpringDescription(mass: .8, stiffness: 380, damping: 28),
);
const _chipsExit = SpringMotion(
  SpringDescription(mass: .6, stiffness: 520, damping: 40),
);

class _BeuiMorphingSearchChipsState extends State<BeuiMorphingSearchChips> {
  late List<String> _chips = [...widget.chips ?? widget.defaultChips];
  late String _query = widget.query ?? widget.defaultQuery;
  late List<String> _recents = [...widget.defaultRecents];
  late bool _internalOpen = widget.defaultOpen;
  final _controller = TextEditingController();
  late final _focus = FocusNode(onKeyEvent: _onKey);
  final _barKey = GlobalKey();
  final _rowsScroll = ScrollController();
  final _chipsScroll = ScrollController();
  final _activeRowKey = GlobalKey();
  bool _revealActiveRow = false;
  Rect _barRect = const Rect.fromLTWH(0, 0, 0, 56);
  bool _measurementScheduled = false;

  /// The tallest the panel has been since it opened.
  double _panelFloor = 0;
  int _active = 0;
  int? _markedChip;

  /// The strings in effect, resolved at the last build.
  BeuiTranslator _tr = BeuiTranslator(beuiMorphingSearchChipsMessages);

  /// The latest thing to say to a screen reader; see [BeuiAnnouncer].
  String _announcement = '';

  String get _placeholder => widget.placeholder ?? _tr('placeholder');
  String get _label => widget.label ?? _tr('label');

  void _announce(String message) => setState(() => _announcement = message);

  bool get _hasRecentsStorageKey =>
      widget.storageKey != null && widget.storageKey!.isNotEmpty;
  bool get _isOpen => (widget.open ?? _internalOpen) && !widget.disabled;
  List<String> get _currentChips => widget.chips ?? _chips;
  String get _currentQuery => widget.query ?? _query;
  List<String> get _currentRecents => widget.recents ?? _recents;

  @override
  void initState() {
    super.initState();
    _controller.text = _currentQuery;
    _focus.addListener(_onFocusChange);
    _scheduleRecentsHydration();
  }

  @override
  void didUpdateWidget(covariant BeuiMorphingSearchChips oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.query != widget.query &&
        widget.query != null &&
        widget.query != _controller.text) {
      final text = widget.query!;
      final selection = _controller.selection;
      _controller.value = TextEditingValue(
        text: text,
        selection: selection.isValid
            ? selection.copyWith(
                baseOffset: math.min(selection.baseOffset, text.length),
                extentOffset: math.min(selection.extentOffset, text.length),
              )
            : TextSelection.collapsed(offset: text.length),
      );
    }
    if (!listEquals(oldWidget.chips, widget.chips)) _markedChip = null;
    if (oldWidget.query != widget.query ||
        (oldWidget.open != true && widget.open == true)) {
      _resetActiveRow();
    }
    if ((oldWidget.storageKey != widget.storageKey ||
            oldWidget.maxRecents != widget.maxRecents ||
            (oldWidget.recents == null) != (widget.recents == null)) &&
        widget.recents == null) {
      _scheduleRecentsHydration();
    }
  }

  void _scheduleRecentsHydration() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.recents != null || !_hasRecentsStorageKey) return;
      final stored = searchRecentsStorage.read(
        widget.storageKey!,
        widget.maxRecents,
      );
      if (stored != null) setState(() => _recents = stored);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    _rowsScroll.dispose();
    _chipsScroll.dispose();
    super.dispose();
  }

  void _setChips(List<String> value) {
    setState(() {
      _markedChip = null;
      if (widget.chips == null) _chips = value;
    });
    widget.onChipsChange?.call(value);
  }

  void _setQuery(String value) {
    _controller.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
    setState(() {
      if (widget.query == null) _query = value;
      _resetActiveRow();
    });
    widget.onQueryChange?.call(value);
  }

  void _setRecents(List<String> value) {
    value = value.take(widget.maxRecents).toList();
    if (widget.recents == null) setState(() => _recents = value);
    if (widget.recents == null && _hasRecentsStorageKey) {
      searchRecentsStorage.write(widget.storageKey!, value);
    }
    widget.onRecentsChange?.call(value);
  }

  void _setOpen(bool value) {
    if (value == _isOpen) return;
    setState(() {
      if (widget.open == null) _internalOpen = value;
      if (value) {
        _panelFloor = 0;
        _resetActiveRow();
      }
    });
    widget.onOpenChange?.call(value);
  }

  void _onFocusChange() {
    if (_focus.hasFocus && !widget.disabled) _setOpen(true);
    setState(() {});
  }

  void _resetActiveRow() {
    _active = 0;
    _revealActiveRow = true;
  }

  void _scheduleActiveRowReveal() {
    if (!_revealActiveRow) return;
    _revealActiveRow = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_isOpen || !_rowsScroll.hasClients) return;
      final row = _activeRowKey.currentContext?.findRenderObject();
      if (row == null || !row.attached) return;
      _rowsScroll.position
        ..ensureVisible(
          row,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        )
        ..ensureVisible(
          row,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
        );
    });
  }

  void _scheduleBarMeasurement() {
    if (_measurementScheduled || !_isOpen) return;
    _measurementScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measurementScheduled = false;
      if (!mounted || !_isOpen) return;
      final box = _barKey.currentContext?.findRenderObject() as RenderBox?;
      if (box != null && box.attached && box.hasSize) {
        final rect = box.localToGlobal(Offset.zero) & box.size;
        if (rect != _barRect) setState(() => _barRect = rect);
      }
      // Observe layout/scroll frames without keeping an idle panel animating.
      _scheduleBarMeasurement();
    });
  }

  List<String> get _rows {
    final query = _currentQuery.trim();
    if (query.isEmpty) return _currentRecents;
    final needle = query.toLowerCase();
    final seen = <String>{needle, ..._currentChips.map((e) => e.toLowerCase())};
    final matches = <String>[];
    for (final term in [..._currentRecents, ...widget.suggestions]) {
      if (seen.contains(term.toLowerCase())) continue;
      final matchesQuery =
          widget.suggestions.contains(term) && widget.filter is bool
          ? widget.filter == false || term.toLowerCase().contains(needle)
          : widget.suggestions.contains(term) &&
                widget.filter is bool Function(String, String)
          ? (widget.filter as bool Function(String, String))(term, query)
          : term.toLowerCase().contains(needle);
      if (matchesQuery) {
        seen.add(term.toLowerCase());
        matches.add(term);
      }
    }
    return [query, ...matches.take(widget.maxSuggestions)];
  }

  /// Source `CHIP_HIDDEN`: a chip clears a 4px blur as it arrives.
  Widget _unblur(double left, Widget child) {
    final sigma = beuiBlurSigma(4) * left;
    return ImageFiltered(
      enabled: sigma > 0.05,
      imageFilter: ImageFilter.blur(
        sigmaX: sigma,
        sigmaY: sigma,
        tileMode: TileMode.decal,
      ),
      child: child,
    );
  }

  Widget _chipPill(String chip, int index, BeuiColors colors) {
    final marked = _markedChip == index;
    return BeuiSearchChipPill(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        constraints: const BoxConstraints(minHeight: 36), // h-9
        padding: const EdgeInsetsDirectional.only(start: 12, end: 4),
        decoration: BoxDecoration(
          color: colors.foreground.withValues(alpha: marked ? .12 : .07),
          borderRadius: BorderRadius.circular(999),
        ),
        // Drawn inside: the chip fills its scrolling row, which clips the rest.
        foregroundDecoration: marked
            ? BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: colors.foreground.withValues(alpha: .4),
                  width: 2,
                ),
              )
            : null,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 160),
              child: BeuiTitleHint(
                title: chip,
                child: Text(
                  chip,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    height: 20 / 14,
                    color: colors.foreground,
                  ),
                ),
              ),
            ),
            BeuiPressTarget(
              label: _tr('removeFilter', {'term': chip}),
              available: !widget.disabled,
              ringRadius: 14,
              onActivate: (_) => _remove(chip),
              builder: (context, state) =>
                  _RemoveFace(hovered: state.hovered, colors: colors),
            ),
          ],
        ),
      ),
    );
  }

  Widget _searchField(BeuiColors colors) => TextField(
    controller: _controller,
    focusNode: _focus,
    enabled: !widget.disabled,
    onChanged: (value) {
      if (widget.query == null) _query = value;
      widget.onQueryChange?.call(value);
      if (!_isOpen) _setOpen(true);
      setState(_resetActiveRow);
    },
    onTap: () => _setOpen(true),
    decoration: InputDecoration.collapsed(hintText: _placeholder),
    style: TextStyle(color: colors.foreground),
  );

  TextSpan _suggestionTitle(String row, BeuiColors colors) {
    final query = _currentQuery.trim();
    final matchStart = query.isEmpty
        ? -1
        : row.toLowerCase().indexOf(query.toLowerCase());
    if (matchStart < 0) return TextSpan(text: row);
    final matchEnd = matchStart + query.length;
    return TextSpan(
      children: [
        TextSpan(text: row.substring(0, matchStart)),
        TextSpan(
          text: row.substring(matchStart, matchEnd),
          style: TextStyle(
            color: colors.foreground,
            fontWeight: FontWeight.w500,
          ),
        ),
        TextSpan(text: row.substring(matchEnd)),
      ],
    );
  }

  void _add(String raw) {
    final term =
        (widget.normalize?.call(raw) ??
                (widget.normalize == null ? raw.trim() : null))
            ?.trim();
    if (term == null || term.isEmpty) return;
    final exists = _currentChips.any(
      (e) => e.trim().toLowerCase() == term.toLowerCase(),
    );
    final max = widget.maxChips;
    if (!exists && max != null && _currentChips.length >= max) {
      // Full: say so and keep the query, so the user can remove a filter first.
      _announce(_tr('filterLimit', {'max': max}));
      return;
    }
    if (!exists) {
      _setChips([..._currentChips, term]);
      _revealLastChip();
      _announce(_tr('filterAdded', {'term': term}));
    }
    _setRecents([
      term,
      ..._currentRecents.where((e) => e.toLowerCase() != term.toLowerCase()),
    ]);
    _setQuery('');
  }

  void _remove(String term) {
    _setChips(_currentChips.where((e) => e != term).toList());
    _announce(_tr('filterRemoved', {'term': term}));
    _focus.requestFocus();
  }

  /// A filter added past the edge of a crowded row scrolls into view.
  void _revealLastChip() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_chipsScroll.hasClients) return;
      final end = _chipsScroll.position.maxScrollExtent;
      if (end <= 0) return;
      if (MediaQuery.disableAnimationsOf(context)) {
        _chipsScroll.jumpTo(end);
      } else {
        _chipsScroll.animateTo(
          end,
          duration: const Duration(milliseconds: 280),
          curve: beuiEaseOut,
        );
      }
    });
  }

  void _removeRecent(String term) {
    _setRecents(_currentRecents.where((recent) => recent != term).toList());
    _announce(_tr('recentRemoved', {'term': term}));
  }

  /// Whether the row at [index] is a recent search: every row with no query, and
  /// the matching recents under a typed one.
  bool _isRecentRow(int index, String row) =>
      _currentQuery.trim().isEmpty ||
      index > 0 && _currentRecents.contains(row);

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      if (_currentQuery.isNotEmpty) {
        _setQuery('');
      } else {
        _setOpen(false);
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowUp) {
      if (!_isOpen) {
        _setOpen(true);
        return KeyEventResult.handled;
      }
      final rows = _rows;
      if (rows.isNotEmpty) {
        setState(() {
          _active = (_active + (key == LogicalKeyboardKey.arrowDown ? 1 : -1))
              .clamp(0, rows.length - 1);
          _revealActiveRow = true;
        });
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter && _isOpen && _rows.isNotEmpty) {
      _add(_rows[_active.clamp(0, _rows.length - 1)]);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.backspace &&
        _currentQuery.isEmpty &&
        _currentChips.isNotEmpty) {
      if (_markedChip == null) {
        final last = _currentChips.length - 1;
        setState(() => _markedChip = last);
        _announce(_tr('filterMarked', {'term': _currentChips[last]}));
      } else {
        final index = _markedChip!;
        _remove(_currentChips[index]);
        setState(() => _markedChip = null);
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft &&
        _currentQuery.isEmpty &&
        _currentChips.isNotEmpty) {
      setState(
        () => _markedChip = ((_markedChip ?? _currentChips.length) - 1).clamp(
          0,
          _currentChips.length - 1,
        ),
      );
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight &&
        _currentQuery.isEmpty &&
        _markedChip != null) {
      setState(() {
        _markedChip = _markedChip! + 1 >= _currentChips.length
            ? null
            : _markedChip! + 1;
      });
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.delete &&
        _isOpen &&
        _currentQuery.isEmpty &&
        _currentRecents.isNotEmpty) {
      final index = _active.clamp(0, _currentRecents.length - 1);
      _removeRecent(_currentRecents[index]);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    _scheduleBarMeasurement();
    _tr = BeuiTranslator.of(
      context,
      'morphingSearchChips',
      beuiMorphingSearchChipsMessages,
      widget.labels,
    );
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final chips = _currentChips;
    final rows = _rows;
    final maxBarWidth = math.max(
      0.0,
      math.min(560.0, MediaQuery.sizeOf(context).width - 32),
    );
    final restBarWidth = math.min(
      maxBarWidth,
      math.max(
        400.0,
        72.0 +
            _placeholder.length * 9.0 +
            chips.fold<double>(
              0,
              (width, chip) => width + chip.length * 9.0 + 52,
            ),
      ),
    );
    final glass = colors.background.withValues(alpha: .55);
    final bar = Container(
      constraints: const BoxConstraints(minHeight: 56, maxWidth: 576),
      padding: const EdgeInsets.only(left: 16, right: 8),
      decoration: BoxDecoration(
        color: glass,
        border: Border.all(color: colors.foreground.withValues(alpha: .08)),
        borderRadius: BorderRadius.circular(28),
      ),
      child: Row(
        children: [
          Icon(LucideIcons.search, size: 20, color: colors.mutedForeground),
          const SizedBox(width: 8),
          // The filters take what room they need and scroll once the field is
          // down to `min-w-24`.
          Expanded(
            child: LayoutBuilder(
              builder: (context, room) => Row(
                children: [
                  if (chips.isNotEmpty)
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: math.max(0, room.maxWidth - 96 - 2),
                      ),
                      child: SingleChildScrollView(
                        controller: _chipsScroll,
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final (index, chip) in chips.indexed)
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: reduce
                                    ? _chipPill(chip, index, colors)
                                    : SingleMotionBuilder(
                                        value: 1,
                                        from: 0,
                                        motion: motionFor(
                                          context,
                                          beuiSpringSwap,
                                          isMovement: true,
                                        ),
                                        builder: (context, progress, child) =>
                                            Opacity(
                                              opacity: progress.clamp(0, 1),
                                              child: Transform.scale(
                                                scale:
                                                    .6 +
                                                    .4 * progress.clamp(0, 1),
                                                child: _unblur(
                                                  1 - progress.clamp(0, 1),
                                                  child!,
                                                ),
                                              ),
                                            ),
                                        child: _chipPill(chip, index, colors),
                                      ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  if (chips.isNotEmpty) const SizedBox(width: 2),
                  Expanded(
                    // One node: the name, the hint and the text.
                    child: MergeSemantics(
                      child: Semantics(
                        // The placeholder names an empty field, and leaves with it.
                        label:
                            _controller.text.isEmpty && _label == _placeholder
                            ? null
                            : _label,
                        hint: _tr('hint'),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minWidth: 0),
                          child: _searchField(colors),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (widget.actions != null) widget.actions!,
        ],
      ),
    );
    final expandedBar = reduce
        ? SizedBox(width: _isOpen ? maxBarWidth : restBarWidth, child: bar)
        : MotionBuilder<Size>(
            value: Size(_isOpen ? maxBarWidth : restBarWidth, 56),
            from: Size(restBarWidth, 56),
            converter: const SizeMotionConverter(),
            motion: motionFor(context, _chipsEnter, isMovement: true),
            builder: (context, size, child) => SizedBox(
              width: math.max(0, size.width),
              height: math.max(0, size.height),
              child: ClipRect(child: child),
            ),
            child: bar,
          );
    return BeuiOverlay(
      open:
          _isOpen &&
          (rows.isNotEmpty || widget.loading || widget.emptyState != null),
      onDismiss: _focus.hasFocus ? null : () => _setOpen(false),
      barrier: false,
      trapFocus: false,
      enterDuration: const Duration(milliseconds: 380),
      exitDuration: const Duration(milliseconds: 260),
      overlayBuilder: (context, animation, link) {
        _scheduleActiveRowReveal();
        final barOrigin = _barRect.topLeft;
        final barSize = _barRect.size;
        final above = barOrigin.dy;
        final below =
            MediaQuery.sizeOf(context).height - above - barSize.height;
        final side = widget.side == BeuiMorphingSearchChipsSide.auto
            ? (above < 320 && below > above
                  ? BeuiMorphingSearchChipsSide.bottom
                  : BeuiMorphingSearchChipsSide.top)
            : widget.side;
        final media = MediaQuery.sizeOf(context);
        final availableHeight = math.max(
          0.0,
          side == BeuiMorphingSearchChipsSide.top
              ? above - 8
              : media.height - above - barSize.height - 16,
        );
        // 1px borders, p-2, the h-9 heading and the rows. It never shrinks while
        // the panel is open, so narrowing a search leaves empty glass instead of
        // pulling the card down.
        final extent = _SearchRow.extentOf(context);
        final naturalPanelHeight = _panelFloor = math.max(
          _panelFloor,
          2 +
              16 +
              math.max(36.0, extent - 4) +
              (rows.length + (widget.loading ? 1 : 0)) * extent +
              (rows.isEmpty && widget.emptyState != null ? 80 : 0),
        );
        final panelHeight = math.min(naturalPanelHeight, availableHeight);
        final surface = ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: BackdropFilter(
            filter: ImageFilter.blur(
              sigmaX: beuiBlurSigma(20),
              sigmaY: beuiBlurSigma(20),
            ),
            child: Container(
              constraints: BoxConstraints(
                maxWidth: 560,
                maxHeight: panelHeight,
              ),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: glass,
                border: Border.all(
                  color: colors.foreground.withValues(alpha: .08),
                ),
                borderRadius: BorderRadius.circular(28),
              ),
              child: SingleChildScrollView(
                controller: _rowsScroll,
                child: Semantics(
                  // The list is named for what it holds: the typed-query
                  // suggestions, or the recent searches.
                  label: _currentQuery.trim().isEmpty
                      ? _tr('recentSearches')
                      : _tr('suggestions'),
                  explicitChildNodes: true,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: math.max(36, extent - 4),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _currentQuery.isEmpty
                                      ? _tr('recent')
                                      : _tr('suggestions'),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: colors.mutedForeground,
                                  ),
                                ),
                              ),
                              if (_currentQuery.isEmpty &&
                                  _currentRecents.isNotEmpty)
                                BeuiPressTarget(
                                  label: _tr('clear'),
                                  ringRadius: 999,
                                  onActivate: (_) {
                                    _setRecents(const []);
                                    _announce(_tr('recentsCleared'));
                                    _focus.requestFocus();
                                  },
                                  builder: (context, state) => Padding(
                                    // `rounded-full px-2 py-0.5 text-xs`.
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    child: Text(
                                      _tr('clear'),
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: state.hovered
                                            ? colors.foreground
                                            : colors.mutedForeground,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      if (rows.isEmpty && widget.emptyState != null)
                        widget.emptyState!,
                      Stack(
                        children: [
                          // One highlight for the list: it glides to the row.
                          if (rows.isNotEmpty)
                            SingleMotionBuilder(
                              value:
                                  math.min(_active, rows.length - 1) * extent,
                              motion: motionFor(
                                context,
                                beuiSpringLayout,
                                isMovement: true,
                              ),
                              active: !reduce,
                              builder: (context, top, child) => Positioned(
                                left: 0,
                                right: 0,
                                top: reduce
                                    ? math.min(_active, rows.length - 1) *
                                          extent
                                    : top,
                                height: extent,
                                child: child!,
                              ),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: colors.foreground.withValues(
                                    alpha: .06,
                                  ),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                              ),
                            ),
                          Column(
                            children: [
                              for (final (index, row) in rows.indexed)
                                _SearchRow(
                                  key: index == _active ? _activeRowKey : null,
                                  title: _suggestionTitle(row, colors),
                                  label: row,
                                  recent: _isRecentRow(index, row),
                                  active: index == _active,
                                  colors: colors,
                                  onTap: () => _add(row),
                                  onHover: () {
                                    if (_active != index) {
                                      setState(() => _active = index);
                                    }
                                  },
                                  onRemove: () => _removeRecent(row),
                                ),
                            ],
                          ),
                        ],
                      ),
                      if (widget.loading)
                        SizedBox(
                          height: extent,
                          child: Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              child: Row(
                                spacing: 12,
                                children: [
                                  BeuiSpinner(
                                    size: 16,
                                    color: colors.mutedForeground,
                                  ),
                                  Expanded(
                                    child: Text(
                                      _tr('searching'),
                                      style: TextStyle(
                                        fontSize: 14,
                                        color: colors.mutedForeground,
                                      ),
                                    ),
                                  ),
                                ],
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
        );
        // As wide as the bar it grows from.
        final panelWidth = barSize.width;
        final seed = const Size(112, 40);
        final target = Size(panelWidth, panelHeight);
        final animated = reduce
            ? SizedBox(
                width: target.width,
                height: target.height,
                child: surface,
              )
            : MotionBuilder<Size>(
                value: _isOpen ? target : seed,
                from: seed,
                converter: const SizeMotionConverter(),
                motion: motionFor(
                  context,
                  _isOpen ? _chipsEnter : _chipsExit,
                  isMovement: true,
                ),
                builder: (context, size, child) => SizedBox(
                  width: math.max(0, size.width),
                  height: math.max(0, size.height),
                  child: ClipRect(
                    child: OverflowBox(
                      alignment: side == BeuiMorphingSearchChipsSide.top
                          ? Alignment.bottomLeft
                          : Alignment.topLeft,
                      minWidth: target.width,
                      maxWidth: target.width,
                      minHeight: 0,
                      maxHeight: double.infinity,
                      child: child,
                    ),
                  ),
                ),
                child: surface,
              );
        return SizedBox(
          width: media.width,
          height: media.height,
          child: Stack(
            children: [
              Positioned(
                left: barOrigin.dx,
                top: side == BeuiMorphingSearchChipsSide.top
                    ? null
                    : above + barSize.height + 8,
                bottom: side == BeuiMorphingSearchChipsSide.top
                    ? media.height - above + 8
                    : null,
                child: TapRegion(groupId: this, child: animated),
              ),
            ],
          ),
        );
      },
      child: TapRegion(
        groupId: this,
        onTapOutside: !widget.disabled && _isOpen
            ? (_) => _setOpen(false)
            : null,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              fit: FlexFit.loose,
              child: KeyedSubtree(key: _barKey, child: expandedBar),
            ),
            // Screen readers hear the filter and recents changes through this.
            BeuiAnnouncer(_announcement),
            if (widget.name != null)
              ...chips.map(
                (chip) => Semantics(
                  label: '${widget.name}: $chip',
                  child: const SizedBox.shrink(),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
