import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../locale/beui_locale.dart';
import '../theme/beui_colors.dart';
import '../tokens/icons.dart';
import '../tokens/motion.dart';
import '_announcer.dart';
import '_engine.dart';
import '_focus_ring.dart';
import '_hit_target.dart';
import '_input_modality.dart';

/// English strings for [BeuiSortableList]. Override per instance with `labels`,
/// or app-wide with `BeuiLocaleProvider`.
///
/// Namespace `sortableList`, the same keys as the source's
/// `sortableListMessages`. `{item}` is the item's label, `{position}` and
/// `{total}` place it, and `{item}` in `reorder` names its handle.
const Map<String, String> beuiSortableListMessages = {
  'label': 'Sortable items',
  'instructions':
      'Drag a handle to reorder. With a handle focused, use Up and Down to move, Home and End to move to the edges.',
  'moved': '{item} moved to position {position} of {total}.',
  'restored': 'Previous order restored.',
  'reorder': 'Reorder {item}',
  'undo': 'Undo reorder',
};

/// A sortable, accessible list with controlled or internal ordering and undo.
///
/// Supply [items] and [onItemsChange] for controlled use, or seed
/// [defaultItems] for internal state. [children] receives items in their
/// current order and can compose [BeuiSortableListGroup],
/// [BeuiSortableListItem], [BeuiSortableListHandle],
/// [BeuiSortableListItemContent], and [BeuiSortableListUndo].
class BeuiSortableList<T extends Object> extends StatefulWidget {
  /// Creates a sortable list.
  const BeuiSortableList({
    required this.getItemId,
    required this.getItemLabel,
    this.items,
    this.defaultItems = const [],
    this.onItemsChange,
    this.children,
    this.renderItem,
    this.label,
    this.disabled = false,
    this.showUndo = true,
    this.itemDecoration,
    this.labels,
    super.key,
  });

  /// Returns the stable, unique id used to track an item while reordering.
  final String Function(T item) getItemId;

  /// Returns the accessible label used by the reorder handle and announcements.
  final String Function(T item) getItemLabel;

  /// Controlled items. When omitted, [defaultItems] seeds internal state.
  final List<T>? items;

  /// Initial items for uncontrolled use.
  final List<T> defaultItems;

  /// Called with the complete new order after a move.
  final ValueChanged<List<T>>? onItemsChange;

  /// Composed parts; the callback receives items in current order.
  final Widget Function(List<T> items)? children;

  /// Convenience content builder when [children] is omitted.
  final Widget Function(T item, int index)? renderItem;

  /// Accessible label for the list. Defaults to the `label` string
  /// (`Sortable items`).
  final String? label;

  /// Overrides any built-in string (see [beuiSortableListMessages]). A [label]
  /// passed directly wins over these.
  final BeuiMessages? labels;

  /// Disables drag, keyboard movement, and undo.
  final bool disabled;

  /// Shows the undo button in the convenience layout.
  final bool showUndo;

  /// Optional row decoration override.
  final BoxDecoration? itemDecoration;

  @override
  State<BeuiSortableList<T>> createState() => _BeuiSortableListState<T>();
}

class _BeuiSortableListState<T extends Object>
    extends State<BeuiSortableList<T>> {
  late List<T> _internalItems = List<T>.of(widget.defaultItems);
  List<String>? _previousIds;
  String _announcement = '';
  final _handles = _SortableHandleRegistry();

  bool get _controlled => widget.items != null;
  List<T> get _items => widget.items ?? _internalItems;
  List<String> get _ids => _items.map(widget.getItemId).toList();

  @override
  void didUpdateWidget(covariant BeuiSortableList<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A controlled list that goes back to null clears what was held for it: the
    // uncontrolled list restarts from its defaults.
    if (oldWidget.items != null && widget.items == null) {
      _internalItems = List<T>.of(widget.defaultItems);
    }
    final ids = _ids;
    if (!_sameMembers(_previousIds, ids)) _previousIds = null;
  }

  bool _sameMembers(List<String>? prior, List<String> current) =>
      prior != null &&
      prior.length == current.length &&
      prior.toSet().length == current.length &&
      current.toSet().containsAll(prior);

  bool get _canUndo {
    final prior = _previousIds;
    final ids = _ids;
    return _sameMembers(prior, ids) &&
        prior!.asMap().entries.any((entry) => entry.value != ids[entry.key]);
  }

  void _publish(List<T> next) {
    if (!_controlled) setState(() => _internalItems = next);
    widget.onItemsChange?.call(List<T>.unmodifiable(next));
  }

  void _reorder(List<String> nextIds) {
    if (widget.disabled) return;
    final current = _items;
    final byId = {for (final item in current) widget.getItemId(item): item};
    if (nextIds.length != current.length ||
        nextIds.toSet().length != current.length ||
        !nextIds.toSet().containsAll(byId.keys)) {
      return;
    }
    final next = nextIds.map((id) => byId[id]!).toList();
    if (nextIds.asMap().entries.every((e) => e.value == _ids[e.key])) return;
    _previousIds = _ids;
    _publish(next);
  }

  BeuiTranslator _translator() => BeuiTranslator.of(
    context,
    'sortableList',
    beuiSortableListMessages,
    widget.labels,
  );

  void _move(String id, int destination) {
    if (widget.disabled) return;
    final current = _items;
    final ids = _ids;
    final from = ids.indexOf(id);
    if (from < 0 || destination < 0 || destination >= current.length) return;
    if (from == destination) return;
    final next = List<T>.of(current);
    final item = next.removeAt(from);
    next.insert(destination, item);
    _previousIds = ids;
    _publish(next);
    setState(() {
      _announcement = _translator()('moved', {
        'item': widget.getItemLabel(item),
        'position': destination + 1,
        'total': current.length,
      });
    });
  }

  void _undo() {
    final prior = _previousIds;
    final current = _items;
    if (widget.disabled || prior == null || !_canUndo) return;
    final byId = {for (final item in current) widget.getItemId(item): item};
    final restoredId = prior.firstWhere(
      (id) => prior.indexOf(id) != _ids.indexOf(id),
      orElse: () => prior.first,
    );
    final node = _handles.eligibleNode(restoredId);
    if (node != null) {
      node.requestFocus();
    }
    _publish(prior.map((id) => byId[id]!).toList());
    setState(() {
      _previousIds = null;
      _announcement = _translator()('restored');
    });
  }

  @override
  Widget build(BuildContext context) {
    final ids = _ids;
    if (ids.toSet().length != ids.length) {
      throw ArgumentError('BeuiSortableList requires unique item ids.');
    }
    if (widget.children == null && widget.renderItem == null) {
      throw ArgumentError(
        'Provide children or renderItem to BeuiSortableList.',
      );
    }
    final t = _translator();
    final labels = {
      for (final item in _items)
        widget.getItemId(item): widget.getItemLabel(item),
    };
    final scope = _SortableListScope(
      ids: ids,
      labels: labels,
      listLabel: widget.label ?? t('label'),
      t: t,
      disabled: widget.disabled,
      itemDecoration: widget.itemDecoration,
      move: _move,
      reorder: _reorder,
      canUndo: _canUndo,
      undo: _undo,
      handles: _handles,
    );
    final content =
        widget.children?.call(_items) ??
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            BeuiSortableListGroup(
              children: [
                for (var i = 0; i < _items.length; i++)
                  BeuiSortableListItem(
                    id: widget.getItemId(_items[i]),
                    child: Row(
                      children: [
                        const BeuiSortableListHandle(),
                        const SizedBox(width: 8),
                        Expanded(
                          child: BeuiSortableListItemContent(
                            child: widget.renderItem!(_items[i], i),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            if (widget.showUndo) const BeuiSortableListUndo(),
          ],
        );

    return _SortableListScopeHost(
      scope: scope,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            container: true,
            label: widget.label ?? t('label'),
            child: content,
          ),
          BeuiAnnouncer(_announcement),
        ],
      ),
    );
  }
}

/// Ordered group. Keep headings and undo controls outside [children].
class BeuiSortableListGroup extends StatelessWidget {
  /// Creates an ordered sortable group.
  const BeuiSortableListGroup({required this.children, super.key});

  /// Rows in the current item order.
  final List<BeuiSortableListItem> children;

  @override
  Widget build(BuildContext context) {
    final scope = _SortableListScopeHost.of(context);
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: scope.listLabel,
      child: ReorderableListView(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        buildDefaultDragHandles: false,
        padding: EdgeInsets.zero,
        proxyDecorator: (child, index, animation) {
          if (MediaQuery.disableAnimationsOf(context)) {
            return _SortableListScopeHost(
              scope: scope,
              child: Material(color: Colors.transparent, child: child),
            );
          }
          final motion = motionFor(context, beuiSpringLayout, isMovement: true);
          return _SortableListScopeHost(
            scope: scope,
            child: SingleMotionBuilder(
              value: 1.025,
              from: 1,
              motion: motion,
              builder: (context, scale, _) => Material(
                color: Colors.transparent,
                elevation: 8 * animation.value,
                child: Transform.scale(scale: scale, child: child),
              ),
            ),
          );
        },
        onReorderItem: (from, target) {
          final ids = List<String>.of(scope.ids);
          final id = ids.removeAt(from);
          ids.insert(target, id);
          scope.reorder(ids);
        },
        children: [
          for (var index = 0; index < children.length; index++)
            children[index]._build(context, index, scope),
        ],
      ),
    );
  }
}

/// One row. Its [id] must refer to an item in the root list.
class BeuiSortableListItem extends StatelessWidget {
  /// Creates a sortable row.
  const BeuiSortableListItem({
    required this.id,
    required this.child,
    super.key,
  });

  /// Stable identity of the root item.
  final String id;

  /// Row content, typically a handle and [BeuiSortableListItemContent].
  final Widget child;

  Widget _build(BuildContext context, int index, _SortableListScope scope) {
    final label = scope.labels[id];
    if (label == null) {
      throw ArgumentError('BeuiSortableListItem $id is not in the root list.');
    }
    return _SortableItemScope(
      key: ValueKey<String>('sortable-row-$id'),
      id: id,
      label: label,
      index: index,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Semantics(
          key: ValueKey<String>('sortable-item-$id'),
          container: true,
          explicitChildNodes: true,
          sortKey: OrdinalSortKey(index.toDouble()),
          value: 'Position ${index + 1} of ${scope.ids.length}',
          child: SizedBox(
            width: double.infinity,
            child: DecoratedBox(
              decoration:
                  scope.itemDecoration ??
                  BoxDecoration(
                    color: BeuiColors.resolve(context).background,
                    border: Border.all(
                      color: BeuiColors.resolve(context).border,
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
              child: Padding(padding: const EdgeInsets.all(12), child: child),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => child;
}

/// Keyboard- and pointer-accessible reorder grip.
class BeuiSortableListHandle extends StatefulWidget {
  /// Creates a reorder handle.
  const BeuiSortableListHandle({
    this.child,
    this.onPressed,
    this.enabled = true,
    super.key,
  });

  /// Optional icon/content replacing the default grip glyph.
  final Widget? child;

  /// Optional callback for an explicit activation.
  final VoidCallback? onPressed;

  /// Whether this handle is enabled in addition to the root state.
  final bool enabled;

  @override
  State<BeuiSortableListHandle> createState() => _BeuiSortableListHandleState();
}

class _BeuiSortableListHandleState extends State<BeuiSortableListHandle> {
  final _focusNode = FocusNode(debugLabel: 'Sortable handle');
  _SortableHandleRegistry? _registry;
  String? _itemId;
  bool _focusVisible = false;

  @override
  void initState() {
    super.initState();
    BeuiInputModality.attach();
    BeuiInputModality.keyboard.addListener(_refreshFocusVisible);
    _focusNode.addListener(_refreshFocusVisible);
  }

  /// The ring shows for keyboard focus only, as the source's focus-visible does.
  void _refreshFocusVisible() {
    final next = _focusNode.hasFocus && BeuiInputModality.keyboard.value;
    if (next != _focusVisible && mounted) setState(() => _focusVisible = next);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final registry = _SortableListScopeHost.of(context).handles;
    final id = _SortableItemScope.of(context).id;
    if (!identical(_registry, registry) || _itemId != id) {
      _unregister();
      _registry = registry;
      _itemId = id;
    }
    registry.register(id, _focusNode);
  }

  void _unregister() {
    final id = _itemId;
    if (id != null) _registry?.unregister(id, _focusNode);
    _registry = null;
    _itemId = null;
  }

  @override
  void deactivate() {
    _unregister();
    super.deactivate();
  }

  @override
  void dispose() {
    _unregister();
    _focusNode.removeListener(_refreshFocusVisible);
    BeuiInputModality.keyboard.removeListener(_refreshFocusVisible);
    BeuiInputModality.detach();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scope = _SortableListScopeHost.of(context);
    final item = _SortableItemScope.of(context);
    final colors = BeuiColors.resolve(context);
    final active = widget.enabled && !scope.disabled;
    return ReorderableDragStartListener(
      index: item.index,
      enabled: active,
      child: FocusableActionDetector(
        enabled: active,
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.arrowUp): _MoveUpIntent(),
          SingleActivator(LogicalKeyboardKey.arrowDown): _MoveDownIntent(),
          SingleActivator(LogicalKeyboardKey.home): _MoveFirstIntent(),
          SingleActivator(LogicalKeyboardKey.end): _MoveLastIntent(),
        },
        actions: {
          _MoveUpIntent: CallbackAction<_MoveUpIntent>(
            onInvoke: (_) => scope.move(item.id, item.index - 1),
          ),
          _MoveDownIntent: CallbackAction<_MoveDownIntent>(
            onInvoke: (_) => scope.move(item.id, item.index + 1),
          ),
          _MoveFirstIntent: CallbackAction<_MoveFirstIntent>(
            onInvoke: (_) => scope.move(item.id, 0),
          ),
          _MoveLastIntent: CallbackAction<_MoveLastIntent>(
            onInvoke: (_) => scope.move(item.id, scope.ids.length - 1),
          ),
        },
        child: Builder(
          builder: (context) {
            final name = scope.t('reorder', {'item': item.label});
            return Semantics(
              button: true,
              enabled: active,
              label: name,
              hint: scope.t('instructions'),
              child: BeuiFocusRing(
                focused: _focusVisible,
                borderRadius: BorderRadius.circular(18),
                child: IconButton(
                  tooltip: name,
                  onPressed: active ? (widget.onPressed ?? () {}) : null,
                  icon:
                      widget.child ??
                      const Icon(LucideIcons.grip_vertical, size: 18),
                  // The ring above shows focus; Material's own highlight would
                  // show it after a pointer press too.
                  focusColor: Colors.transparent,
                  highlightColor: Colors.transparent,
                  style:
                      IconButton.styleFrom(
                        minimumSize: const Size(36, 36),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ).copyWith(
                        foregroundColor: _handleColor(colors),
                        backgroundColor: WidgetStateProperty.resolveWith(
                          (states) => states.contains(WidgetState.hovered)
                              ? colors.muted
                              : Colors.transparent,
                        ),
                      ),
                  focusNode: _focusNode,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Flexible row-content slot.
class BeuiSortableListItemContent extends StatelessWidget {
  /// Creates a row-content slot.
  const BeuiSortableListItemContent({required this.child, super.key});

  /// The row's main content.
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Align(alignment: Alignment.centerLeft, child: child);
}

/// Short alias for [BeuiSortableListItemContent].
typedef BeuiSortableListContent = BeuiSortableListItemContent;

/// Muted, brighter under the pointer, and at 40% when it cannot be used
/// (`disabled:opacity-40`).
WidgetStateProperty<Color> _handleColor(BeuiColors colors) =>
    WidgetStateProperty.resolveWith((states) {
      final muted = colors.mutedForeground;
      if (states.contains(WidgetState.disabled)) {
        return muted.withValues(alpha: muted.a * 0.4);
      }
      return states.contains(WidgetState.hovered) ? colors.foreground : muted;
    });

/// Restores the last valid order. It is disabled until a move has occurred.
class BeuiSortableListUndo extends StatefulWidget {
  /// Creates an undo button.
  const BeuiSortableListUndo({this.child, super.key});

  /// Optional label replacing the default.
  final Widget? child;

  @override
  State<BeuiSortableListUndo> createState() => _BeuiSortableListUndoState();
}

class _BeuiSortableListUndoState extends State<BeuiSortableListUndo> {
  final _focusNode = FocusNode(debugLabel: 'Sortable undo');
  bool _focusVisible = false;

  @override
  void initState() {
    super.initState();
    BeuiInputModality.attach();
    BeuiInputModality.keyboard.addListener(_refreshFocusVisible);
    _focusNode.addListener(_refreshFocusVisible);
  }

  void _refreshFocusVisible() {
    final next = _focusNode.hasFocus && BeuiInputModality.keyboard.value;
    if (next != _focusVisible && mounted) setState(() => _focusVisible = next);
  }

  @override
  void dispose() {
    _focusNode.removeListener(_refreshFocusVisible);
    BeuiInputModality.keyboard.removeListener(_refreshFocusVisible);
    BeuiInputModality.detach();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scope = _SortableListScopeHost.of(context);
    final colors = BeuiColors.resolve(context);
    return Padding(
      // `mt-4`, less the 8px the last row already leaves.
      padding: const EdgeInsets.only(top: 8),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: BeuiMinHitTarget(
          child: BeuiFocusRing(
            focused: _focusVisible,
            borderRadius: BorderRadius.circular(999),
            child: TextButton(
              focusNode: _focusNode,
              onPressed: scope.canUndo && !scope.disabled ? scope.undo : null,
              // Round, and no Material highlight: the ring above shows focus.
              style:
                  TextButton.styleFrom(
                    overlayColor: Colors.transparent,
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.standard,
                    textStyle: DefaultTextStyle.of(context).style.merge(
                      const TextStyle(
                        fontSize: 12, // text-xs
                        height: 16 / 12,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ).copyWith(
                    foregroundColor: _handleColor(colors),
                    iconColor: _handleColor(colors),
                  ),
              child:
                  widget.child ??
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6, // gap-1.5
                    children: [
                      const Icon(LucideIcons.undo_2, size: 13),
                      Flexible(child: Text(scope.t('undo'))),
                    ],
                  ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SortableHandleRegistry {
  final _idsByNode = Map<FocusNode, String>.identity();

  void register(String id, FocusNode node) {
    _idsByNode[node] = id;
  }

  void unregister(String id, FocusNode node) {
    if (_idsByNode[node] == id) _idsByNode.remove(node);
  }

  FocusNode? eligibleNode(String id) {
    for (final entry in _idsByNode.entries) {
      if (entry.value == id &&
          entry.key.context?.mounted == true &&
          entry.key.parent != null &&
          entry.key.canRequestFocus) {
        return entry.key;
      }
    }
    return null;
  }
}

class _SortableListScope {
  const _SortableListScope({
    required this.ids,
    required this.labels,
    required this.t,
    required this.listLabel,
    required this.disabled,
    required this.itemDecoration,
    required this.move,
    required this.reorder,
    required this.canUndo,
    required this.undo,
    required this.handles,
  });

  final List<String> ids;
  final Map<String, String> labels;
  final BeuiTranslator t;
  final String listLabel;
  final bool disabled;
  final BoxDecoration? itemDecoration;
  final void Function(String id, int to) move;
  final ValueChanged<List<String>> reorder;
  final bool canUndo;
  final VoidCallback undo;
  final _SortableHandleRegistry handles;
}

class _SortableListScopeHost extends InheritedWidget {
  const _SortableListScopeHost({required this.scope, required super.child});

  final _SortableListScope scope;

  static _SortableListScope of(BuildContext context) {
    final host = context
        .dependOnInheritedWidgetOfExactType<_SortableListScopeHost>();
    assert(
      host != null,
      'Sortable list parts must be inside BeuiSortableList.',
    );
    return host!.scope;
  }

  @override
  bool updateShouldNotify(_SortableListScopeHost oldWidget) =>
      !identical(scope, oldWidget.scope);
}

class _SortableItemScope extends InheritedWidget {
  const _SortableItemScope({
    super.key,
    required this.id,
    required this.label,
    required this.index,
    required super.child,
  });

  final String id;
  final String label;
  final int index;

  static _SortableItemScope of(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<_SortableItemScope>();
    assert(scope != null, 'BeuiSortableListHandle must be inside an item.');
    return scope!;
  }

  @override
  bool updateShouldNotify(_SortableItemScope oldWidget) =>
      id != oldWidget.id ||
      label != oldWidget.label ||
      index != oldWidget.index;
}

class _MoveUpIntent extends Intent {
  const _MoveUpIntent();
}

class _MoveDownIntent extends Intent {
  const _MoveDownIntent();
}

class _MoveFirstIntent extends Intent {
  const _MoveFirstIntent();
}

class _MoveLastIntent extends Intent {
  const _MoveLastIntent();
}
