import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../locale/beui_locale.dart';
import '../overlay/beui_overlay.dart';
import '../theme/beui_colors.dart';
import '../tokens/icons.dart';
import '../tokens/motion.dart';
import '_announcer.dart';
import '_command_search.dart';
import 'search_recents_storage.dart';

/// English defaults for the palette's strings (source `commandPaletteMessages`).
const BeuiMessages beuiCommandPaletteMessages = {
  'placeholder': 'Type a command or search…',
  'empty': 'No results found.',
  'close': 'Close command palette',
  'dialog': 'Command palette',
  'list': 'Commands',
  'results': 'Results',
  'navigate': 'Navigate',
  'select': 'Select',
  'dismiss': 'Close',
  'recent': 'Recent',
  'clearRecent': 'Clear recent',
};

/// Opened by a shortcut many times a day, so it reads as instant: a short fade
/// and an 8px drop on `EASE_OUT`, and an exit that mirrors it a little faster
/// (source `PANEL_IN` 0.18s, `PANEL_OUT` 0.14s).
const Duration _panelIn = Duration(milliseconds: 180);
const Duration _panelOut = Duration(milliseconds: 140);
const double _dropPx = 8;

/// The highlight glides between rows on a short `EASE_OUT` tween (source
/// `HIGHLIGHT`, 0.15s), so it keeps up with the arrow keys.
const Duration _highlightDuration = Duration(milliseconds: 150);

/// Fixed sizes the list height is computed from, as in the source: list padding
/// (8px top and bottom), a 26px group label (pt-1.5, a 16px line, pb-1), 8px
/// between groups, and 36px rows (py-2 around a 20px line).
const double _listPad = 8;
const double _groupLabel = 26;
const double _groupGap = 8;
const double _rowHeight = 36;

/// The list is at least 160px and at most 352px (22rem) tall, and never taller
/// than 55% of the screen.
const double _listMin = 160;
const double _listMax = 352;
const double _listScreenShare = 0.55;

/// The row and label heights at the current text size. At normal size they are
/// the source's 36px and 26px; larger text grows them so nothing is cut off.
class _Metrics {
  _Metrics(TextScaler scaler)
    : row = math.max(_rowHeight, scaler.scale(20) + 16),
      label = math.max(_groupLabel, scaler.scale(16) + 10);

  final double row;
  final double label;

  /// The list's height for the unfiltered items, so the panel never jumps as
  /// the search narrows them.
  double listHeight(int groups, int rows) =>
      (_listPad * 2 +
              groups * label +
              math.max(0, groups - 1) * _groupGap +
              rows * row)
          .clamp(_listMin, _listMax)
          .toDouble();
}

/// Where the recent commands are kept, unless the palette names another key.
const String _recentKey = 'beui-command-palette-recent';

/// One command in a [BeuiCommandPalette] (source `CommandItem`).
@immutable
class BeuiCommandItem {
  /// Creates a command item.
  const BeuiCommandItem({
    required this.id,
    required this.label,
    required this.onSelect,
    this.group,
    this.hint,
    this.keywords = const [],
    this.icon,
    this.badge,
  });

  /// Stable identity. Recent commands are remembered by this id.
  final String id;

  /// Row label; also a search haystack.
  final String label;

  /// Invoked when the item is chosen; the palette closes after.
  final VoidCallback onSelect;

  /// Heading the command is listed under; also searched. Defaults to the
  /// translated `results` string, "Results".
  final String? group;

  /// Trailing keyboard hint chip (e.g. `⌘N`).
  final String? hint;

  /// Extra search terms, such as aliases, that match this command.
  final List<String> keywords;

  /// Optional leading glyph.
  final IconData? icon;

  /// Optional trailing widget (e.g. a badge).
  final Widget? badge;
}

/// A ⌘K command palette: fuzzy filter, grouped results, a gliding highlight on
/// the active row, and optional recent commands — the Flutter port of beUI's
/// `command-palette`, built on [BeuiOverlay].
///
/// It listens for Cmd/Ctrl+[shortcut] app-wide, like the source's window
/// listener. The search field takes focus on open. Arrow keys move the
/// highlight, Enter chooses the highlighted command (and is ignored while an
/// input method is composing), and Escape or a backdrop tap closes it. The
/// highlight returns to the first match whenever the query changes, so it
/// never picks a row the query no longer shows.
///
/// **Controlled** ([open] + [onOpenChange]) or uncontrolled (shortcut only). A
/// close the owner does not honour leaves the palette open.
///
/// [recent] lists the commands last chosen, newest first, while the search is
/// empty. On the web they are saved in `localStorage` under [recentKey], as in
/// the source. Elsewhere they last as long as this widget: Flutter has no
/// built-in storage.
class BeuiCommandPalette extends StatefulWidget {
  /// Creates a command palette host.
  const BeuiCommandPalette({
    required this.items,
    this.shortcut = 'k',
    this.placeholder,
    this.emptyMessage,
    this.open,
    this.onOpenChange,
    this.child,
    this.labels,
    this.recent = false,
    this.recentLimit = 5,
    this.recentKey = _recentKey,
    super.key,
  });

  /// The commands.
  final List<BeuiCommandItem> items;

  /// Opens with Cmd/Ctrl + this key (source `shortcut = "k"`).
  final String shortcut;

  /// Search field hint. Defaults to the translated `placeholder` string.
  final String? placeholder;

  /// Shown when the filter matches nothing. Defaults to the translated `empty`
  /// string, "No results found.".
  final String? emptyMessage;

  /// Controlled open state; null for uncontrolled.
  final bool? open;

  /// Fires when the palette wants to open or close. The owner decides whether
  /// it does.
  final ValueChanged<bool>? onOpenChange;

  /// Optional in-tree child (e.g. a trigger button).
  final Widget? child;

  /// Overrides for the palette's built-in strings, keyed like the English
  /// defaults. Missing keys fall back to the nearest locale provider, then to
  /// English.
  final BeuiMessages? labels;

  /// Whether to list the commands last chosen under "Recent" while the search
  /// is empty.
  final bool recent;

  /// How many recent commands to keep.
  final int recentLimit;

  /// The storage key of the recent commands on the web.
  final String recentKey;

  @override
  State<BeuiCommandPalette> createState() => _BeuiCommandPaletteState();
}

/// A labelled run of rows, in the order they are drawn.
class _Group {
  const _Group(this.label, this.items);
  final String label;
  final List<BeuiCommandItem> items;
}

class _BeuiCommandPaletteState extends State<BeuiCommandPalette> {
  bool _internalOpen = false;
  final TextEditingController _query = TextEditingController();
  final FocusNode _input = FocusNode(debugLabel: 'beui command palette');
  final ScrollController _scroll = ScrollController();

  /// Recent command ids, newest first.
  final List<String> _recentIds = <String>[];

  /// The row the keyboard or the pointer last moved to, by command id, and the
  /// query it was placed under. A changed query or a row that has left the list
  /// drops it, and the highlight is back on the first row. So Enter never picks
  /// a row nobody aimed at.
  String? _cursorId;
  String _cursorQuery = '';

  /// The highlighted row's index in [_rows], resolved by the last build.
  int _active = 0;

  _Metrics _metrics = _Metrics(TextScaler.noScaling);

  /// The rows drawn by the last build, in order, and their tops within the
  /// list's scroll content (measured from below the top padding).
  List<BeuiCommandItem> _rows = const [];
  List<double> _rowTops = const [];

  bool get _open => widget.open ?? _internalOpen;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onGlobalKey);
    if (_open) _readRecent();
  }

  @override
  void didUpdateWidget(BeuiCommandPalette old) {
    super.didUpdateWidget(old);
    // Opened by its owner. The field may still be on screen from a close in
    // progress, so it is cleared after this build.
    if (widget.open == true && old.open != true) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _open) setState(_startFresh);
      });
    }
  }

  /// Every opening starts from a clean search and the first row. Closing keeps
  /// the query, so the list does not refill while it fades out.
  void _startFresh() {
    _query.clear();
    _cursorId = null;
    _readRecent();
  }

  void _readRecent() {
    if (!widget.recent) return;
    final saved = searchRecentsStorage.read(
      widget.recentKey,
      widget.recentLimit,
    );
    if (saved == null) return;
    _recentIds
      ..clear()
      ..addAll(saved);
  }

  void _writeRecent() =>
      searchRecentsStorage.write(widget.recentKey, List<String>.of(_recentIds));

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onGlobalKey);
    _query.dispose();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _setOpen(bool value) {
    if (value == _open) return;
    if (widget.open == null) {
      setState(() {
        if (value) _startFresh();
        _internalOpen = value;
      });
    }
    widget.onOpenChange?.call(value);
  }

  /// The window-level Cmd/Ctrl+shortcut toggle. Esc is [BeuiOverlay]'s job.
  bool _onGlobalKey(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    final keyboard = HardwareKeyboard.instance;
    if ((keyboard.isMetaPressed || keyboard.isControlPressed) &&
        event.logicalKey.keyLabel.toLowerCase() ==
            widget.shortcut.toLowerCase()) {
      _setOpen(!_open);
      return true;
    }
    return false;
  }

  List<BeuiCommandItem> _filter(String query) => beuiSearchCommands(
    widget.items,
    query,
    label: (item) => item.label,
    group: (item) => item.group,
    keywords: (item) => item.keywords,
  );

  /// Recent commands that still exist, newest first, up to [BeuiCommandPalette.recentLimit].
  List<BeuiCommandItem> get _recentItems {
    final out = <BeuiCommandItem>[];
    for (final id in _recentIds) {
      for (final item in widget.items) {
        if (item.id == id) {
          out.add(item);
          break;
        }
      }
      if (out.length >= widget.recentLimit) break;
    }
    return out;
  }

  void _remember(BeuiCommandItem item) {
    if (!widget.recent) return;
    _recentIds
      ..remove(item.id)
      ..insert(0, item.id);
    if (_recentIds.length > widget.recentLimit) {
      _recentIds.removeRange(widget.recentLimit, _recentIds.length);
    }
    _writeRecent();
  }

  void _select(BeuiCommandItem item) {
    _remember(item);
    item.onSelect();
    // The command may have removed the palette.
    if (mounted) _setOpen(false);
  }

  void _setActive(int index) {
    if (index < 0 || index >= _rows.length) return;
    if (_rows[index].id == _cursorId && _cursorQuery == _query.text) return;
    setState(() {
      _cursorId = _rows[index].id;
      _cursorQuery = _query.text;
      _active = index;
    });
  }

  /// Keeps the highlighted row on screen. It runs after the frame, when the
  /// rows have been laid out at their new tops.
  void _revealActive() {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final index = _active;
      if (index < 0 || index >= _rowTops.length) return;
      final position = _scroll.position;
      if (index == 0) {
        position.jumpTo(position.minScrollExtent);
        return;
      }
      final top = _listPad + _rowTops[index];
      final bottom = top + _metrics.row;
      final viewport = position.viewportDimension;
      final target = top < position.pixels
          ? top
          : bottom > position.pixels + viewport
          ? bottom - viewport
          : position.pixels;
      position.jumpTo(
        target.clamp(position.minScrollExtent, position.maxScrollExtent),
      );
    });
  }

  KeyEventResult _onInputKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final rows = _rows;
    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      _setActive(rows.isEmpty ? 0 : (_active + 1).clamp(0, rows.length - 1));
      _revealActive();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      _setActive((_active - 1).clamp(0, math.max(0, rows.length - 1)));
      _revealActive();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      // Enter confirms an input method's composition, not a command.
      if (_query.value.isComposingRangeValid) return KeyEventResult.ignored;
      if (_active < rows.length) _select(rows[_active]);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _clearRecent() {
    setState(_recentIds.clear);
    _writeRecent();
    // The button goes away with the recents; keep focus in the palette.
    _input.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final t = BeuiTranslator.of(
      context,
      'commandPalette',
      beuiCommandPaletteMessages,
      widget.labels,
    );
    final dark = Theme.of(context).brightness == Brightness.dark;

    return BeuiOverlay(
      open: _open,
      barrier: true,
      // The source's scrim is a plain dim (bg-black/25, dark:bg-black/50). It
      // has no blur, to keep the page legible and cheap to paint.
      barrierColor: dark ? const Color(0x80000000) : const Color(0x40000000),
      barrierEnterDuration: _panelIn,
      barrierExitDuration: _panelOut,
      barrierCurve: beuiEaseOut,
      barrierLabel: t('close'),
      // Always given, so Escape stops here when the palette is controlled
      // and the owner refuses the close.
      onDismiss: () => _setOpen(false),
      enterDuration: _panelIn,
      exitDuration: _panelOut,
      overlayBuilder: (context, animation, link) =>
          _buildPanel(context, animation, t),
      child: widget.child ?? const SizedBox.shrink(),
    );
  }

  Widget _buildPanel(
    BuildContext context,
    Animation<double> animation,
    BeuiTranslator t,
  ) {
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final size = MediaQuery.sizeOf(context);

    final content = _panelContent(context, colors, t, reduce, size);

    return Positioned.fill(
      child: Padding(
        // pt-[18vh], inset-x-4 and bottom-4.
        padding: EdgeInsets.only(
          top: size.height * 0.18,
          left: 16,
          right: 16,
          bottom: 16,
        ),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 576), // max-w-xl
            child: Semantics(
              scopesRoute: true,
              namesRoute: true,
              explicitChildNodes: true,
              label: t('dialog'),
              child: AnimatedBuilder(
                animation: animation,
                child: content,
                builder: (context, child) {
                  // Enter: fade in and drop from 8px above. Exit: the same
                  // motion forward, from wherever the panel is.
                  final raw = animation.value.clamp(0.0, 1.0);
                  final exiting =
                      animation.status == AnimationStatus.reverse ||
                      animation.status == AnimationStatus.dismissed;
                  final p = exiting
                      ? 1 - beuiEaseOut.transform(1 - raw)
                      : beuiEaseOut.transform(raw);
                  return Opacity(
                    opacity: p.clamp(0.0, 1.0),
                    child: Transform.translate(
                      offset: Offset(0, reduce ? 0 : -_dropPx * (1 - p)),
                      child: child,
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

  Widget _panelContent(
    BuildContext context,
    BeuiColors colors,
    BeuiTranslator t,
    bool reduce,
    Size size,
  ) {
    final query = _query.text;
    final filtered = _filter(query);
    final known = widget.recent ? _recentItems : const <BeuiCommandItem>[];
    // Recents are listed only while the search is empty.
    final recentItems = query.trim().isEmpty
        ? known
        : const <BeuiCommandItem>[];
    final metrics = _metrics = _Metrics(MediaQuery.textScalerOf(context));
    final touch =
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.android;
    final resultsLabel = t('results');

    // Recent commands are listed once, at the top, not again in their group.
    final listedIds = {for (final item in recentItems) item.id};
    final byGroup = <String, List<BeuiCommandItem>>{};
    for (final item in filtered) {
      if (listedIds.contains(item.id)) continue;
      byGroup.putIfAbsent(item.group ?? resultsLabel, () => []).add(item);
    }
    final groups = [
      if (recentItems.isNotEmpty) _Group(t('recent'), recentItems),
      for (final entry in byGroup.entries) _Group(entry.key, entry.value),
    ];
    final rows = [for (final group in groups) ...group.items];

    // The list's height comes from the unfiltered items, so filtering keeps it.
    final unfilteredGroups = {
      for (final item in widget.items) item.group ?? resultsLabel,
    }.length;
    final listHeight = math.min(
      metrics.listHeight(
        unfilteredGroups + (known.isEmpty ? 0 : 1),
        widget.items.length,
      ),
      size.height * _listScreenShare,
    );

    final cursor = _cursorQuery == query
        ? rows.indexWhere((item) => item.id == _cursorId)
        : -1;
    if (cursor < 0) _cursorId = null;
    _active = math.max(0, cursor);
    _rows = rows;

    final hasIcons = widget.items.any((item) => item.icon != null);
    final rowTops = <double>[];
    final children = <Widget>[];
    var y = 0.0;
    var index = 0;
    for (var g = 0; g < groups.length; g++) {
      if (g > 0) {
        y += _groupGap;
        children.add(const SizedBox(height: _groupGap));
      }
      final group = groups[g];
      children.add(
        SizedBox(
          height: metrics.label,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 4), // px-3 pb-1
            child: Align(
              alignment: AlignmentDirectional.bottomStart,
              child: ExcludeSemantics(
                child: Text(
                  group.label,
                  style: TextStyle(
                    fontSize: 12, // text-xs
                    height: 16 / 12,
                    fontWeight: FontWeight.w500, // font-medium
                    color: colors.mutedForeground,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      y += metrics.label;
      for (final item in group.items) {
        final i = index++;
        rowTops.add(y);
        children.add(
          _CommandRow(
            key: ValueKey<String>('beui-command-row-${item.id}'),
            item: item,
            active: i == _active,
            hasIcons: hasIcons,
            height: metrics.row,
            colors: colors,
            onHover: () => _setActive(i),
            onTap: () => _select(item),
          ),
        );
        y += metrics.row;
      }
    }
    _rowTops = rowTops;

    final list = rows.isEmpty
        ? _emptyState(colors, widget.emptyMessage ?? t('empty'))
        : SingleChildScrollView(
            controller: _scroll,
            padding: const EdgeInsets.symmetric(
              vertical: _listPad,
              horizontal: 8, // px-2
            ),
            child: Stack(
              children: [
                if (_active < rowTops.length)
                  AnimatedPositioned(
                    // Keyed by the query: it glides between rows, and never
                    // flies across a list that was just filtered again.
                    key: ValueKey('beui-command-palette-highlight-$query'),
                    duration: reduce ? Duration.zero : _highlightDuration,
                    curve: beuiEaseOut,
                    left: 0,
                    right: 0,
                    top: rowTops[_active],
                    height: metrics.row,
                    child: DecoratedBox(
                      key: const ValueKey('beui-command-palette-highlight'),
                      decoration: BoxDecoration(
                        // bg-foreground/[0.06]: a light tint of the text colour.
                        color: colors.foreground.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(8), // rounded-lg
                      ),
                    ),
                  ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                ),
              ],
            ),
          );

    return Container(
      clipBehavior: Clip.antiAlias, // overflow-hidden
      decoration: BoxDecoration(
        color: colors.background, // bg-background
        borderRadius: BorderRadius.circular(16), // rounded-2xl
        border: Border.all(color: colors.border),
        boxShadow: const [
          // shadow-[0_16px_48px_-12px_rgb(0_0_0/0.25)]
          BoxShadow(
            color: Color(0x40000000),
            offset: Offset(0, 16),
            blurRadius: 40.69,
            spreadRadius: -12,
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SearchRow(
              controller: _query,
              focusNode: _input,
              placeholder: widget.placeholder ?? t('placeholder'),
              colors: colors,
              onChanged: (_) {
                // The highlight returns to the first match of the new query.
                setState(() {});
                _revealActive();
              },
              touch: touch,
              onKeyEvent: _onInputKey,
            ),
            SizedBox(
              height: listHeight,
              child: Semantics(
                label: t('list'),
                container: true,
                explicitChildNodes: true,
                child: list,
              ),
            ),
            // Key hints are for keyboards, so touch keeps only Clear recent.
            if (!touch || known.isNotEmpty)
              _Footer(
                touch: touch,
                colors: colors,
                navigate: t('navigate'),
                select: t('select'),
                dismiss: t('dismiss'),
                clearRecentLabel: known.isEmpty ? null : t('clearRecent'),
                onClearRecent: _clearRecent,
              ),
          ],
        ),
      ),
    );
  }

  Widget _emptyState(BeuiColors colors, String message) {
    // Scrolls if large text needs more than the list's height.
    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(
              child: Container(
                width: 40, // size-10
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: colors.border),
                ),
                child: Icon(
                  LucideIcons.search,
                  size: 16,
                  color: colors.mutedForeground,
                ),
              ),
            ),
            const SizedBox(height: 12), // gap-3
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: colors.mutedForeground),
            ),
            // A live region around an empty box never speaks, so the announcer
            // carries the message.
            BeuiAnnouncer(message),
          ],
        ),
      ),
    );
  }
}

class _SearchRow extends StatelessWidget {
  const _SearchRow({
    required this.controller,
    required this.focusNode,
    required this.placeholder,
    required this.colors,
    required this.onChanged,
    required this.touch,
    required this.onKeyEvent,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String placeholder;
  final BeuiColors colors;
  final ValueChanged<String> onChanged;

  /// Text is 16px on touch, so a phone browser does not zoom in on the field.
  final bool touch;
  final KeyEventResult Function(FocusNode, KeyEvent) onKeyEvent;

  @override
  Widget build(BuildContext context) {
    // `h-12` sits on the input; the row adds the 1px border-b beneath it.
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16), // px-4
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
      child: Row(
        children: [
          Icon(LucideIcons.search, size: 16, color: colors.mutedForeground),
          const SizedBox(width: 12), // gap-3
          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48), // h-12
              child: Center(
                heightFactor: 1,
                child: Focus(
                  onKeyEvent: onKeyEvent,
                  includeSemantics: false,
                  child: MergeSemantics(
                    child: Semantics(
                      // The hint names an empty field, and leaves with it.
                      label: controller.text.isEmpty ? null : placeholder,
                      child: TextField(
                        controller: controller,
                        focusNode: focusNode,
                        autofocus: true,
                        onChanged: onChanged,
                        style: TextStyle(
                          fontSize: touch ? 16 : 14,
                          color: colors.foreground,
                        ),
                        cursorColor: colors.foreground,
                        decoration: InputDecoration(
                          isCollapsed: true,
                          border: InputBorder.none,
                          hintText: placeholder,
                          hintStyle: TextStyle(
                            fontSize: touch ? 16 : 14,
                            color: colors.mutedForeground,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CommandRow extends StatelessWidget {
  const _CommandRow({
    required this.item,
    required this.active,
    required this.hasIcons,
    required this.height,
    required this.colors,
    required this.onHover,
    required this.onTap,
    super.key,
  });

  final BeuiCommandItem item;
  final bool active;
  final bool hasIcons;
  final double height;
  final BeuiColors colors;
  final VoidCallback onHover;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = active ? colors.foreground : colors.mutedForeground;
    // The semantics node carries the label and the tap. The visible content is
    // excluded, so a screen reader reads each option once, and can choose it.
    return Semantics(
      button: true,
      selected: active,
      label: item.label,
      onTap: onTap,
      child: ExcludeSemantics(
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => onHover(),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: SizedBox(
              height: height,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12), // px-3
                child: AnimatedDefaultTextStyle(
                  duration: const Duration(
                    milliseconds: 150,
                  ), // transition-colors
                  curve: beuiEaseOut,
                  // Merged into the theme's style: AnimatedDefaultTextStyle
                  // replaces it, which would drop the app's font family.
                  style: DefaultTextStyle.of(context).style.merge(
                    TextStyle(
                      fontSize: 14, // text-sm
                      height: 20 / 14,
                      color: color,
                    ),
                  ),
                  child: Row(
                    children: [
                      if (item.icon != null)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 12),
                          child: Icon(item.icon, size: 16, color: color),
                        )
                      else if (hasIcons)
                        const SizedBox(width: 28), // 16 + gap-3
                      Expanded(
                        child: Text(
                          item.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (item.badge != null) ...[
                        const SizedBox(width: 12), // gap-3
                        item.badge!,
                      ],
                      if (item.hint != null) ...[
                        const SizedBox(width: 12),
                        _Kbd(label: item.hint!, colors: colors, onRow: true),
                      ],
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

class _Footer extends StatelessWidget {
  const _Footer({
    required this.touch,
    required this.colors,
    required this.navigate,
    required this.select,
    required this.dismiss,
    required this.clearRecentLabel,
    required this.onClearRecent,
  });

  final bool touch;
  final BeuiColors colors;
  final String navigate;
  final String select;
  final String dismiss;
  final String? clearRecentLabel;
  final VoidCallback onClearRecent;

  @override
  Widget build(BuildContext context) {
    final hint = TextStyle(fontSize: 12, color: colors.mutedForeground);
    return Container(
      constraints: const BoxConstraints(minHeight: 40), // h-10
      padding: const EdgeInsets.symmetric(horizontal: 16), // px-4
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: Row(
        children: [
          // A narrow panel cuts the hints short rather than overflowing.
          Expanded(
            child: touch
                ? const SizedBox.shrink()
                : ExcludeSemantics(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      physics: const NeverScrollableScrollPhysics(),
                      child: Row(
                        children: [
                          _Kbd(label: '↑', colors: colors),
                          const SizedBox(width: 4),
                          _Kbd(label: '↓', colors: colors),
                          const SizedBox(width: 6),
                          Text(navigate, style: hint),
                          const SizedBox(width: 16), // gap-4
                          _Kbd(label: '↵', colors: colors),
                          const SizedBox(width: 6),
                          Text(select, style: hint),
                        ],
                      ),
                    ),
                  ),
          ),
          if (clearRecentLabel != null) ...[
            Semantics(
              button: true,
              label: clearRecentLabel,
              onTap: onClearRecent,
              child: ExcludeSemantics(
                child: InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: onClearRecent,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    child: Text(clearRecentLabel!, style: hint),
                  ),
                ),
              ),
            ),
            if (!touch) const SizedBox(width: 16),
          ],
          if (!touch)
            ExcludeSemantics(
              child: Row(
                children: [
                  _Kbd(label: 'Esc', colors: colors),
                  const SizedBox(width: 6),
                  Text(dismiss, style: hint),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// A keyboard key chip (source `KEY`): 20px tall, 11px, a 1px border.
class _Kbd extends StatelessWidget {
  const _Kbd({required this.label, required this.colors, this.onRow = false});

  final String label;
  final BeuiColors colors;

  /// Inside a row the chip sits on the background, not the panel.
  final bool onRow;

  @override
  Widget build(BuildContext context) {
    // h-5 min-w-5, growing with larger text. The label is centred inside a box
    // that hugs it: a Container with an alignment would fill its row.
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: onRow ? colors.background : null,
          border: Border.all(color: colors.border),
          borderRadius: BorderRadius.circular(6), // rounded-md
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4), // px-1
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              label,
              style: TextStyle(fontSize: 11, color: colors.mutedForeground),
            ),
          ),
        ),
      ),
    );
  }
}
