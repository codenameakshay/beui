import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../locale/beui_locale.dart';
import '../theme/beui_agent_theme.dart';
import '../theme/beui_colors.dart';
import '../tokens/icons.dart';
import '../overlay/beui_overlay.dart';
import '../tokens/motion.dart';
import '_anchored_panel.dart';
import '_announcer.dart';
import '_corner_morph.dart';
import '_input_modality.dart';
import '_layout_glide.dart';
import '_engine.dart';
import '_focus_ring.dart';
import '_hit_target.dart';
import 'menu/_menu_highlight.dart';
import 'tooltip.dart';

/// English strings for [BeuiAiSidebar]. Override with `labels`.
const Map<String, String> beuiAiSidebarMessages = {
  'label': 'Resources',
  'rename': 'Rename',
  'renameItem': 'Rename {item}',
  'actions': 'Actions for {item}',
  'moveUp': 'Move up',
  'moveDown': 'Move down',
  'moveInto': 'Move into {target}',
  'moveOut': 'Move out',
  'moveToTop': 'Move to top level',
  'movePending': 'Wait for the current move to finish.',
  'movedBefore': 'Moved {item} before {target}.',
  'movedInside': 'Moved {item} inside {target}.',
  'movedAfter': 'Moved {item} after {target}.',
  'movedToTop': 'Moved {item} to the top level.',
  'moveFailed': 'Move failed. {item} was restored.',
  'renameFailed': 'Rename failed. {item} was restored.',
  'unnamedItem': 'item',
};

// ---------------------------------------------------------------------------
// Public types
// ---------------------------------------------------------------------------

/// Kind of a [BeuiSidebarResource] node — mirrors source `SidebarResourceKind`.
enum BeuiSidebarResourceKind {
  /// Container that can hold children (folder glyph).
  folder,

  /// Container that can hold children (project glyph — same as folder).
  project,

  /// Selectable leaf (file glyph).
  file,

  /// Selectable leaf (bookmark glyph).
  bookmark,
}

/// One node in a [BeuiAiSidebar] resource tree — the Flutter port of
/// `SidebarResource`.
@immutable
class BeuiSidebarResource {
  /// Creates a resource descriptor.
  const BeuiSidebarResource({
    required this.id,
    required this.label,
    required this.kind,
    this.children,
    this.disabled = false,
  });

  /// Stable identity within the tree.
  final String id;

  /// Display label (also the rename draft seed).
  final String label;

  /// Visual / structural kind.
  final BeuiSidebarResourceKind kind;

  /// Nested resources. Only [BeuiSidebarResourceKind.folder] /
  /// [BeuiSidebarResourceKind.project] kinds accept children on
  /// "inside" moves; empty containers still expand/collapse.
  final List<BeuiSidebarResource>? children;

  /// When true, the row is non-interactive (no select / rename / move).
  final bool disabled;

  /// Whether this kind can own children (`folder` / `project`).
  bool get canContain =>
      kind == BeuiSidebarResourceKind.folder ||
      kind == BeuiSidebarResourceKind.project;

  /// Copy with replaced fields.
  BeuiSidebarResource copyWith({
    String? id,
    String? label,
    BeuiSidebarResourceKind? kind,
    List<BeuiSidebarResource>? children,
    bool? disabled,
  }) {
    return BeuiSidebarResource(
      id: id ?? this.id,
      label: label ?? this.label,
      kind: kind ?? this.kind,
      children: children ?? this.children,
      disabled: disabled ?? this.disabled,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BeuiSidebarResource &&
        other.id == id &&
        other.label == label &&
        other.kind == kind &&
        other.disabled == disabled &&
        listEquals(other.children, children);
  }

  @override
  int get hashCode => Object.hash(
    id,
    label,
    kind,
    disabled,
    children == null ? null : Object.hashAll(children!),
  );
}

/// Where a moved item lands relative to a drop target — source
/// `SidebarResourceDropPosition`.
enum BeuiSidebarResourceDropPosition {
  /// Insert as a sibling before the target.
  before,

  /// Insert as the last child of the target (folders / projects only).
  inside,

  /// Insert as a sibling after the target.
  after,
}

/// A request to relocate [itemId] relative to [targetId] — source
/// `SidebarResourceMove`.
@immutable
class BeuiSidebarResourceMove {
  /// Creates a move descriptor.
  const BeuiSidebarResourceMove({
    required this.itemId,
    required this.targetId,
    required this.position,
  });

  /// Id of the resource being moved.
  final String itemId;

  /// Id of the reference resource, or `null` for top-level append.
  final String? targetId;

  /// Relative placement against [targetId].
  final BeuiSidebarResourceDropPosition position;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BeuiSidebarResourceMove &&
        other.itemId == itemId &&
        other.targetId == targetId &&
        other.position == position;
  }

  @override
  int get hashCode => Object.hash(itemId, targetId, position);
}

/// The moves a row can make right now — the same four the keyboard offers on
/// Alt+Shift+Arrow. A pointer drag is the fast path; the row menu carries them
/// too, for a finger that has no drag. Null fields are moves this row cannot
/// make from where it sits. Source `SidebarResourceMoveCommands`.
@immutable
class BeuiSidebarResourceMoveCommands {
  /// Creates the moves for one row.
  const BeuiSidebarResourceMoveCommands({
    this.up,
    this.down,
    this.into,
    this.out,
  });

  /// Moves the row above the row before it.
  final VoidCallback? up;

  /// Moves the row below the row after it.
  final VoidCallback? down;

  /// Moves the row into the folder or project above it. [label] names that
  /// folder in the menu.
  final ({String label, VoidCallback run})? into;

  /// Moves the row out of its parent, just after it.
  final VoidCallback? out;
}

/// Menu callbacks handed to [BeuiAiSidebar.menuBuilder] — source
/// `SidebarResourceMenuControls`.
@immutable
class BeuiSidebarResourceMenuControls {
  /// Creates menu controls for one open row menu.
  const BeuiSidebarResourceMenuControls({
    required this.close,
    required this.rename,
    this.moves = const BeuiSidebarResourceMoveCommands(),
  });

  /// Dismisses the overflow menu.
  final VoidCallback close;

  /// Closes the menu and starts inline rename for that row.
  final VoidCallback rename;

  /// The moves this row can make right now.
  final BeuiSidebarResourceMoveCommands moves;
}

// ---------------------------------------------------------------------------
// Tree helpers (pure — mirrored from the source)
// ---------------------------------------------------------------------------

/// Flatten [items] respecting [expanded] folder ids.
List<_FlatResource> _flatten(
  List<BeuiSidebarResource> items,
  Set<String> expanded, {
  int depth = 0,
  String? parentId,
}) {
  final out = <_FlatResource>[];
  for (final item in items) {
    out.add(_FlatResource(item: item, depth: depth, parentId: parentId));
    final kids = item.children;
    if (kids != null && kids.isNotEmpty && expanded.contains(item.id)) {
      out.addAll(_flatten(kids, expanded, depth: depth + 1, parentId: item.id));
    }
  }
  return out;
}

/// Depth-first find by [id].
BeuiSidebarResource? beuiSidebarFind(
  List<BeuiSidebarResource> items,
  String id,
) {
  for (final item in items) {
    if (item.id == id) return item;
    final kids = item.children;
    if (kids != null) {
      final child = beuiSidebarFind(kids, id);
      if (child != null) return child;
    }
  }
  return null;
}

/// Whether [item] (or any descendant) has [id].
bool beuiSidebarContains(BeuiSidebarResource item, String id) {
  if (item.id == id) return true;
  final kids = item.children;
  if (kids == null) return false;
  return kids.any((c) => beuiSidebarContains(c, id));
}

/// Remove [id] from the tree. Returns the new list and the removed node.
({List<BeuiSidebarResource> items, BeuiSidebarResource? removed})
beuiSidebarRemove(List<BeuiSidebarResource> items, String id) {
  BeuiSidebarResource? removed;
  final next = <BeuiSidebarResource>[];
  for (final item in items) {
    if (item.id == id) {
      removed = item;
      continue;
    }
    final kids = item.children;
    if (kids != null && kids.isNotEmpty) {
      final childResult = beuiSidebarRemove(kids, id);
      if (childResult.removed != null) {
        removed = childResult.removed;
        next.add(item.copyWith(children: childResult.items));
        continue;
      }
    }
    next.add(item);
  }
  return (items: next, removed: removed);
}

/// Insert [resource] relative to [targetId] / [position].
List<BeuiSidebarResource> beuiSidebarInsert(
  List<BeuiSidebarResource> items,
  BeuiSidebarResource resource,
  String? targetId,
  BeuiSidebarResourceDropPosition position,
) {
  if (targetId == null) return [...items, resource];

  final next = <BeuiSidebarResource>[];
  for (final item in items) {
    if (item.id == targetId) {
      switch (position) {
        case BeuiSidebarResourceDropPosition.before:
          next
            ..add(resource)
            ..add(item);
        case BeuiSidebarResourceDropPosition.after:
          next
            ..add(item)
            ..add(resource);
        case BeuiSidebarResourceDropPosition.inside:
          next.add(item.copyWith(children: [...?item.children, resource]));
      }
      continue;
    }
    final kids = item.children;
    if (kids != null && kids.isNotEmpty) {
      next.add(
        item.copyWith(
          children: beuiSidebarInsert(kids, resource, targetId, position),
        ),
      );
    } else {
      next.add(item);
    }
  }
  return next;
}

/// Apply a [move], returning `null` when illegal.
List<BeuiSidebarResource>? beuiSidebarMove(
  List<BeuiSidebarResource> items,
  BeuiSidebarResourceMove move,
) {
  final source = beuiSidebarFind(items, move.itemId);
  if (source == null || source.disabled) return null;
  if (move.targetId != null && beuiSidebarContains(source, move.targetId!)) {
    return null;
  }

  final target = move.targetId != null
      ? beuiSidebarFind(items, move.targetId!)
      : null;
  if (move.position == BeuiSidebarResourceDropPosition.inside &&
      (target == null || target.disabled || !target.canContain)) {
    return null;
  }

  final removed = beuiSidebarRemove(items, move.itemId);
  if (removed.removed == null) return null;
  return beuiSidebarInsert(
    removed.items,
    removed.removed!,
    move.targetId,
    move.position,
  );
}

/// Rename [id] to [label] throughout the tree.
List<BeuiSidebarResource> beuiSidebarRename(
  List<BeuiSidebarResource> items,
  String id,
  String label,
) {
  return [
    for (final item in items)
      item.copyWith(
        label: item.id == id ? label : item.label,
        children: item.children != null
            ? beuiSidebarRename(item.children!, id, label)
            : null,
      ),
  ];
}

/// Puts [id] back where it was in [before], keeping every other change that
/// [items] has seen since.
List<BeuiSidebarResource> _putBack(
  List<BeuiSidebarResource> items,
  List<BeuiSidebarResource> before,
  String id,
) {
  ({List<BeuiSidebarResource> siblings, String? parent})? home(
    List<BeuiSidebarResource> level,
    String? parent,
  ) {
    if (level.any((item) => item.id == id)) {
      return (siblings: level, parent: parent);
    }
    for (final item in level) {
      final found = home(item.children ?? const [], item.id);
      if (found != null) return found;
    }
    return null;
  }

  final place = home(before, null);
  final taken = beuiSidebarRemove(items, id);
  final resource = taken.removed;
  if (place == null || resource == null) return items;
  final index = place.siblings.indexWhere((item) => item.id == id);
  // Before the nearest old neighbour that still has the same parent.
  final level = place.parent == null
      ? taken.items
      : beuiSidebarFind(taken.items, place.parent!)?.children ?? const [];
  bool here(BeuiSidebarResource item) => level.any((at) => at.id == item.id);
  for (final next in place.siblings.skip(index + 1)) {
    if (here(next)) {
      return beuiSidebarInsert(
        taken.items,
        resource,
        next.id,
        BeuiSidebarResourceDropPosition.before,
      );
    }
  }
  final parent = place.parent;
  return beuiSidebarInsert(
    taken.items,
    resource,
    parent != null && beuiSidebarFind(taken.items, parent) != null
        ? parent
        : null,
    BeuiSidebarResourceDropPosition.inside,
  );
}

// ---------------------------------------------------------------------------
// Internal flat row
// ---------------------------------------------------------------------------

@immutable
class _FlatResource {
  const _FlatResource({
    required this.item,
    required this.depth,
    required this.parentId,
  });

  final BeuiSidebarResource item;
  final int depth;
  final String? parentId;
}

/// A move the parent is showing on top of controlled [items] that have not
/// caught up yet. Source `optimistic`.
@immutable
class _Optimistic {
  const _Optimistic(this.base, this.items);

  /// The controlled list the move was made from.
  final List<BeuiSidebarResource> base;

  /// The tree with the move applied.
  final List<BeuiSidebarResource> items;
}

/// Where a dragged row would land. A null [id] is the top level, at the end.
@immutable
class _DropTarget {
  const _DropTarget(this.id, this.position);

  final String? id;
  final BeuiSidebarResourceDropPosition position;
}

String _movedKey(BeuiSidebarResourceDropPosition position) =>
    switch (position) {
      BeuiSidebarResourceDropPosition.before => 'movedBefore',
      BeuiSidebarResourceDropPosition.inside => 'movedInside',
      BeuiSidebarResourceDropPosition.after => 'movedAfter',
    };

// ---------------------------------------------------------------------------
// Keys / constants
// ---------------------------------------------------------------------------

/// Root key for the AI sidebar tree.
@visibleForTesting
const beuiAiSidebarKey = ValueKey<String>('beui.ai-sidebar');

/// Row key for [id] (used by tests and focus).
@visibleForTesting
ValueKey<String> beuiAiSidebarRowKey(String id) =>
    ValueKey<String>('beui.ai-sidebar.row.$id');

/// Inline-rename field key for [id].
@visibleForTesting
ValueKey<String> beuiAiSidebarRenameKey(String id) =>
    ValueKey<String>('beui.ai-sidebar.rename.$id');

const _indentPerDepth = 16.0;
const _basePadLeft = 12.0;
const _rowMinHeight = 36.0;

/// The one dimming a disabled row gets: the whole row at `opacity-45`, applied
/// once to each colour it paints. Source `disabled:opacity-45`.
const _disabledOpacity = 0.45;

/// The gap between a marquee label and its repeat. Source `gap-6`.
const _marqueeGap = 24.0;

/// How long a marquee label rests at its end before it starts again. Source
/// `repeatDelay: 2`.
const _marqueeHold = Duration(seconds: 2);

/// How long a marquee label takes to return to the start when it stops. Source
/// `ROW_REVEAL`.
const _marqueeReturn = Duration(milliseconds: 160);

// ---------------------------------------------------------------------------
// BeuiAiSidebar
// ---------------------------------------------------------------------------

/// A collapsible AI workspace resource tree — the Flutter port of beUI's
/// `ai-sidebar`.
///
/// Renders a hierarchical list of [BeuiSidebarResource] nodes (folders,
/// projects, files, bookmarks) with:
///
/// - **Expand / collapse** for containers (`folder` / `project`)
/// - **Selection** for leaves (`file` / `bookmark`) via [activeId] /
///   [onActiveChange]
/// - **Inline rename** (double-tap leaf, F2, or the row menu's Rename)
/// - **Keyboard navigation** (↑/↓, Home/End, ←/→ expand/collapse, Enter/Space)
/// - **Moves** by pointer drag (drop before, inside or after a row, or onto
///   the top-level zone), by Alt+Shift+arrows, and by the row menu's Move
///   commands, which is how a touch device moves a row
/// - **Moves that fail roll back**: [onMove] that throws restores the tree and
///   announces it
/// - **Marquee labels** that travel while a row is hovered or its menu is open
///
/// Controlled when [items] / [activeId] are non-null; otherwise seeded by
/// [defaultItems] / [defaultActiveId]. [onMove] may return a [Future] — reject
/// it to roll the optimistic tree back ([onMoveError]).
///
/// ### Scrolling: the consumer owns the viewport
///
/// By default this renders a plain shrink-wrapping [Column] of every visible
/// row and **provides no scroll container of its own** — a 200-node tree is
/// 7,200 logical pixels tall and will overflow whatever box you put it in. That
/// is deliberate: a sidebar is normally one section of a larger scrolling pane,
/// and nesting scrollables is worse than not having one.
///
/// Either wrap it yourself:
///
/// ```dart
/// Expanded(child: SingleChildScrollView(child: BeuiAiSidebar(...)))
/// ```
///
/// or set [maxHeight] and let the widget cap and scroll itself, with a bottom
/// fade so the clipped rows read as "more".
class BeuiAiSidebar extends StatefulWidget {
  /// Creates an AI workspace resource sidebar.
  const BeuiAiSidebar({
    this.items,
    this.defaultItems = const [],
    this.onItemsChange,
    this.onMove,
    this.onMoveError,
    this.onRename,
    this.onRenameError,
    this.activeId,
    this.defaultActiveId,
    this.onActiveChange,
    this.defaultExpandedIds = const [],
    this.iconBuilder,
    this.menuBuilder,
    this.emptyPlaceholder,
    this.maxHeight,
    this.semanticLabel,
    this.labels,
    super.key,
  });

  /// Controlled tree. When non-null, keep it in sync via [onItemsChange].
  ///
  /// A move shows at once, on top of these items, until they change. Setting
  /// this back to null hands control to the widget, which keeps the tree it
  /// last showed.
  final List<BeuiSidebarResource>? items;

  /// Uncontrolled seed tree (ignored when [items] is set).
  final List<BeuiSidebarResource> defaultItems;

  /// Fires after any local tree mutation (move / rename).
  final ValueChanged<List<BeuiSidebarResource>>? onItemsChange;

  /// Called after an optimistic move is applied. Throw / reject to roll back.
  final FutureOr<void> Function(BeuiSidebarResourceMove move)? onMove;

  /// Called when [onMove] fails (after the tree is restored).
  final void Function(Object error, BeuiSidebarResourceMove move)? onMoveError;

  /// Called after an optimistic rename. Throw / reject to roll back.
  final FutureOr<void> Function(BeuiSidebarResource item, String label)?
  onRename;

  /// Called when [onRename] fails (after the tree is restored). When null,
  /// the error is reported via [FlutterError.reportError] instead of being
  /// silently dropped.
  final void Function(Object error, BeuiSidebarResource item, String label)?
  onRenameError;

  /// Controlled selection id (leaves). Setting it back to null clears the
  /// selection, instead of falling back to the id the widget last chose.
  final String? activeId;

  /// Uncontrolled initial selection.
  final String? defaultActiveId;

  /// Selection callback (leaves and any explicit select).
  final ValueChanged<String>? onActiveChange;

  /// Folder / project ids expanded on first build.
  final List<String> defaultExpandedIds;

  /// Override the default kind glyph. Receives the resource and whether its
  /// container is currently expanded.
  final Widget Function(BeuiSidebarResource item, {required bool expanded})?
  iconBuilder;

  /// Custom overflow menu body. Defaults to Rename, then the moves the row can
  /// make right now.
  final Widget Function(
    BeuiSidebarResource item,
    BeuiSidebarResourceMenuControls controls,
  )?
  menuBuilder;

  /// Shown when the tree has no rows at all. Defaults to a muted
  /// "No resources yet".
  ///
  /// An empty tree used to render as a zero-height box, which is
  /// indistinguishable from a layout bug.
  final Widget? emptyPlaceholder;

  /// Caps the tree's height and scrolls it, with a bottom fade.
  ///
  /// Null (the default) keeps the source behaviour: the tree shrink-wraps and
  /// the consumer owns the viewport. See the class docs.
  final double? maxHeight;

  /// Accessible name for the tree. Wins over [labels]. Null uses the `label`
  /// string (source `ariaLabel`, default "Resources").
  final String? semanticLabel;

  /// Overrides for any string in [beuiAiSidebarMessages].
  final Map<String, String>? labels;

  @override
  State<BeuiAiSidebar> createState() => _BeuiAiSidebarState();
}

class _BeuiAiSidebarState extends State<BeuiAiSidebar> {
  late List<BeuiSidebarResource> _internalItems =
      List<BeuiSidebarResource>.from(widget.items ?? widget.defaultItems);
  late String? _internalActiveId = widget.defaultActiveId;
  late Set<String> _expanded = {...widget.defaultExpandedIds};
  _Optimistic? _optimistic;
  String? _focusedId;
  String? _menuOpenId;
  String? _renamingId;
  String? _draggingId;
  _DropTarget? _dropTarget;
  String _announcement = '';
  bool _movePending = false;

  final Map<String, FocusNode> _rowFocus = {};

  List<BeuiSidebarResource> get _rendered {
    final items = widget.items;
    if (items == null) return _internalItems;
    final optimistic = _optimistic;
    return optimistic != null && identical(optimistic.base, items)
        ? optimistic.items
        : items;
  }

  String? get _selectedId => widget.activeId ?? _internalActiveId;

  List<_FlatResource> get _flat => _flatten(_rendered, _expanded);

  BeuiTranslator get _t => BeuiTranslator.of(
    context,
    'aiSidebar',
    beuiAiSidebarMessages,
    widget.labels,
  );

  FocusNode _focusFor(String id) =>
      _rowFocus.putIfAbsent(id, () => FocusNode(debugLabel: 'ai-sidebar-$id'));

  @override
  void didUpdateWidget(BeuiAiSidebar old) {
    super.didUpdateWidget(old);
    final items = widget.items;
    if (items == null && old.items != null) {
      // Back to uncontrolled: keep the tree the parent last showed, with any
      // move still in flight applied, rather than a stale pre-control tree.
      final optimistic = _optimistic;
      _internalItems =
          optimistic != null && identical(optimistic.base, old.items)
          ? optimistic.items
          : old.items!;
      _optimistic = null;
    } else if (_optimistic != null && !identical(_optimistic!.base, items)) {
      // The parent sent new items: they replace the optimistic overlay.
      _optimistic = null;
    }
    if (widget.activeId == null && old.activeId != null) {
      // A controlled selection going back to null clears the state.
      _internalActiveId = null;
    }
  }

  @override
  void dispose() {
    for (final n in _rowFocus.values) {
      n.dispose();
    }
    super.dispose();
  }

  void _updateItems(List<BeuiSidebarResource> next) {
    final items = widget.items;
    setState(() {
      if (items == null) {
        _internalItems = next;
      } else {
        _optimistic = identical(next, items) ? null : _Optimistic(items, next);
      }
    });
    widget.onItemsChange?.call(next);
  }

  void _announce(String message) {
    if (!mounted) return;
    setState(() => _announcement = message);
  }

  void _select(String id) {
    if (widget.activeId == null) {
      setState(() => _internalActiveId = id);
    }
    widget.onActiveChange?.call(id);
  }

  void _toggle(String id) {
    setState(() {
      if (_expanded.contains(id)) {
        _expanded.remove(id);
      } else {
        _expanded.add(id);
      }
      // Copy so == checks see a new set identity when needed.
      _expanded = {..._expanded};
    });
  }

  void _focusRow(String id) {
    setState(() => _focusedId = id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final node = _rowFocus[id];
      if (node != null && node.canRequestFocus) {
        node.requestFocus();
        beuiMenuReveal(node.context);
      }
    });
  }

  Future<void> _performMove(BeuiSidebarResourceMove move) async {
    final t = _t;
    if (_movePending) {
      _announce(t('movePending'));
      return;
    }
    final before = _rendered;
    final next = beuiSidebarMove(before, move);
    if (next == null) return;

    _movePending = true;
    _updateItems(next);
    setState(() {
      _dropTarget = null;
      _draggingId = null;
    });
    final moved = beuiSidebarFind(before, move.itemId);
    final target = move.targetId != null
        ? beuiSidebarFind(before, move.targetId!)
        : null;
    final item = moved?.label ?? t('unnamedItem');
    _announce(
      target != null
          ? t(_movedKey(move.position), {'item': item, 'target': target.label})
          : t('movedToTop', {'item': item}),
    );

    try {
      await widget.onMove?.call(move);
    } catch (error) {
      if (mounted) {
        final now = _rendered;
        _updateItems(
          identical(now, next) ? before : _putBack(now, before, move.itemId),
        );
        _announce(t('moveFailed', {'item': item}));
      }
      widget.onMoveError?.call(error, move);
    } finally {
      _movePending = false;
    }
  }

  Future<void> _commitRename(_FlatResource row, String label) async {
    final trimmed = label.trim();
    setState(() => _renamingId = null);
    if (trimmed.isEmpty || trimmed == row.item.label) return;
    final t = _t;
    final before = _rendered;
    final next = beuiSidebarRename(before, row.item.id, trimmed);
    _updateItems(next);
    try {
      await widget.onRename?.call(row.item, trimmed);
    } catch (error) {
      if (mounted) {
        // Only this name goes back: another edit may have landed meanwhile.
        final now = _rendered;
        _updateItems(
          identical(now, next)
              ? before
              : beuiSidebarRename(now, row.item.id, row.item.label),
        );
        _announce(t('renameFailed', {'item': row.item.label}));
      }
      if (widget.onRenameError != null) {
        widget.onRenameError!(error, row.item, trimmed);
      } else {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            library: 'beui',
            context: ErrorDescription('while committing a sidebar rename'),
          ),
        );
      }
    }
  }

  /// The moves [row] can make right now, computed from the flat list.
  BeuiSidebarResourceMoveCommands _movesFor(
    _FlatResource row,
    List<_FlatResource> flat,
    int index,
  ) {
    if (row.item.disabled) return const BeuiSidebarResourceMoveCommands();
    final previous = index > 0 ? flat[index - 1] : null;
    final next = index < flat.length - 1 ? flat[index + 1] : null;
    final parentId = row.parentId;
    return BeuiSidebarResourceMoveCommands(
      up: previous == null
          ? null
          : () => unawaited(
              _performMove(
                BeuiSidebarResourceMove(
                  itemId: row.item.id,
                  targetId: previous.item.id,
                  position: BeuiSidebarResourceDropPosition.before,
                ),
              ),
            ),
      down: next == null
          ? null
          : () => unawaited(
              _performMove(
                BeuiSidebarResourceMove(
                  itemId: row.item.id,
                  targetId: next.item.id,
                  position: BeuiSidebarResourceDropPosition.after,
                ),
              ),
            ),
      // Only offer the reparent when it lands somewhere new — the row above a
      // folder's first child is the folder it already lives in.
      into:
          previous != null &&
              previous.item.canContain &&
              previous.item.id != parentId
          ? (
              label: previous.item.label,
              run: () {
                setState(() => _expanded = {..._expanded, previous.item.id});
                unawaited(
                  _performMove(
                    BeuiSidebarResourceMove(
                      itemId: row.item.id,
                      targetId: previous.item.id,
                      position: BeuiSidebarResourceDropPosition.inside,
                    ),
                  ),
                );
              },
            )
          : null,
      out: parentId == null
          ? null
          : () => unawaited(
              _performMove(
                BeuiSidebarResourceMove(
                  itemId: row.item.id,
                  targetId: parentId,
                  position: BeuiSidebarResourceDropPosition.after,
                ),
              ),
            ),
    );
  }

  /// Whether [draggedId] may be dropped on [targetId]: not on itself, and not
  /// on one of its own descendants.
  bool _canDrop(String draggedId, String targetId) {
    if (draggedId == targetId) return false;
    final source = beuiSidebarFind(_rendered, draggedId);
    return source != null && !beuiSidebarContains(source, targetId);
  }

  void _setDropTarget(_DropTarget target) {
    final current = _dropTarget;
    if (current != null &&
        current.id == target.id &&
        current.position == target.position) {
      return;
    }
    setState(() => _dropTarget = target);
  }

  void _dropOn(String draggedId) {
    final target = _dropTarget;
    if (target == null) return;
    unawaited(
      _performMove(
        BeuiSidebarResourceMove(
          itemId: draggedId,
          targetId: target.id,
          position: target.position,
        ),
      ),
    );
  }

  KeyEventResult _onRowKey(KeyEvent event, _FlatResource row) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    // A held arrow keeps moving. Nothing else repeats.
    if (event is KeyRepeatEvent &&
        key != LogicalKeyboardKey.arrowDown &&
        key != LogicalKeyboardKey.arrowUp) {
      return KeyEventResult.ignored;
    }
    final flat = _flat;
    final index = flat.indexWhere((r) => r.item.id == row.item.id);
    final previous = index > 0 ? flat[index - 1] : null;
    final next = index >= 0 && index < flat.length - 1 ? flat[index + 1] : null;
    final moveModifier =
        HardwareKeyboard.instance.isAltPressed &&
        HardwareKeyboard.instance.isShiftPressed;

    if (key == LogicalKeyboardKey.arrowDown && !moveModifier && next != null) {
      _focusRow(next.item.id);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp &&
        !moveModifier &&
        previous != null) {
      _focusRow(previous.item.id);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.home && flat.isNotEmpty) {
      _focusRow(flat.first.item.id);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.end && flat.isNotEmpty) {
      _focusRow(flat.last.item.id);
      return KeyEventResult.handled;
    }

    if (row.item.disabled) {
      if (key == LogicalKeyboardKey.arrowLeft && row.parentId != null) {
        _focusRow(row.parentId!);
        return KeyEventResult.handled;
      }
      if (moveModifier ||
          key == LogicalKeyboardKey.arrowRight ||
          key == LogicalKeyboardKey.enter ||
          key == LogicalKeyboardKey.space ||
          key == LogicalKeyboardKey.f2 ||
          key == LogicalKeyboardKey.contextMenu ||
          (HardwareKeyboard.instance.isShiftPressed &&
              key == LogicalKeyboardKey.f10)) {
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    if (moveModifier && key == LogicalKeyboardKey.arrowUp && previous != null) {
      unawaited(
        _performMove(
          BeuiSidebarResourceMove(
            itemId: row.item.id,
            targetId: previous.item.id,
            position: BeuiSidebarResourceDropPosition.before,
          ),
        ),
      );
      return KeyEventResult.handled;
    }
    if (moveModifier && key == LogicalKeyboardKey.arrowDown && next != null) {
      unawaited(
        _performMove(
          BeuiSidebarResourceMove(
            itemId: row.item.id,
            targetId: next.item.id,
            position: BeuiSidebarResourceDropPosition.after,
          ),
        ),
      );
      return KeyEventResult.handled;
    }
    if (moveModifier &&
        key == LogicalKeyboardKey.arrowRight &&
        previous != null &&
        previous.item.canContain) {
      setState(() => _expanded = {..._expanded, previous.item.id});
      unawaited(
        _performMove(
          BeuiSidebarResourceMove(
            itemId: row.item.id,
            targetId: previous.item.id,
            position: BeuiSidebarResourceDropPosition.inside,
          ),
        ),
      );
      return KeyEventResult.handled;
    }
    if (moveModifier &&
        key == LogicalKeyboardKey.arrowLeft &&
        row.parentId != null) {
      unawaited(
        _performMove(
          BeuiSidebarResourceMove(
            itemId: row.item.id,
            targetId: row.parentId,
            position: BeuiSidebarResourceDropPosition.after,
          ),
        ),
      );
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.arrowRight && row.item.canContain) {
      if (!_expanded.contains(row.item.id)) {
        _toggle(row.item.id);
      } else if (next?.parentId == row.item.id) {
        _focusRow(next!.item.id);
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      if (_expanded.contains(row.item.id)) {
        _toggle(row.item.id);
      } else if (row.parentId != null) {
        _focusRow(row.parentId!);
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.space) {
      if (row.item.canContain) {
        _toggle(row.item.id);
      } else {
        _select(row.item.id);
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.f2) {
      setState(() => _renamingId = row.item.id);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.contextMenu ||
        (HardwareKeyboard.instance.isShiftPressed &&
            key == LogicalKeyboardKey.f10)) {
      setState(() => _menuOpenId = row.item.id);
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final t = _t;
    final flat = _flat;
    final indexById = <String, int>{
      for (var i = 0; i < flat.length; i++) flat[i].item.id: i,
    };

    // The tree's one Tab stop: the last focused row, or the selected one. When
    // neither is on show it is the first, so Tab never skips the tree.
    final focusedId = indexById.containsKey(_focusedId)
        ? _focusedId
        : indexById.containsKey(_selectedId)
        ? _selectedId
        : flat.firstOrNull?.item.id;
    // A row taken away mid-drag never reports the end of its drag.
    final dragging =
        _draggingId != null && beuiSidebarFind(_rendered, _draggingId!) != null;
    final dropTarget = _dropTarget;

    final tree = Column(
      key: beuiAiSidebarKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (flat.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: _basePadLeft,
              vertical: 12,
            ),
            child: DefaultTextStyle.merge(
              style: TextStyle(
                fontSize: 13,
                height: 18 / 13,
                letterSpacing: 0,
                color: colors.mutedForeground,
              ),
              child: widget.emptyPlaceholder ?? const Text('No resources yet'),
            ),
          ),
        for (final row in flat)
          BeuiLayoutGlide(
            key: ValueKey('glide-${row.item.id}'),
            child: _ResourceRow(
              key: beuiAiSidebarRowKey(row.item.id),
              row: row,
              colors: colors,
              t: t,
              active: _selectedId == row.item.id,
              expanded: _expanded.contains(row.item.id),
              focused: focusedId == row.item.id,
              menuOpen: _menuOpenId == row.item.id,
              renaming: _renamingId == row.item.id,
              moves: _movesFor(row, flat, indexById[row.item.id]!),
              draggable: !row.item.disabled && _renamingId != row.item.id,
              dropPosition: dropTarget != null && dropTarget.id == row.item.id
                  ? dropTarget.position
                  : null,
              focusNode: _focusFor(row.item.id),
              iconBuilder: widget.iconBuilder,
              menuBuilder: widget.menuBuilder,
              canDrop: (draggedId) => _canDrop(draggedId, row.item.id),
              onDragStart: (id) => setState(() => _draggingId = id),
              onDragEnd: () => setState(() {
                _draggingId = null;
                _dropTarget = null;
              }),
              onDropHover: (position) =>
                  _setDropTarget(_DropTarget(row.item.id, position)),
              onDrop: _dropOn,
              onFocus: () => setState(() => _focusedId = row.item.id),
              onSelect: () {
                if (row.item.disabled) return;
                if (row.item.canContain) {
                  _toggle(row.item.id);
                } else {
                  _select(row.item.id);
                }
              },
              onToggle: () {
                if (!row.item.disabled && row.item.canContain) {
                  _toggle(row.item.id);
                }
              },
              onKey: (e) => _onRowKey(e, row),
              onRenameStart: () => setState(() => _renamingId = row.item.id),
              onRenameCancel: () {
                setState(() => _renamingId = null);
                _focusRow(row.item.id);
              },
              onRenameCommit: (label, {required refocus}) {
                unawaited(_commitRename(row, label));
                if (refocus) _focusRow(row.item.id);
              },
              onMenuOpenChange: (open) {
                setState(() => _menuOpenId = open ? row.item.id : null);
                if (!open) _focusRow(row.item.id);
              },
            ),
          ),
        if (dragging)
          _TopLevelDropZone(
            colors: colors,
            label: t('moveToTop'),
            active: dropTarget != null && dropTarget.id == null,
            onHover: () => _setDropTarget(
              const _DropTarget(null, BeuiSidebarResourceDropPosition.after),
            ),
            onDrop: _dropOn,
          ),
        // Live region for move / rename announcements (a11y).
        BeuiAnnouncer(_announcement),
      ],
    );

    return Semantics(
      container: true,
      label: widget.semanticLabel ?? t('label'),
      child: widget.maxHeight == null
          ? tree
          : _CappedTree(
              maxHeight: widget.maxHeight!,
              surface: colors.background,
              child: tree,
            ),
    );
  }
}

/// The opt-in viewport: caps the tree at a height and fades the clipped edge.
class _CappedTree extends StatelessWidget {
  const _CappedTree({
    required this.maxHeight,
    required this.surface,
    required this.child,
  });

  final double maxHeight;
  final Color surface;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Stack(
        children: [
          SingleChildScrollView(child: child),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 24,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [surface, surface.withValues(alpha: 0)],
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

// ---------------------------------------------------------------------------
// Top-level drop zone
// ---------------------------------------------------------------------------

/// The "Move to top level" target shown under the rows while one is dragged.
/// Source: the dashed box at the bottom of the tree, `h-8` inside a `pb-9`.
class _TopLevelDropZone extends StatelessWidget {
  const _TopLevelDropZone({
    required this.colors,
    required this.label,
    required this.active,
    required this.onHover,
    required this.onDrop,
  });

  final BeuiColors colors;
  final String label;
  final bool active;
  final VoidCallback onHover;
  final ValueChanged<String> onDrop;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
      child: SizedBox(
        height: 32,
        child: DragTarget<String>(
          onWillAcceptWithDetails: (_) => true,
          onMove: (_) => onHover(),
          onAcceptWithDetails: (details) => onDrop(details.data),
          builder: (context, candidate, rejected) {
            return DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: _DashedBorder(
                color: active
                    ? colors.primary.withValues(alpha: 0.5)
                    : colors.border,
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: active ? colors.muted : null,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Center(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 11,
                      height: 16 / 11,
                      color: active
                          ? colors.foreground
                          : colors.mutedForeground,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// A dashed 1px rounded outline. Flutter has no dashed border, so this paints
/// the dashes itself.
class _DashedBorder extends Decoration {
  const _DashedBorder({required this.color});

  final Color color;

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) =>
      _DashedBorderPainter(color);

  @override
  EdgeInsetsGeometry get padding => EdgeInsets.zero;
}

class _DashedBorderPainter extends BoxPainter {
  _DashedBorderPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size;
    if (size == null) return;
    final rrect = RRect.fromRectAndRadius(
      (offset & size).deflate(0.5),
      const Radius.circular(8),
    );
    final path = Path()..addRRect(rrect);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final end = math.min(distance + 4, metric.length);
        canvas.drawPath(metric.extractPath(distance, end), paint);
        distance += 7;
      }
    }
  }
}

// ---------------------------------------------------------------------------
// Resource row
// ---------------------------------------------------------------------------

class _ResourceRow extends StatefulWidget {
  const _ResourceRow({
    required this.row,
    required this.colors,
    required this.t,
    required this.active,
    required this.expanded,
    required this.focused,
    required this.menuOpen,
    required this.renaming,
    required this.moves,
    required this.draggable,
    required this.dropPosition,
    required this.focusNode,
    required this.canDrop,
    required this.onDragStart,
    required this.onDragEnd,
    required this.onDropHover,
    required this.onDrop,
    required this.onFocus,
    required this.onSelect,
    required this.onToggle,
    required this.onKey,
    required this.onRenameStart,
    required this.onRenameCancel,
    required this.onRenameCommit,
    required this.onMenuOpenChange,
    this.iconBuilder,
    this.menuBuilder,
    super.key,
  });

  final _FlatResource row;
  final BeuiColors colors;
  final BeuiTranslator t;
  final bool active;
  final bool expanded;
  final bool focused;
  final bool menuOpen;
  final bool renaming;
  final BeuiSidebarResourceMoveCommands moves;
  final bool draggable;
  final BeuiSidebarResourceDropPosition? dropPosition;
  final FocusNode focusNode;
  final bool Function(String draggedId) canDrop;
  final ValueChanged<String> onDragStart;
  final VoidCallback onDragEnd;
  final ValueChanged<BeuiSidebarResourceDropPosition> onDropHover;
  final ValueChanged<String> onDrop;
  final VoidCallback onFocus;
  final VoidCallback onSelect;
  final VoidCallback onToggle;
  final KeyEventResult Function(KeyEvent event) onKey;
  final VoidCallback onRenameStart;
  final VoidCallback onRenameCancel;
  final void Function(String label, {required bool refocus}) onRenameCommit;
  final ValueChanged<bool> onMenuOpenChange;
  final Widget Function(BeuiSidebarResource item, {required bool expanded})?
  iconBuilder;
  final Widget Function(
    BeuiSidebarResource item,
    BeuiSidebarResourceMenuControls controls,
  )?
  menuBuilder;

  @override
  State<_ResourceRow> createState() => _ResourceRowState();
}

class _ResourceRowState extends State<_ResourceRow>
    with BeuiInputModalityAware {
  bool _hovered = false;
  bool _pressed = false;
  bool _focusHere = false;

  /// Source `focus-visible`: a click focuses the row too, but shows nothing.
  bool get _focusVisible =>
      _focusHere && !widget.renaming && BeuiInputModality.keyboard.value;

  @override
  void onModalityChanged() {
    if (_focusHere) setState(() {});
  }

  bool _triggerHovered = false;
  late final TextEditingController _renameCtrl;
  final FocusNode _renameFocus = FocusNode(debugLabel: 'ai-sidebar-rename');
  final GlobalKey _bodyKey = GlobalKey();
  final GlobalKey _triggerKey = GlobalKey();
  bool _skipRenameBlur = false;
  // Running while a second tap would make a double tap. The row does not use
  // onDoubleTap, which would hold every single tap back for 300ms.
  Timer? _doubleTap;

  @override
  void initState() {
    super.initState();
    _renameCtrl = TextEditingController(text: widget.row.item.label);
    _renameFocus.addListener(_onRenameFocus);
  }

  /// Leaving the field keeps the name, however focus left it.
  void _onRenameFocus() {
    if (_renameFocus.hasFocus || !widget.renaming || _skipRenameBlur) return;
    _skipRenameBlur = true;
    widget.onRenameCommit(_renameCtrl.text, refocus: false);
  }

  void _onTap() {
    widget.focusNode.requestFocus();
    widget.onFocus();
    if (widget.row.item.canContain) {
      widget.onToggle();
      return;
    }
    if (_doubleTap != null) {
      _doubleTap!.cancel();
      _doubleTap = null;
      widget.onRenameStart();
      return;
    }
    _doubleTap = Timer(kDoubleTapTimeout, () => _doubleTap = null);
    widget.onSelect();
  }

  @override
  void didUpdateWidget(_ResourceRow old) {
    super.didUpdateWidget(old);
    if (widget.renaming && !old.renaming) {
      _skipRenameBlur = false;
      _renameCtrl.text = widget.row.item.label;
      _renameCtrl.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _renameCtrl.text.length,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _renameFocus.requestFocus();
      });
    }
    if (!widget.renaming && old.renaming) {
      _renameCtrl.text = widget.row.item.label;
    }
  }

  @override
  void dispose() {
    _doubleTap?.cancel();
    _renameFocus.removeListener(_onRenameFocus);
    _renameCtrl.dispose();
    _renameFocus.dispose();
    super.dispose();
  }

  /// True on a platform whose primary pointer cannot hover.
  ///
  /// Read from the ambient theme rather than `defaultTargetPlatform` so a test
  /// (or a consumer targeting a tablet build) can drive it.
  bool get _touchFirst {
    final platform = Theme.of(context).platform;
    return platform == TargetPlatform.iOS ||
        platform == TargetPlatform.android ||
        platform == TargetPlatform.fuchsia;
  }

  Widget _defaultIcon(Color color) {
    final item = widget.row.item;
    final icons = BeuiAgentTheme.of(context).icons;
    final IconData data;
    if (item.canContain) {
      data = widget.expanded ? icons.folderOpen : icons.folder;
    } else if (item.kind == BeuiSidebarResourceKind.bookmark) {
      data = icons.bookmark;
    } else {
      data = icons.document;
    }
    return Icon(data, size: 16, color: color);
  }

  /// Reports where a pointer over this row would drop, by the same thirds the
  /// source uses: the middle half of a folder or project takes the row inside,
  /// the top half lands before it, the bottom half after it.
  void _reportDropPosition(Offset global) {
    final box = _bodyKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || box.size.height <= 0) return;
    final item = widget.row.item;
    final ratio = box.globalToLocal(global).dy / box.size.height;
    final position =
        !item.disabled && item.canContain && ratio >= 0.25 && ratio <= 0.75
        ? BeuiSidebarResourceDropPosition.inside
        : ratio < 0.5
        ? BeuiSidebarResourceDropPosition.before
        : BeuiSidebarResourceDropPosition.after;
    widget.onDropHover(position);
  }

  Widget _menuButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool autofocus = false,
  }) {
    return _SidebarMenuButton(
      icon: icon,
      label: label,
      colors: widget.colors,
      onTap: onTap,
      autofocus: autofocus,
    );
  }

  Widget _defaultMenu(BeuiSidebarResourceMenuControls controls) {
    final moves = controls.moves;
    final hasMoves =
        moves.up != null ||
        moves.down != null ||
        moves.into != null ||
        moves.out != null;
    final t = widget.t;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _menuButton(
          icon: LucideIcons.pencil,
          label: t('rename'),
          autofocus: true,
          onTap: () {
            controls.close();
            controls.rename();
          },
        ),
        if (hasMoves)
          Container(
            height: 1,
            margin: const EdgeInsets.symmetric(vertical: 4),
            color: widget.colors.border,
          ),
        if (moves.up != null)
          _menuButton(
            icon: LucideIcons.arrow_up,
            label: t('moveUp'),
            onTap: () {
              controls.close();
              moves.up!();
            },
          ),
        if (moves.down != null)
          _menuButton(
            icon: LucideIcons.arrow_down,
            label: t('moveDown'),
            onTap: () {
              controls.close();
              moves.down!();
            },
          ),
        if (moves.into != null)
          _menuButton(
            icon: LucideIcons.folder_input,
            label: t('moveInto', {'target': moves.into!.label}),
            onTap: () {
              controls.close();
              moves.into!.run();
            },
          ),
        if (moves.out != null)
          _menuButton(
            icon: LucideIcons.undo_2,
            label: t('moveOut'),
            onTap: () {
              controls.close();
              moves.out!();
            },
          ),
      ],
    );
  }

  Widget _menuTrigger(BeuiColors colors, String actionsLabel) {
    final item = widget.row.item;
    final icons = BeuiAgentTheme.of(context).icons;
    // Revealed by hover on a pointer device, and always shown on touch, where a
    // finger never hovers and this menu is the only path to rename and move.
    final visible = _hovered || widget.menuOpen || _touchFirst;
    final controls = BeuiSidebarResourceMenuControls(
      close: () => widget.onMenuOpenChange(false),
      rename: () {
        widget.onMenuOpenChange(false);
        widget.onRenameStart();
      },
      moves: widget.moves,
    );
    // The menu floats in the root overlay, anchored to the trigger. In the tree
    // it would sit under the rows below it: they are hit-tested and painted
    // after it, so their items swallowed every tap that landed on the menu.
    //
    // Source: `MorphPopover` (bottom, end-aligned, sideOffset 8), unclipped from
    // the corner by the trigger.
    return BeuiOverlay(
      open: widget.menuOpen,
      barrier: true,
      barrierColor: Colors.transparent,
      trapFocus: true,
      enterDuration: beuiCornerMorphIn,
      exitDuration: beuiCornerMorphOut,
      onDismiss: () => widget.onMenuOpenChange(false),
      overlayBuilder: (context, animation, link) {
        final menuBody =
            widget.menuBuilder?.call(item, controls) ?? _defaultMenu(controls);
        final rtl = Directionality.of(context) == TextDirection.rtl;
        return BeuiAnchoredPanel(
          anchorKey: _triggerKey,
          right: !rtl,
          // Where the panel landed is known after its first layout, so the
          // corner is read as the entrance runs.
          builder: (context, spot) => AnimatedBuilder(
            animation: animation,
            builder: (context, child) => BeuiCornerMorph(
              animation: animation,
              corner: Alignment(rtl ? -1 : 1, spot.above ? 1 : -1),
              child: child!,
            ),
            // The menu rows' ink needs a Material above it.
            child: Material(
              type: MaterialType.transparency,
              child: SizedBox(
                width: 160,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(8),
                  child: menuBody,
                ),
              ),
            ),
          ),
        );
      },
      // Outermost, so the 44px slop clears the 28px paint. The semantics node
      // sits inside it but outside the IgnorePointer, so the action stays
      // available to assistive technology even while the glyph is invisible.
      child: BeuiTooltip(
        content: Text(actionsLabel),
        disabled: widget.menuOpen,
        child: BeuiMinHitTarget(
          child: Semantics(
            container: true,
            button: true,
            label: actionsLabel,
            onTap: () => widget.onMenuOpenChange(true),
            child: IgnorePointer(
              ignoring: !visible,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                onEnter: (_) => setState(() => _triggerHovered = true),
                onExit: (_) => setState(() => _triggerHovered = false),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  excludeFromSemantics: true,
                  onTap: () => widget.onMenuOpenChange(!widget.menuOpen),
                  child: TweenAnimationBuilder<double>(
                    // No Opacity widget: the glyph's own colour fades, so a row
                    // at rest holds no compositing layer.
                    tween: Tween<double>(end: visible ? 1 : 0),
                    duration: const Duration(milliseconds: 150),
                    curve: beuiEaseOut,
                    builder: (context, alpha, _) => Container(
                      key: _triggerKey,
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _triggerHovered
                            ? colors.foreground.withValues(alpha: 0.05)
                            : null,
                      ),
                      child: Center(
                        child: Icon(
                          icons.more,
                          size: 16,
                          color: colors.mutedForeground.withValues(
                            alpha: alpha,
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
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.row.item;
    final acceptsChildren = item.canContain;
    final colors = widget.colors;
    final selected = !acceptsChildren && widget.active;
    final lit = _hovered || widget.menuOpen;

    // Source row: hover and the open menu lift the text to foreground; a
    // selected leaf keeps it there. A disabled row dims the whole thing once.
    final Color fgNow = selected || lit
        ? colors.foreground
        : colors.mutedForeground;
    final Color fg = item.disabled
        ? fgNow.withValues(alpha: fgNow.a * _disabledOpacity)
        : fgNow;

    // Source: `bg-muted` on hover, on the open menu and on the selected leaf,
    // and `bg-muted/70` on keyboard focus. Selection and hover are the same
    // fill, as in the source.
    Color? bg;
    if (selected || lit) {
      bg = colors.muted;
    } else if (_focusVisible) {
      bg = colors.muted.withValues(alpha: colors.muted.a * 0.7);
    }
    if (bg != null && item.disabled) {
      bg = bg.withValues(alpha: bg.a * _disabledOpacity);
    }

    final padLeft = _basePadLeft + widget.row.depth * _indentPerDepth;

    Widget label;
    if (widget.renaming) {
      label = Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: SizedBox(
            // `h-7` around a 20px line, and taller for large text.
            height: MediaQuery.textScalerOf(context).scale(14) * 20 / 14 + 8,
            child: Semantics(
              label: widget.t('renameItem', {'item': item.label}),
              child: TextField(
                key: beuiAiSidebarRenameKey(item.id),
                controller: _renameCtrl,
                focusNode: _renameFocus,
                style: TextStyle(fontSize: 14, color: colors.foreground),
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  filled: true,
                  fillColor: colors.background,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: colors.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: colors.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    // focusRing, not ring: `ring` is the 6-12% hairline token
                    // for borders and composites to 1.3:1.
                    borderSide: BorderSide(color: colors.focusRing, width: 2),
                  ),
                ),
                onSubmitted: (v) {
                  _skipRenameBlur = true;
                  widget.onRenameCommit(v, refocus: true);
                },
                onTapOutside: (_) => _renameFocus.unfocus(),
              ),
            ),
          ),
        ),
      );
    } else {
      label = Expanded(
        // The row's own semantics node says the name.
        child: ExcludeSemantics(
          child: _MarqueeLabel(
            active: lit,
            text: item.label,
            style: TextStyle(fontSize: 14, color: fg, height: 20 / 14),
          ),
        ),
      );
    }

    final showTrigger = !widget.renaming && !item.disabled;
    final actionsLabel = widget.t('actions', {'item': item.label});

    final icon =
        widget.iconBuilder?.call(item, expanded: widget.expanded) ??
        _defaultIcon(fg);

    final rowBody = AnimatedContainer(
      key: _bodyKey,
      duration: const Duration(milliseconds: 150),
      curve: beuiEaseOut,
      constraints: const BoxConstraints(minHeight: _rowMinHeight),
      padding: EdgeInsetsDirectional.only(start: padLeft, end: 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      // Source `data-[drop=inside]:ring-1 ring-primary/45`: a ring, not layout.
      foregroundDecoration:
          widget.dropPosition == BeuiSidebarResourceDropPosition.inside
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.primary.withValues(alpha: 0.45)),
            )
          : null,
      child: Row(
        children: [
          SizedBox(width: 20, height: 20, child: Center(child: icon)),
          const SizedBox(width: 10),
          label,
          if (showTrigger) ...[
            const SizedBox(width: 10),
            _menuTrigger(colors, actionsLabel),
          ],
        ],
      ),
    );

    Widget interactive = Focus(
      focusNode: widget.focusNode,
      skipTraversal: !widget.focused,
      onFocusChange: (has) {
        // Focus inside the open menu sits under this row in the focus tree; the
        // row itself is not the focused control then.
        setState(() => _focusHere = has && !widget.menuOpen);
        if (has) widget.onFocus();
      },
      onKeyEvent: (node, event) {
        // Let the text field own keys while renaming.
        if (widget.renaming) {
          if (event is KeyDownEvent &&
              event.logicalKey == LogicalKeyboardKey.escape) {
            _skipRenameBlur = true;
            widget.onRenameCancel();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        }
        // The open menu sits under this row in the focus tree, so its keys
        // reach here first. They belong to the menu.
        if (widget.menuOpen) return KeyEventResult.ignored;
        return widget.onKey(event);
      },
      child: MouseRegion(
        cursor: item.disabled
            ? SystemMouseCursors.forbidden
            : SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: item.disabled || widget.renaming
              ? null
              : (_) => setState(() => _pressed = true),
          onTapUp: item.disabled || widget.renaming
              ? null
              : (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: item.disabled || widget.renaming ? null : _onTap,
          // Touch's answer to right-click. Double-tap is the desktop rename
          // gesture, and Shift+F10 is not a thing on a phone.
          onLongPress: item.disabled || widget.renaming
              ? null
              : () {
                  widget.focusNode.requestFocus();
                  widget.onFocus();
                  widget.onMenuOpenChange(true);
                },
          child: BeuiFocusRing(
            // The row's own focus, not the roving index: at rest the index
            // falls back to the selected row, which must not show a ring.
            focused: _focusVisible,
            borderRadius: BorderRadius.circular(12),
            child: rowBody,
          ),
        ),
      ),
    );

    interactive = Semantics(
      enabled: !item.disabled,
      selected: acceptsChildren ? null : widget.active,
      expanded: acceptsChildren ? widget.expanded : null,
      label: item.label,
      child: interactive,
    );

    // Pointer drag only: a finger has no drag to give, and the row menu carries
    // the same moves.
    if (widget.draggable && !_touchFirst) {
      // Captured once: the closure below must not read `interactive` after it
      // has been reassigned to the LayoutBuilder that contains the closure.
      final Widget content = interactive;
      interactive = LayoutBuilder(
        builder: (context, constraints) => Draggable<String>(
          data: item.id,
          // The pointer is the anchor, so the drop offset is the pointer.
          dragAnchorStrategy: pointerDragAnchorStrategy,
          onDragStarted: () => widget.onDragStart(item.id),
          onDragEnd: (_) => widget.onDragEnd(),
          feedback: _DragFeedback(
            width: constraints.maxWidth,
            colors: colors,
            label: item.label,
            icon: icon,
          ),
          childWhenDragging: Opacity(opacity: 0.4, child: content),
          child: content,
        ),
      );
    }

    // Press scale on SPRING_PRESS (source press feedback ~100–160ms).
    final pressMotion = motionFor(context, beuiSpringPress, isMovement: true);
    final dropPosition = widget.dropPosition;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: DragTarget<String>(
        onWillAcceptWithDetails: (details) => widget.canDrop(details.data),
        // Flutter reports moves over a target that refused the drag too.
        onMove: (details) {
          if (widget.canDrop(details.data)) _reportDropPosition(details.offset);
        },
        onAcceptWithDetails: (details) => widget.onDrop(details.data),
        builder: (context, candidate, rejected) => Stack(
          clipBehavior: Clip.none,
          children: [
            SingleMotionBuilder(
              value: _pressed ? 0.98 : 1.0,
              motion: pressMotion,
              builder: (context, scale, child) => Transform.scale(
                scale: scale,
                alignment: AlignmentDirectional.centerStart,
                child: child,
              ),
              child: interactive,
            ),
            // Source: a 2px primary bar on the edge the row will land against.
            if (dropPosition == BeuiSidebarResourceDropPosition.before)
              Positioned(
                top: -2,
                left: 8,
                right: 8,
                height: 2,
                child: _DropBar(color: colors.primary),
              ),
            if (dropPosition == BeuiSidebarResourceDropPosition.after)
              Positioned(
                bottom: -2,
                left: 8,
                right: 8,
                height: 2,
                child: _DropBar(color: colors.primary),
              ),
          ],
        ),
      ),
    );
  }
}

class _DropBar extends StatelessWidget {
  const _DropBar({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(1),
      ),
    );
  }
}

/// The card that follows the pointer during a drag: the row, as it looks
/// without its menu.
class _DragFeedback extends StatelessWidget {
  const _DragFeedback({
    required this.width,
    required this.colors,
    required this.label,
    required this.icon,
  });

  final double width;
  final BeuiColors colors;
  final String label;
  final Widget icon;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Transform.translate(
        // Pointer-anchored: put the pointer near the middle of the card.
        offset: const Offset(-12, -18),
        child: Container(
          width: width,
          constraints: const BoxConstraints(minHeight: _rowMinHeight),
          padding: const EdgeInsets.only(left: 12, right: 12),
          decoration: BoxDecoration(
            color: colors.popover,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.border),
          ),
          child: Row(
            children: [
              SizedBox(width: 20, height: 20, child: Center(child: icon)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.clip,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: 14,
                    height: 20 / 14,
                    color: colors.foreground,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One row of the default row menu. Source `ResourceMenuAction`: `h-8`, `px-3`,
/// `rounded-lg`, `text-xs`, a 14px glyph, and a foreground-7% tint on hover and
/// focus.
class _SidebarMenuButton extends StatefulWidget {
  const _SidebarMenuButton({
    required this.icon,
    required this.label,
    required this.colors,
    required this.onTap,
    this.autofocus = false,
  });

  final IconData icon;
  final String label;
  final BeuiColors colors;
  final VoidCallback onTap;
  final bool autofocus;

  @override
  State<_SidebarMenuButton> createState() => _SidebarMenuButtonState();
}

class _SidebarMenuButtonState extends State<_SidebarMenuButton> {
  bool _focused = false;
  late final FocusNode _focusNode = FocusNode(
    debugLabel: 'ai-sidebar-menu-item ${widget.label}',
  );

  @override
  void initState() {
    super.initState();
    BeuiInputModality.attach();
    // The overlay takes focus into its own scope after it mounts, which can
    // run after an autofocus during this build. Asking after the frame wins.
    if (widget.autofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focusNode.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    BeuiInputModality.detach();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    final tint = colors.foreground.withValues(alpha: 0.07);
    const radius = BorderRadius.all(Radius.circular(8));
    return BeuiFocusRing(
      focused: _focused,
      borderRadius: radius,
      // InkWell does not turn Enter or Space into a tap on its own. The shared
      // shortcuts send those keys to ActivateIntent, which this item answers.
      child: Actions(
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap();
              return null;
            },
          ),
        },
        child: Semantics(
          button: true,
          child: InkWell(
            focusNode: _focusNode,
            borderRadius: radius,
            hoverColor: tint,
            focusColor: tint,
            // The ring is for the keyboard. A menu opened by a press moves
            // focus here too.
            onFocusChange: (focused) => setState(
              () => _focused = focused && BeuiInputModality.keyboard.value,
            ),
            onTap: widget.onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 32),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    Icon(widget.icon, size: 14, color: colors.foreground),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        widget.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        softWrap: false,
                        style: TextStyle(
                          fontSize: 12,
                          height: 16 / 12,
                          color: colors.foreground,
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
    );
  }
}

// ---------------------------------------------------------------------------
// Overflow marquee label (source MarqueeLabel)
// ---------------------------------------------------------------------------

/// A row label that travels its overflow while the row is hovered or its menu
/// is open, and sits clipped at the row edge otherwise.
///
/// Source: the label scrolls `x` from 0 to `-(width + 24)` with a linear ease,
/// over `max(2.4s, width / 34px-per-s)`, then rests for 2s and starts again.
/// Leaving the row returns it to 0 in 160ms. Reduced motion never travels.
class _MarqueeLabel extends StatefulWidget {
  const _MarqueeLabel({
    required this.active,
    required this.text,
    required this.style,
  });

  final bool active;
  final String text;
  final TextStyle style;

  @override
  State<_MarqueeLabel> createState() => _MarqueeLabelState();
}

class _MarqueeLabelState extends State<_MarqueeLabel>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Timer? _holdTimer;
  bool _reduce = false;

  /// Memoised intrinsic size. Measuring on every build would lay the text out
  /// again for every row on every frame; the inputs only change when the text,
  /// the style or the available width does.
  String? _measuredText;
  TextStyle? _measuredStyle;
  TextScaler? _measuredScaler;
  double _viewportWidth = -1;
  double _intrinsicWidth = 0;
  double _intrinsicHeight = 0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this)
      ..addStatusListener(_onStatus);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.disableAnimationsOf(context);
    if (reduce == _reduce) return;
    _reduce = reduce;
    if (reduce) _stop();
  }

  @override
  void didUpdateWidget(_MarqueeLabel old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text || old.style != widget.style) {
      _stop();
      if (widget.active) _start();
      return;
    }
    if (!old.active && widget.active) _start();
    if (old.active && !widget.active) _stop();
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  /// Distance one pass travels: the label plus the gap, when it overflows.
  double get _distance =>
      _intrinsicWidth > _viewportWidth ? _intrinsicWidth + _marqueeGap : 0.0;

  bool get _running => widget.active && _distance > 0 && !_reduce;

  void _onStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || !_running) return;
    _holdTimer?.cancel();
    _holdTimer = Timer(_marqueeHold, () {
      if (!mounted || !_running) return;
      _controller.forward(from: 0);
    });
  }

  void _start() {
    if (!_running) return;
    _holdTimer?.cancel();
    _holdTimer = null;
    // Source: max(2.4, distance / 34) seconds per pass, linear.
    _controller.duration = Duration(
      milliseconds: (math.max(2.4, _distance / 34) * 1000).round(),
    );
    _controller.forward(from: 0);
  }

  void _stop() {
    _holdTimer?.cancel();
    _holdTimer = null;
    _controller.stop();
    if (_controller.value > 0) {
      _controller.animateTo(0, duration: _marqueeReturn, curve: beuiEaseOut);
    }
  }

  /// Measures the label directly rather than probing render objects, so the
  /// answer is available during layout instead of a frame later.
  void _measure(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    // The style as it is drawn: without the ambient font the width is a guess.
    final style = DefaultTextStyle.of(context).style.merge(widget.style);
    if (_measuredText == widget.text &&
        _measuredStyle == style &&
        _measuredScaler == scaler) {
      return;
    }
    _measuredText = widget.text;
    _measuredStyle = style;
    _measuredScaler = scaler;
    final painter = TextPainter(
      text: TextSpan(text: widget.text, style: style),
      textScaler: scaler,
      maxLines: 1,
      textDirection: Directionality.of(context),
    )..layout();
    _intrinsicWidth = painter.width;
    _intrinsicHeight = painter.height;
    painter.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _viewportWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 0.0;
        _measure(context);

        // One track: the label, and a copy after it only while it travels. A
        // copy that is not travelling is not built at all.
        return SizedBox(
          width: double.infinity,
          height: _intrinsicHeight,
          child: ClipRect(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                final running = _running;
                // Leaving the row glides back from wherever the label got to.
                final travel = _distance * _controller.value;
                final dx = Directionality.of(context) == TextDirection.rtl
                    ? travel
                    : -travel;
                return OverflowBox(
                  alignment: AlignmentDirectional.centerStart,
                  maxWidth: double.infinity,
                  child: Transform.translate(
                    offset: Offset(dx, 0),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.text,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.clip,
                          style: widget.style,
                        ),
                        if (running) ...[
                          const SizedBox(width: _marqueeGap),
                          ExcludeSemantics(
                            child: Text(
                              widget.text,
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.clip,
                              style: widget.style,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}
