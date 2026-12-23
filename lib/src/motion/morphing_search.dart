import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../locale/beui_locale.dart';
import '../overlay/beui_overlay.dart';
import '../theme/beui_colors.dart';
import '../tokens/icons.dart';
import '../tokens/motion.dart';
import '_engine.dart';
import '_focus_ring.dart';
import '_input_modality.dart';
import '_press_target.dart';

/// English defaults for [BeuiMorphingSearch]. Every key is used.
///
/// Override one string per search with `labels`, or app-wide with
/// `BeuiLocaleProvider` under the `morphingSearch` namespace.
const Map<String, String> beuiMorphingSearchMessages = {
  'placeholder': 'Search',
  'empty': 'No results found.',
  'close': 'Close search',
  'dialog': 'Search',
  'results': 'Search results',
};

/// A searchable entry shown by [BeuiMorphingSearch].
@immutable
class BeuiMorphingSearchItem {
  /// Creates a search result.
  const BeuiMorphingSearchItem({
    required this.id,
    required this.title,
    this.description,
    this.keywords = const [],
    this.icon,
    this.onSelect,
  });

  /// Stable result identifier.
  final String id;

  /// Primary result label.
  final String title;

  /// Optional supporting text.
  final String? description;

  /// Additional searchable terms.
  final List<String> keywords;

  /// Optional leading icon.
  final IconData? icon;

  /// Called when this result is selected.
  final VoidCallback? onSelect;
}

/// A search field or compact icon that opens a keyboard-navigable result panel.
class BeuiMorphingSearch extends StatefulWidget {
  /// Creates a morphing search surface.
  const BeuiMorphingSearch({
    required this.items,
    this.placeholder,
    this.shortcut = 'f',
    this.iconOnly = false,
    this.emptyMessage,
    this.open,
    this.defaultOpen = false,
    this.onOpenChange,
    this.onQueryChange,
    this.onSelect,
    this.labels,
    super.key,
  });

  /// Searchable results.
  final List<BeuiMorphingSearchItem> items;

  /// Field and trigger label. Null uses the `placeholder` message.
  final String? placeholder;

  /// Single-key global shortcut; an empty string disables it.
  final String shortcut;

  /// Renders the closed trigger as a compact icon.
  final bool iconOnly;

  /// Text shown when no item matches. Null uses the `empty` message.
  final String? emptyMessage;

  /// Overrides any built-in string (see [beuiMorphingSearchMessages]).
  final BeuiMessages? labels;

  /// Controlled open state.
  final bool? open;

  /// Initial state when uncontrolled.
  final bool defaultOpen;

  /// Called when the requested open state changes.
  final ValueChanged<bool>? onOpenChange;

  /// Called as the query changes.
  final ValueChanged<String>? onQueryChange;

  /// Called after an item-level selection callback.
  final ValueChanged<BeuiMorphingSearchItem>? onSelect;

  @override
  State<BeuiMorphingSearch> createState() => _BeuiMorphingSearchState();
}

// Source `{duration: 0.58, bounce: 0.22}`: motion's `findSpring` (12.43.0) solves
// it to ω = 15.756 with ζ = 0.78.
const _searchMorph = SpringMotion(
  SpringDescription(mass: 1, stiffness: 248.254, damping: 24.579),
);

/// The content's unfold (source `SEARCH_CLIP_TRANSITION`): a tween, so it never
/// snaps ahead of the springing shell.
const _searchClip = CurvedMotion(Duration(milliseconds: 320), beuiEaseOut);

const double _shellRadius = 16; // rounded-2xl

class _BeuiMorphingSearchState extends State<BeuiMorphingSearch> {
  late bool _internalOpen = widget.defaultOpen;
  final _query = TextEditingController();
  late final _focus = FocusNode(onKeyEvent: _handleInputKey);
  final _triggerFocus = FocusNode();
  final _triggerKey = GlobalKey();
  final _resultsScroll = ScrollController();

  /// The highlighted result, by id, and the query it was chosen under. A row
  /// that leaves the list hands the highlight back to the first one.
  String? _cursor;
  String _cursorQuery = '';
  bool _wasOpen = false;

  bool get _open => widget.open ?? _internalOpen;

  int _activeIn(List<BeuiMorphingSearchItem> results) =>
      _cursorQuery != _query.text
      ? 0
      : math.max(0, results.indexWhere((item) => item.id == _cursor));

  void _moveTo(BeuiMorphingSearchItem item) {
    if (_cursor == item.id && _cursorQuery == _query.text) return;
    setState(() {
      _cursor = item.id;
      _cursorQuery = _query.text;
    });
  }

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleGlobalKey);
  }

  @override
  void didUpdateWidget(covariant BeuiMorphingSearch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_open && !_wasOpen) _focusInput();
    if (!_open && _wasOpen) _query.clear();
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleGlobalKey);
    _query.dispose();
    _focus.dispose();
    _triggerFocus.dispose();
    _resultsScroll.dispose();
    super.dispose();
  }

  bool _handleGlobalKey(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    final shortcut = widget.shortcut.toLowerCase();
    if (_open ||
        shortcut.isEmpty ||
        event.logicalKey.keyLabel.toLowerCase() != shortcut ||
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isAltPressed ||
        HardwareKeyboard.instance.isShiftPressed) {
      return false;
    }
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused != null &&
        (focused.widget is EditableText ||
            focused.findAncestorWidgetOfExactType<EditableText>() != null)) {
      return false;
    }
    _setOpen(true);
    return true;
  }

  KeyEventResult _handleInputKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final composing = _query.value.composing;
    if (composing.isValid && !composing.isCollapsed) {
      // The keys belong to the input method while it composes a word.
      return KeyEventResult.ignored;
    }
    final results = _results;
    final active = _activeIn(results);
    if (event.logicalKey == LogicalKeyboardKey.arrowDown ||
        event.logicalKey == LogicalKeyboardKey.arrowUp) {
      if (results.isNotEmpty) {
        final step = event.logicalKey == LogicalKeyboardKey.arrowDown ? 1 : -1;
        _moveTo(results[(active + step).clamp(0, results.length - 1)]);
        _revealActiveResult();
      }
      return KeyEventResult.handled;
    }
    if (event is KeyDownEvent &&
        (event.logicalKey == LogicalKeyboardKey.enter ||
            event.logicalKey == LogicalKeyboardKey.numpadEnter)) {
      if (results.isNotEmpty) _select(results[active]);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// A row's height: `py-2.5`, a `text-sm` title and a `text-xs` description,
  /// each on one line.
  double _extentOf(BeuiMorphingSearchItem item, TextScaler scaler) =>
      20 +
      scaler.scale(14) * 20 / 14 +
      (item.description == null ? 0 : scaler.scale(12) * 16 / 12);

  double _topOf(
    List<BeuiMorphingSearchItem> results,
    int index,
    TextScaler scaler,
  ) =>
      results.take(index).fold(0, (top, item) => top + _extentOf(item, scaler));

  void _revealActiveResult() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_open || !_resultsScroll.hasClients) return;
      final results = _results;
      if (results.isEmpty) return;
      final scaler = MediaQuery.textScalerOf(context);
      final active = _activeIn(results);
      final position = _resultsScroll.position;
      const pad = 8.0;
      final top = pad + _topOf(results, active, scaler);
      final bottom = top + _extentOf(results[active], scaler);
      var target = position.pixels;
      if (top - pad < target) target = top - pad;
      if (bottom + pad > target + position.viewportDimension) {
        target = bottom + pad - position.viewportDimension;
      }
      _resultsScroll.jumpTo(
        target.clamp(position.minScrollExtent, position.maxScrollExtent),
      );
    });
  }

  void _setOpen(bool value) {
    if (widget.open == null) setState(() => _internalOpen = value);
    widget.onOpenChange?.call(value);
    if (value) {
      _query.clear();
      widget.onQueryChange?.call('');
      _cursor = null;
      WidgetsBinding.instance.addPostFrameCallback((_) => _focusInput());
    } else {
      _query.clear();
      widget.onQueryChange?.call('');
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _triggerFocus.requestFocus();
      });
    }
  }

  void _focusInput() {
    if (mounted) _focus.requestFocus();
  }

  List<BeuiMorphingSearchItem> get _results {
    final q = _query.text.trim().toLowerCase();
    if (q.isEmpty) return widget.items;
    return widget.items
        .where(
          (item) => <String>[
            item.title,
            item.description ?? '',
            ...item.keywords,
          ].join(' ').toLowerCase().contains(q),
        )
        .toList();
  }

  void _select(BeuiMorphingSearchItem item) {
    item.onSelect?.call();
    widget.onSelect?.call(item);
    _setOpen(false);
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final t = BeuiTranslator.of(
      context,
      'morphingSearch',
      beuiMorphingSearchMessages,
      widget.labels,
    );
    final placeholder = widget.placeholder ?? t('placeholder');
    _wasOpen = _open;
    return BeuiOverlay(
      open: _open,
      onDismiss: () => _setOpen(false),
      barrierColor: Colors.transparent,
      barrierLabel: t('close'),
      enterDuration: reduce ? Duration.zero : const Duration(milliseconds: 580),
      exitDuration: reduce ? Duration.zero : const Duration(milliseconds: 340),
      overlayBuilder: (context, _, link) =>
          _overlay(context, link, colors, reduce, t, placeholder),
      child: ExcludeSemantics(
        excluding: _open,
        child: IgnorePointer(
          ignoring: _open,
          // The panel starts as this very shape, so it covers the hand-over.
          child: Opacity(
            opacity: _open ? 0 : 1,
            child: _trigger(colors, placeholder),
          ),
        ),
      ),
    );
  }

  Widget _trigger(BeuiColors colors, String placeholder) => KeyedSubtree(
    key: _triggerKey,
    child: BeuiPressTarget(
      label: placeholder,
      expanded: _open,
      focusNode: _triggerFocus,
      ringRadius: 24,
      onActivate: (_) => _setOpen(true),
      // Source `bg-background/60 backdrop-blur-md`.
      builder: (context, state) => ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: beuiBlurSigma(12),
            sigmaY: beuiBlurSigma(12),
          ),
          child: AnimatedContainer(
            key: const ValueKey('beui-morphing-search-trigger'),
            duration: const Duration(milliseconds: 150),
            width: widget.iconOnly ? 48 : 288,
            height: _fieldHeight(context),
            padding: EdgeInsets.symmetric(horizontal: widget.iconOnly ? 0 : 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.background.withValues(alpha: .6),
              border: Border.all(
                color: state.hovered ? colors.borderStrong : colors.border,
              ),
              borderRadius: BorderRadius.circular(999),
            ),
            child: widget.iconOnly
                ? Icon(
                    LucideIcons.search,
                    size: 16,
                    color: colors.mutedForeground,
                  )
                : Row(
                    spacing: 10, // gap-2.5
                    children: [
                      Icon(
                        LucideIcons.search,
                        size: 16,
                        color: colors.mutedForeground,
                      ),
                      Expanded(
                        child: Text(
                          placeholder,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            height: 20 / 14,
                            color: colors.mutedForeground,
                          ),
                        ),
                      ),
                      if (widget.shortcut.isNotEmpty)
                        _KeyHint(
                          label: widget.shortcut.toUpperCase(),
                          colors: colors,
                        ),
                    ],
                  ),
          ),
        ),
      ),
    ),
  );

  /// `h-12`, taller where large text needs it.
  double _fieldHeight(BuildContext context) =>
      math.max(48, MediaQuery.textScalerOf(context).scale(14) * 20 / 14 + 20);

  Widget _overlay(
    BuildContext context,
    LayerLink link,
    BeuiColors colors,
    bool reduce,
    BeuiTranslator t,
    String placeholder,
  ) {
    final media = MediaQuery.of(context);
    final viewport =
        Overlay.of(context, rootOverlay: true).context.findRenderObject()
            as RenderBox;
    final trigger = _triggerKey.currentContext!.findRenderObject() as RenderBox;
    final origin = trigger.localToGlobal(Offset.zero, ancestor: viewport);
    final triggerSize = trigger.size;
    final fieldHeight = _fieldHeight(context);
    final bottom = viewport.size.height - media.viewInsets.bottom - 16;
    final width = math.min(448.0, math.max(0.0, viewport.size.width - 32));
    // The list keeps this height whatever it holds, so the panel does not jump
    // while the query narrows it.
    final resultsHeight = math.min(
      math.max(96.0, math.min(288.0, bottom - origin.dy - fieldHeight - 16)),
      math.max(0.0, bottom - 16 - fieldHeight),
    );
    final panel = Size(width, fieldHeight + resultsHeight);
    final panelOrigin = Offset(
      origin.dx.clamp(16.0, math.max(16.0, viewport.size.width - width - 16)),
      origin.dy.clamp(16.0, math.max(16.0, bottom - panel.height)),
    );

    final shell = ClipRRect(
      borderRadius: BorderRadius.circular(_shellRadius),
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: beuiBlurSigma(24),
          sigmaY: beuiBlurSigma(24),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.background.withValues(alpha: .9),
            border: Border.all(color: colors.border),
            borderRadius: BorderRadius.circular(_shellRadius),
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );

    final content = Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: t('dialog'),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _field(colors, placeholder, fieldHeight),
            SizedBox(
              height: resultsHeight,
              child: _reveal(reduce, _resultsList(context, colors, reduce, t)),
            ),
          ],
        ),
      ),
    );

    // Where the shell is, relative to the panel's resting place: it grows out
    // of the trigger, wherever the screen's edge pushed the panel.
    final home = (origin - panelOrigin) & triggerSize;
    final rest = Offset.zero & panel;
    return CompositedTransformFollower(
      link: link,
      targetAnchor: Alignment.topLeft,
      followerAnchor: Alignment.topLeft,
      showWhenUnlinked: false,
      offset: panelOrigin - origin,
      child: SizedBox(
        key: const ValueKey('beui-morphing-search-panel'),
        width: panel.width,
        height: panel.height,
        child: reduce
            ? Opacity(
                opacity: _open ? 1 : 0,
                child: Stack(fit: StackFit.expand, children: [shell, content]),
              )
            : MotionBuilder<Rect>(
                value: _open ? rest : home,
                from: home,
                converter: const RectMotionConverter(),
                motion: _searchMorph,
                builder: (context, spot, _) {
                  final rect = Rect.fromLTWH(
                    spot.left,
                    spot.top,
                    math.max(0, spot.width),
                    math.max(0, spot.height),
                  );
                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fromRect(
                        rect: rect,
                        child: KeyedSubtree(
                          key: const ValueKey('beui-morphing-search-shell'),
                          child: shell,
                        ),
                      ),
                      Positioned.fill(
                        child: SingleMotionBuilder(
                          value: _open ? 1 : 0,
                          from: 0,
                          motion: _searchMorph,
                          builder: (context, opacity, child) => Opacity(
                            opacity: opacity.clamp(0.0, 1.0),
                            child: child,
                          ),
                          child: SingleMotionBuilder(
                            value: _open ? 1 : 0,
                            from: 0,
                            motion: _searchClip,
                            // Never past the shell, which the tween can outrun.
                            builder: (context, p, child) => ClipRRect(
                              clipper: _UnfoldClip(
                                home,
                                rect,
                                p.clamp(0.0, 1.0),
                              ),
                              child: child,
                            ),
                            child: content,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
      ),
    );
  }

  Widget _field(BeuiColors colors, String placeholder, double height) =>
      Container(
        height: height,
        padding: EdgeInsets.symmetric(horizontal: widget.iconOnly ? 16 : 14),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colors.border)),
        ),
        child: Row(
          spacing: 10,
          children: [
            Icon(LucideIcons.search, size: 16, color: colors.mutedForeground),
            Expanded(
              child: TextField(
                controller: _query,
                focusNode: _focus,
                autofocus: true,
                onChanged: (value) {
                  widget.onQueryChange?.call(value);
                  if (!mounted) return;
                  setState(() {});
                  _revealActiveResult();
                },
                onSubmitted: (_) {
                  final results = _results;
                  if (results.isNotEmpty) _select(results[_activeIn(results)]);
                },
                onEditingComplete: () {},
                decoration: InputDecoration.collapsed(
                  hintText: placeholder,
                  hintStyle: TextStyle(
                    fontSize: 14,
                    color: colors.mutedForeground,
                  ),
                ),
                style: TextStyle(fontSize: 14, color: colors.foreground),
              ),
            ),
            ExcludeSemantics(
              child: _KeyHint(label: 'Esc', colors: colors),
            ),
          ],
        ),
      );

  /// The list's own entrance: a fade from 6px below, after which the shell and
  /// the clip carry it. Leaving, it holds for 180ms first.
  Widget _reveal(bool reduce, Widget child) => reduce
      ? child
      : TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: _open ? 1 : 0),
          duration: Duration(milliseconds: _open ? 160 : 340),
          curve: _open
              ? beuiEaseOut
              : const Interval(180 / 340, 1, curve: beuiEaseOut),
          builder: (context, p, child) => Opacity(
            opacity: p,
            child: Transform.translate(
              offset: Offset(0, 6 * (1 - p)),
              child: child,
            ),
          ),
          child: child,
        );

  Widget _resultsList(
    BuildContext context,
    BeuiColors colors,
    bool reduce,
    BeuiTranslator t,
  ) {
    final results = _results;
    final active = _activeIn(results);
    final scaler = MediaQuery.textScalerOf(context);
    if (results.isEmpty) {
      return Semantics(
        container: true,
        liveRegion: true,
        child: Padding(
          // `p-2` and `px-3 py-8`.
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
          child: Text(
            widget.emptyMessage ?? t('empty'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              height: 20 / 14,
              color: colors.mutedForeground,
            ),
          ),
        ),
      );
    }
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: t('results'),
      child: SingleChildScrollView(
        controller: _resultsScroll,
        padding: const EdgeInsets.all(8),
        child: Stack(
          children: [
            // One highlight for the list: it glides to the row.
            MotionBuilder<Offset>(
              value: Offset(
                _topOf(results, active, scaler),
                _extentOf(results[active], scaler),
              ),
              converter: const OffsetMotionConverter(),
              motion: beuiSpringLayout,
              active: !reduce,
              builder: (context, spot, child) {
                final at = reduce
                    ? Offset(
                        _topOf(results, active, scaler),
                        _extentOf(results[active], scaler),
                      )
                    : spot;
                return Positioned(
                  left: 0,
                  right: 0,
                  top: at.dx,
                  height: math.max(0, at.dy),
                  child: child!,
                );
              },
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.foreground.withValues(alpha: .05),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            Column(
              children: [
                for (final (index, item) in results.indexed)
                  _ResultRow(
                    key: ValueKey(item.id),
                    item: item,
                    height: _extentOf(item, scaler),
                    active: index == active,
                    colors: colors,
                    onAim: () => _moveTo(item),
                    onTap: () => _select(item),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Unfolds the content from the trigger's box to the whole panel (source
/// `clip-path: inset(... round 24px)` to `inset(0 round 16px)`).
class _UnfoldClip extends CustomClipper<RRect> {
  const _UnfoldClip(this.home, this.shell, this.progress);

  final Rect home;
  final Rect shell;
  final double progress;

  Rect _shown(Size size) {
    final rect = Rect.lerp(
      home,
      Offset.zero & size,
      progress,
    )!.intersect(shell);
    return rect.width > 0 && rect.height > 0 ? rect : Rect.zero;
  }

  @override
  RRect getClip(Size size) => RRect.fromRectAndRadius(
    _shown(size),
    Radius.circular(24 + (_shellRadius - 24) * progress),
  );

  @override
  bool shouldReclip(_UnfoldClip old) =>
      old.home != home || old.shell != shell || old.progress != progress;
}

/// One result: aimed at by the pointer or by focus, chosen by a press.
class _ResultRow extends StatefulWidget {
  const _ResultRow({
    required this.item,
    required this.height,
    required this.active,
    required this.colors,
    required this.onAim,
    required this.onTap,
    super.key,
  });

  final BeuiMorphingSearchItem item;
  final double height;
  final bool active;
  final BeuiColors colors;
  final VoidCallback onAim;
  final VoidCallback onTap;

  @override
  State<_ResultRow> createState() => _ResultRowState();
}

class _ResultRowState extends State<_ResultRow> {
  final _focus = FocusNode(debugLabel: 'Search result');

  @override
  void initState() {
    super.initState();
    BeuiInputModality.attach();
    BeuiInputModality.keyboard.addListener(_refresh);
  }

  @override
  void dispose() {
    BeuiInputModality.keyboard.removeListener(_refresh);
    BeuiInputModality.detach();
    _focus.dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted && _focus.hasFocus) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final colors = widget.colors;
    return FocusableActionDetector(
      focusNode: _focus,
      // The row's own node says it; here it would be a second, silent stop.
      includeFocusSemantics: false,
      mouseCursor: SystemMouseCursors.click,
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
      },
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onTap();
            return null;
          },
        ),
      },
      onFocusChange: (focused) {
        setState(() {});
        if (focused) widget.onAim();
      },
      child: Semantics(
        container: true,
        button: true,
        focusable: true,
        focused: _focus.hasFocus,
        onFocus: _focus.requestFocus,
        selected: widget.active,
        label: [item.title, ?item.description].join(', '),
        onTap: widget.onTap,
        excludeSemantics: true,
        child: MouseRegion(
          // A move, not an enter: a list that scrolls under a still pointer
          // must not take the highlight from the arrow keys.
          onHover: (_) => widget.onAim(),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            child: BeuiFocusRing(
              focused: _focus.hasFocus && BeuiInputModality.keyboard.value,
              borderRadius: BorderRadius.circular(999),
              child: SizedBox(
                height: widget.height,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16), // px-4
                  child: Row(
                    spacing: 10,
                    children: [
                      if (item.icon != null)
                        Icon(
                          item.icon,
                          size: 16,
                          color: colors.mutedForeground,
                        ),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                height: 20 / 14,
                                fontWeight: FontWeight.w500,
                                color: colors.foreground,
                              ),
                            ),
                            if (item.description case final description?)
                              Text(
                                description,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 16 / 12,
                                  color: colors.mutedForeground,
                                ),
                              ),
                          ],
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

/// A key cap: `h-7 min-w-7 rounded-md px-2 text-xs`.
class _KeyHint extends StatelessWidget {
  const _KeyHint({required this.label, required this.colors});
  final String label;
  final BeuiColors colors;
  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
    padding: const EdgeInsets.symmetric(horizontal: 8),
    decoration: BoxDecoration(
      border: Border.all(color: colors.border),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Center(
      widthFactor: 1,
      heightFactor: 1,
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          height: 16 / 12,
          color: colors.mutedForeground,
        ),
      ),
    ),
  );
}
