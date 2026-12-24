import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../locale/beui_locale.dart';
import '../overlay/beui_overlay.dart';
import '../theme/beui_colors.dart';
import '../tokens/icons.dart';
import '../tokens/motion.dart';
import '_engine.dart'
    show SingleMotionBuilder, SingleMotionController, CurvedMotion;
import '_focus_ring.dart';
import '_input_modality.dart';

/// English strings for [BeuiBreadcrumb]. Override per instance with `labels`,
/// or app-wide with `BeuiLocaleProvider`.
///
/// Namespace `breadcrumb`, the same keys as the source's `breadcrumbMessages`.
const Map<String, String> beuiBreadcrumbMessages = {
  'label': 'Breadcrumb',
  'showHidden': 'Show hidden paths',
};

/// Carries a [BeuiBreadcrumb]'s `labels` down to its overflow disclosure, as
/// the source's `BreadcrumbLabels` context does.
class _BreadcrumbLabels extends InheritedWidget {
  const _BreadcrumbLabels({required this.labels, required super.child});

  final BeuiMessages? labels;

  @override
  bool updateShouldNotify(_BreadcrumbLabels oldWidget) =>
      labels != oldWidget.labels;
}

/// A labelled navigation landmark for a path of [BeuiBreadcrumbItem]s.
class BeuiBreadcrumb extends StatelessWidget {
  const BeuiBreadcrumb({
    required this.child,
    super.key,
    this.label,
    this.labels,
  });

  final Widget child;

  /// Accessible name of the landmark. Null uses [labels], then the locale
  /// provider, then the English default.
  final String? label;

  /// Overrides any built-in string (see [beuiBreadcrumbMessages]).
  final BeuiMessages? labels;

  @override
  Widget build(BuildContext context) {
    final t = BeuiTranslator.of(
      context,
      'breadcrumb',
      beuiBreadcrumbMessages,
      labels,
    );
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: label ?? t('label'),
      child: _BreadcrumbLabels(labels: labels, child: child),
    );
  }
}

/// A wrapping path. Set [maxItems] to collapse middle items into an ellipsis.
class BeuiBreadcrumbList extends StatefulWidget {
  const BeuiBreadcrumbList({
    required this.children,
    super.key,
    this.maxItems = 4,
    this.overflowLabel,
    this.spacing = 4,
    this.runSpacing = 4,
  });

  final List<Widget> children;

  /// Maximum number of visible slots, including the overflow button. Null
  /// disables collapsing.
  final int? maxItems;

  /// Accessible name of the overflow button. Null uses the breadcrumb's
  /// `labels`, then the locale provider, then the English default.
  final String? overflowLabel;
  final double spacing;
  final double runSpacing;

  @override
  State<BeuiBreadcrumbList> createState() => _BreadcrumbListState();
}

class _BreadcrumbEntry {
  _BreadcrumbEntry(this.id, this.child, this.initial);
  final Key id;
  Widget child;
  final bool initial;
  final measure = GlobalKey();
  Rect? exitRect;
  Timer? timer;
}

class _BreadcrumbListState extends State<BeuiBreadcrumbList>
    with TickerProviderStateMixin {
  final _listKey = GlobalKey();
  final _entries = <_BreadcrumbEntry>[];
  _RenderBreadcrumbWrap? _layout;

  List<Widget> _visible() {
    final children = widget.children;
    final maxItems = widget.maxItems;
    final finiteLimit = maxItems == null
        ? children.length
        : (maxItems < 3 ? 3 : maxItems);
    final collapse = maxItems != null && children.length > finiteLimit;
    final tailCount = finiteLimit - 2;
    final visible = collapse
        ? <Widget>[
            children.first,
            BeuiBreadcrumbItem(
              key: const ValueKey<String>('breadcrumb-overflow'),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const BeuiBreadcrumbSeparator(),
                  BeuiBreadcrumbEllipsis(
                    label: widget.overflowLabel,
                    children: children.sublist(1, children.length - tailCount),
                  ),
                ],
              ),
            ),
            ...children.skip(children.length - tailCount),
          ]
        : children;

    return visible;
  }

  @override
  void initState() {
    super.initState();
    _reconcile(initial: true);
  }

  @override
  void didUpdateWidget(BeuiBreadcrumbList old) {
    super.didUpdateWidget(old);
    _reconcile();
  }

  void _reconcile({bool initial = false}) {
    final visible = _visible();
    final next = <_BreadcrumbEntry>[];
    for (var i = 0; i < visible.length; i++) {
      final child = visible[i];
      final id = child.key ?? ValueKey(i);
      final entry =
          _entries.where((entry) => entry.id == id).firstOrNull ??
          _BreadcrumbEntry(id, child, initial);
      entry.child = child;
      entry.exitRect = null;
      entry.timer?.cancel();
      next.add(entry);
    }
    final list = _listKey.currentContext?.findRenderObject() as RenderBox?;
    for (final entry in _entries.where((entry) => !next.contains(entry))) {
      if (entry.exitRect == null) {
        final box =
            entry.measure.currentContext?.findRenderObject() as RenderBox?;
        if (list == null || box == null || !box.hasSize) continue;
        entry.exitRect =
            list.globalToLocal(box.localToGlobal(Offset.zero)) & box.size;
        entry.timer = Timer(const Duration(milliseconds: 200), () {
          if (mounted) setState(() => _entries.remove(entry));
        });
      }
      next.add(entry);
    }
    _entries
      ..clear()
      ..addAll(next);
  }

  @override
  void dispose() {
    _layout?.disposePositions();
    for (final entry in _entries) {
      entry.timer?.cancel();
    }
    super.dispose();
  }

  Widget _item(_BreadcrumbEntry entry) => KeyedSubtree(
    key: entry.measure,
    child: IgnorePointer(
      ignoring: entry.exitRect != null,
      child: ExcludeFocus(
        excluding: entry.exitRect != null,
        child: ExcludeSemantics(
          excluding: entry.exitRect != null,
          child: SingleMotionBuilder(
            value: entry.exitRect == null ? 1 : 0,
            from: entry.initial ? 1 : 0,
            motion: const CurvedMotion(
              Duration(milliseconds: 200),
              beuiEaseOut,
            ),
            child: _BreadcrumbInteraction(
              isEnabled: () =>
                  mounted &&
                  entry.exitRect == null &&
                  _BreadcrumbInteraction.enabledOf(context),
              child: entry.child,
            ),
            builder: (context, p, child) => Opacity(
              opacity: p.clamp(0, 1),
              child: Transform.translate(
                offset: Offset(
                  0,
                  MediaQuery.disableAnimationsOf(context) ? 0 : 6 * (1 - p),
                ),
                child: child,
              ),
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Semantics(
    explicitChildNodes: true,
    child: Stack(
      key: _listKey,
      clipBehavior: Clip.none,
      children: [
        _BreadcrumbWrap(
          vsync: this,
          onCreated: (layout) => _layout = layout,
          ids: [
            for (final entry in _entries.where(
              (entry) => entry.exitRect == null,
            ))
              entry.id,
          ],
          reduce: MediaQuery.disableAnimationsOf(context),
          spacing: widget.spacing,
          runSpacing: widget.runSpacing,
          children: [
            for (final entry in _entries.where(
              (entry) => entry.exitRect == null,
            ))
              _item(entry),
          ],
        ),
        for (final entry in _entries.where((entry) => entry.exitRect != null))
          Positioned.fromRect(rect: entry.exitRect!, child: _item(entry)),
      ],
    ),
  );
}

class _BreadcrumbWrap extends MultiChildRenderObjectWidget {
  const _BreadcrumbWrap({
    required this.vsync,
    required this.ids,
    required this.reduce,
    required this.spacing,
    required this.runSpacing,
    required this.onCreated,
    required super.children,
  });
  final TickerProvider vsync;
  final List<Key> ids;
  final bool reduce;
  final double spacing, runSpacing;
  final ValueChanged<_RenderBreadcrumbWrap> onCreated;
  @override
  _RenderBreadcrumbWrap createRenderObject(BuildContext context) {
    final layout = _RenderBreadcrumbWrap(
      vsync,
      ids,
      reduce,
      spacing,
      runSpacing,
      Directionality.of(context),
    );
    onCreated(layout);
    return layout;
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderBreadcrumbWrap renderObject,
  ) {
    renderObject
      ..configure(ids, reduce)
      ..spacing = spacing
      ..runSpacing = runSpacing
      ..textDirection = Directionality.of(context);
  }
}

class _BreadcrumbPosition {
  _BreadcrumbPosition(this.target, TickerProvider vsync, VoidCallback changed)
    : x = SingleMotionController(
        motion: beuiSpringLayout,
        vsync: vsync,
        initialValue: target.dx,
      ),
      y = SingleMotionController(
        motion: beuiSpringLayout,
        vsync: vsync,
        initialValue: target.dy,
      ) {
    x.addListener(changed);
    y.addListener(changed);
  }
  Offset target;
  final SingleMotionController x, y;
  void move(Offset next) {
    if (next.dx != target.dx) x.animateTo(next.dx);
    if (next.dy != target.dy) y.animateTo(next.dy);
    target = next;
  }

  void dispose() {
    x.dispose();
    y.dispose();
  }
}

class _RenderBreadcrumbWrap extends RenderWrap {
  _RenderBreadcrumbWrap(
    this.vsync,
    this.ids,
    this.reduce,
    double spacing,
    double runSpacing,
    TextDirection textDirection,
  ) : super(
        spacing: spacing,
        runSpacing: runSpacing,
        textDirection: textDirection,
        crossAxisAlignment: WrapCrossAlignment.center,
      );
  final TickerProvider vsync;
  List<Key> ids;
  bool reduce;
  final _positions = <Key, _BreadcrumbPosition>{};
  void configure(List<Key> next, bool reduced) {
    for (final key in _positions.keys.toList()) {
      if (reduced || !next.contains(key)) _positions.remove(key)!.dispose();
    }
    ids = next;
    reduce = reduced;
    markNeedsLayout();
  }

  void disposePositions() {
    for (final position in _positions.values) {
      position.dispose();
    }
    _positions.clear();
  }

  @override
  void dispose() {
    disposePositions();
    super.dispose();
  }

  @override
  void performLayout() {
    super.performLayout();
    if (reduce) return;
    RenderBox? child = firstChild;
    var index = 0;
    var extent = size;
    while (child != null) {
      final data = child.parentData! as WrapParentData;
      final position = _positions.putIfAbsent(
        ids[index++],
        () => _BreadcrumbPosition(data.offset, vsync, markNeedsLayout),
      );
      position.move(data.offset);
      data.offset = Offset(position.x.value, position.y.value);
      extent = Size(
        extent.width > data.offset.dx + child.size.width
            ? extent.width
            : data.offset.dx + child.size.width,
        extent.height > data.offset.dy + child.size.height
            ? extent.height
            : data.offset.dy + child.size.height,
      );
      child = data.nextSibling;
    }
    size = constraints.constrain(extent);
  }
}

/// One path segment. Use stable keys when replacing route segments.
class BeuiBreadcrumbItem extends StatelessWidget {
  const BeuiBreadcrumbItem({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(container: true, explicitChildNodes: true, child: child);
  }
}

class _BreadcrumbInteraction extends InheritedWidget {
  const _BreadcrumbInteraction({
    required this.isEnabled,
    required super.child,
    this.panel = false,
    this.onPicked,
  });

  /// Whether this is the overflow panel.
  final bool panel;

  final bool Function() isEnabled;

  /// Closes the overflow panel once one of its links was followed.
  final VoidCallback? onPicked;

  static void picked(BuildContext context) => context
      .getInheritedWidgetOfExactType<_BreadcrumbInteraction>()
      ?.onPicked
      ?.call();

  static bool inPanel(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_BreadcrumbInteraction>()?.panel ??
      false;

  static bool enabledOf(BuildContext context) =>
      context
          .getInheritedWidgetOfExactType<_BreadcrumbInteraction>()
          ?.isEnabled() ??
      true;

  @override
  bool updateShouldNotify(_BreadcrumbInteraction oldWidget) => false;
}

/// An ancestor path segment. [onPressed] may update the current path.
class BeuiBreadcrumbLink extends StatefulWidget {
  const BeuiBreadcrumbLink({
    required this.child,
    super.key,
    this.onPressed,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onPressed;
  final String? semanticLabel;

  @override
  State<BeuiBreadcrumbLink> createState() => _BeuiBreadcrumbLinkState();
}

class _BeuiBreadcrumbLinkState extends State<BeuiBreadcrumbLink> {
  final FocusNode _focusNode = FocusNode(debugLabel: 'BeuiBreadcrumbLink');

  @override
  void initState() {
    super.initState();
    BeuiInputModality.attach();
    _focusNode.addListener(_onChange);
    BeuiInputModality.keyboard.addListener(_onChange);
  }

  @override
  void dispose() {
    BeuiInputModality.keyboard.removeListener(_onChange);
    BeuiInputModality.detach();
    _focusNode.removeListener(_onChange);
    _focusNode.dispose();
    super.dispose();
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final focusVisible =
        _focusNode.hasFocus && BeuiInputModality.keyboard.value;
    return Semantics(
      link: true,
      label: widget.semanticLabel,
      child: BeuiFocusRing(
        focused: focusVisible,
        borderRadius: BorderRadius.circular(999),
        child: TextButton(
          focusNode: _focusNode,
          onPressed: widget.onPressed == null
              ? null
              : () {
                  if (_BreadcrumbInteraction.enabledOf(context)) {
                    widget.onPressed!();
                    if (context.mounted) _BreadcrumbInteraction.picked(context);
                  }
                },
          style:
              TextButton.styleFrom(
                foregroundColor: colors.mutedForeground,
                minimumSize: const Size(0, 32),
                padding: const EdgeInsets.symmetric(horizontal: 12), // px-3
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.standard,
                textStyle: Theme.of(
                  context,
                ).textTheme.labelLarge?.copyWith(fontSize: 14, height: 20 / 14),
                splashFactory: NoSplash.splashFactory,
                shape: const StadiumBorder(), // rounded-full
              ).copyWith(
                // The ring above is the focus indicator, not Material's.
                overlayColor: const WidgetStatePropertyAll(Colors.transparent),
                backgroundColor: WidgetStateProperty.resolveWith((states) {
                  return states.contains(WidgetState.hovered)
                      ? colors.muted.withValues(alpha: 0.6)
                      : Colors.transparent;
                }),
                foregroundColor: WidgetStateColor.resolveWith((states) {
                  return states.contains(WidgetState.hovered)
                      ? colors.foreground
                      : colors.mutedForeground;
                }),
              ),
          child: DefaultTextStyle.merge(
            style: const TextStyle(fontWeight: FontWeight.w500),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// The current path segment, announced as the current page.
class BeuiBreadcrumbPage extends StatelessWidget {
  const BeuiBreadcrumbPage({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    return Semantics(
      container: true,
      label: 'Current page',
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 6,
        ), // px-3
        child: DefaultTextStyle.merge(
          style: TextStyle(
            color: colors.foreground,
            fontWeight: FontWeight.w500,
          ),
          child: child,
        ),
      ),
    );
  }
}

/// A decorative path divider, hidden from semantics.
class BeuiBreadcrumbSeparator extends StatelessWidget {
  const BeuiBreadcrumbSeparator({super.key, this.child});

  final Widget? child;

  @override
  Widget build(BuildContext context) {
    // The overflow panel lists paths one under another, with no dividers.
    if (_BreadcrumbInteraction.inPanel(context)) return const SizedBox.shrink();
    final colors = BeuiColors.resolve(context);
    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: IconTheme(
          data: IconThemeData(
            color: colors.mutedForeground.withValues(alpha: 0.55),
            size: 14,
          ),
          // rtl:rotate-180 in the source.
          child: RotatedBox(
            quarterTurns: Directionality.of(context) == TextDirection.rtl
                ? 2
                : 0,
            child: child ?? Icon(LucideIcons.chevron_right, size: 14),
          ),
        ),
      ),
    );
  }
}

/// A hoverable and keyboard-operable disclosure for hidden ancestor segments.
class BeuiBreadcrumbEllipsis extends StatefulWidget {
  const BeuiBreadcrumbEllipsis({
    required this.children,
    super.key,
    this.label = 'Show hidden paths',
  });

  final List<Widget> children;

  /// Accessible name of the button. Null uses the enclosing breadcrumb's
  /// `labels`, then the locale provider, then the English default.
  final String? label;

  @override
  State<BeuiBreadcrumbEllipsis> createState() => _BeuiBreadcrumbEllipsisState();
}

class _BeuiBreadcrumbEllipsisState extends State<BeuiBreadcrumbEllipsis> {
  bool _open = false;
  final _triggerKey = GlobalKey();
  final _panelKey = GlobalKey();
  final _triggerFocus = FocusNode();
  final _panelFocus = FocusScopeNode();
  Offset _panelOffset = const Offset(0, 38);
  double _panelWidth = 224;
  bool _above = false;
  Timer? _closeTimer;
  final FocusNode _firstLinkFocus = FocusNode(
    debugLabel: 'Breadcrumb overflow first link',
  );

  @override
  void initState() {
    super.initState();
    BeuiInputModality.attach();
    _triggerFocus.addListener(_onTriggerFocus);
    BeuiInputModality.keyboard.addListener(_onTriggerFocus);
  }

  @override
  void dispose() {
    BeuiInputModality.keyboard.removeListener(_onTriggerFocus);
    BeuiInputModality.detach();
    _triggerFocus.removeListener(_onTriggerFocus);
    _closeTimer?.cancel();
    _firstLinkFocus.dispose();
    _triggerFocus.dispose();
    _panelFocus.dispose();
    super.dispose();
  }

  void _onTriggerFocus() {
    if (mounted) setState(() {});
  }

  void _openAndFocus() {
    setState(() => _open = true);
    _focusFirst();
  }

  void _focusFirst([int attempt = 0]) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _open) {
        final link = _panelFocus.traversalDescendants
            .where((node) => node.canRequestFocus && !node.skipTraversal)
            .firstOrNull;
        link?.requestFocus();
        if (link == null && attempt < 3) _focusFirst(attempt + 1);
      }
    });
  }

  void _close() {
    final returnFocus = _panelFocus.hasFocus;
    setState(() => _open = false);
    if (returnFocus) _triggerFocus.requestFocus();
  }

  void _measurePanel([int attempt = 0]) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_open) return;
      final trigger =
          _triggerKey.currentContext?.findRenderObject() as RenderBox?;
      final panel = _panelKey.currentContext?.findRenderObject() as RenderBox?;
      if (trigger == null || panel == null || !panel.hasSize) {
        // The overlay mounts the panel a frame after it opens. Without another
        // look, a menu opened by touch keeps its default place, off the screen.
        if (attempt < 3) _measurePanel(attempt + 1);
        return;
      }
      final rect = trigger.localToGlobal(Offset.zero) & trigger.size;
      final viewport = MediaQuery.sizeOf(context);
      // The source's placement: start-aligned to the trigger, end-aligned when
      // there is little room to the right, and as wide as the room allows.
      final roomRight = viewport.width - rect.left - 8;
      final roomLeft = rect.right - 8;
      final alignEnd = roomRight < 224 && roomLeft > roomRight;
      final width = math.max(
        32.0,
        math.min(224.0, alignEnd ? roomLeft : roomRight),
      );
      final below = viewport.height - rect.bottom;
      final above = below < 280 && rect.top > below;
      final offset = Offset(
        alignEnd ? rect.width - width : 0,
        above ? -panel.size.height - 6 : rect.height + 6,
      );
      if (_panelOffset != offset || _above != above || _panelWidth != width) {
        setState(() {
          _panelOffset = offset;
          _above = above;
          _panelWidth = width;
        });
      }
    });
  }

  void _cancelClose() {
    _closeTimer?.cancel();
    _closeTimer = null;
  }

  void _scheduleClose() {
    _cancelClose();
    _closeTimer = Timer(const Duration(milliseconds: 160), () {
      if (mounted && !_panelFocus.hasFocus && !_triggerFocus.hasFocus) _close();
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final t = BeuiTranslator.of(
      context,
      'breadcrumb',
      beuiBreadcrumbMessages,
      context.dependOnInheritedWidgetOfExactType<_BreadcrumbLabels>()?.labels,
    );
    final label = widget.label ?? t('showHidden');
    final triggerFocusVisible =
        _triggerFocus.hasFocus && BeuiInputModality.keyboard.value;
    _measurePanel();
    return TapRegion(
      groupId: _triggerKey,
      onTapOutside: (_) {
        if (_open) _close();
      },
      child: BeuiOverlay(
        open: _open,
        barrier: false,
        trapFocus: false,
        onDismiss: _close,
        enterDuration: const Duration(milliseconds: 500),
        exitDuration: const Duration(milliseconds: 500),
        overlayBuilder: (context, animation, link) => IgnorePointer(
          ignoring: !_open,
          child: ExcludeFocus(
            excluding: !_open,
            child: ExcludeSemantics(
              excluding: !_open,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: CompositedTransformFollower(
                        link: link,
                        showWhenUnlinked: false,
                        offset: _panelOffset,
                        child: TapRegion(
                          groupId: _triggerKey,
                          child: MouseRegion(
                            onEnter: (_) => _cancelClose(),
                            onExit: (_) => _scheduleClose(),
                            child: SingleMotionBuilder(
                              value: _open ? 1 : 0,
                              from: 0,
                              motion: motionFor(
                                context,
                                beuiSpringPanel,
                                isMovement: true,
                                reducedFallback: const CurvedMotion(
                                  Duration(milliseconds: 120),
                                ),
                              ),
                              builder: (context, p, child) => Opacity(
                                opacity: p.clamp(0, 1),
                                child: MediaQuery.disableAnimationsOf(context)
                                    ? CustomPaint(
                                        painter: _BreadcrumbShadow(
                                          _BreadcrumbMorphClip(1, _above),
                                        ),
                                        child: child,
                                      )
                                    : Transform.scale(
                                        scale: .96 + .04 * p,
                                        alignment: _above
                                            ? Alignment.bottomLeft
                                            : Alignment.topLeft,
                                        child: CustomPaint(
                                          painter: _BreadcrumbShadow(
                                            _BreadcrumbMorphClip(
                                              p.clamp(0, 1),
                                              _above,
                                            ),
                                          ),
                                          child: ClipPath(
                                            clipper: _BreadcrumbMorphClip(
                                              p.clamp(0, 1),
                                              _above,
                                            ),
                                            child: child,
                                          ),
                                        ),
                                      ),
                              ),
                              child: _BreadcrumbInteraction(
                                panel: true,
                                onPicked: _close,
                                isEnabled: () =>
                                    mounted &&
                                    _open &&
                                    _BreadcrumbInteraction.enabledOf(
                                      this.context,
                                    ),
                                child: FocusScope(
                                  node: _panelFocus,
                                  child: Material(
                                    key: _panelKey,
                                    color: colors.background,
                                    shape: RoundedRectangleBorder(
                                      side: BorderSide(color: colors.border),
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child: ConstrainedBox(
                                      constraints: BoxConstraints.tightFor(
                                        width: _panelWidth,
                                      ).copyWith(maxHeight: 256),
                                      child: Padding(
                                        padding: const EdgeInsets.all(8), // p-2
                                        child: SingleChildScrollView(
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              for (
                                                var index = 0;
                                                index < widget.children.length;
                                                index++
                                              )
                                                Focus(
                                                  skipTraversal: true,
                                                  canRequestFocus: false,
                                                  focusNode: index == 0
                                                      ? _firstLinkFocus
                                                      : null,
                                                  child: widget.children[index],
                                                ),
                                            ],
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
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        // Listens for keys only; the button inside is the stop.
        child: Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onKeyEvent: (node, event) {
            if (event is KeyDownEvent &&
                event.logicalKey == LogicalKeyboardKey.arrowDown) {
              _openAndFocus();
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: MouseRegion(
            onEnter: (_) {
              _cancelClose();
              setState(() => _open = true);
            },
            onExit: (_) => _scheduleClose(),
            child: BeuiFocusRing(
              focused: triggerFocusVisible,
              borderRadius: BorderRadius.circular(999),
              child: IconButton(
                key: _triggerKey,
                focusNode: _triggerFocus,
                tooltip: label,
                visualDensity: VisualDensity.standard,
                constraints: const BoxConstraints.tightFor(
                  width: 32,
                  height: 32,
                ),
                onPressed: () {
                  if (_open) {
                    _close();
                  } else if (BeuiInputModality.keyboard.value) {
                    _openAndFocus();
                  } else {
                    setState(() => _open = true);
                  }
                },
                style:
                    IconButton.styleFrom(
                      foregroundColor: colors.mutedForeground,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      minimumSize: const Size(32, 32),
                      maximumSize: const Size(32, 32),
                      padding: EdgeInsets.zero,
                      shape: const CircleBorder(), // rounded-full
                    ).copyWith(
                      overlayColor: const WidgetStatePropertyAll(
                        Colors.transparent,
                      ),
                      backgroundColor: WidgetStateProperty.resolveWith((
                        states,
                      ) {
                        return states.contains(WidgetState.hovered)
                            ? colors.muted.withValues(alpha: 0.6)
                            : Colors.transparent;
                      }),
                      foregroundColor: WidgetStateColor.resolveWith((states) {
                        return states.contains(WidgetState.hovered)
                            ? colors.foreground
                            : colors.mutedForeground;
                      }),
                    ),
                icon: const Icon(LucideIcons.ellipsis, size: 16),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The popover's `drop-shadow(0 10px 18px rgb(0 0 0 / 0.14))`, under whatever
/// part of the panel the morph shows.
class _BreadcrumbShadow extends CustomPainter {
  const _BreadcrumbShadow(this.shape);
  final _BreadcrumbMorphClip shape;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
    shape.getClip(size).shift(const Offset(0, 10)),
    Paint()
      ..color = const Color(0x24000000)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
  );

  @override
  bool shouldRepaint(_BreadcrumbShadow old) => old.shape.shouldReclip(shape);
}

class _BreadcrumbMorphClip extends CustomClipper<Path> {
  const _BreadcrumbMorphClip(this.progress, this.above);
  final double progress;
  final bool above;
  @override
  Path getClip(Size size) {
    final hidden = .92 * (1 - progress);
    final rect = Rect.fromLTRB(
      0,
      above ? size.height * hidden : 0,
      size.width * (1 - hidden),
      above ? size.height : size.height * (1 - hidden),
    );
    return Path()
      ..addRRect(RRect.fromRectAndRadius(rect, const Radius.circular(16)));
  }

  @override
  bool shouldReclip(_BreadcrumbMorphClip old) =>
      old.progress != progress || old.above != above;
}
