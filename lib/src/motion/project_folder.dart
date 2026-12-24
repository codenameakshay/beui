import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;
import 'dart:ui' show SemanticsRole;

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

/// English strings for [BeuiProjectFolder]. Override per instance with
/// `labels`, or app-wide with `BeuiLocaleProvider`.
///
/// Namespace `projectFolder`, the same keys as the source's
/// `projectFolderMessages`. `{count}` fills `countOne` and `countOther`, and
/// `{title}` fills `close`.
const Map<String, String> beuiProjectFolderMessages = {
  'description': 'Updated recently',
  'countOne': '{count} file',
  'countOther': '{count} files',
  'closeOverlay': 'Close file overlay',
  'close': 'Close {title}',
};

/// One preview shown in a [BeuiProjectFolder].
@immutable
class BeuiProjectFolderPreview {
  /// Creates a preview with a stable identifier for its shared-layout motion.
  const BeuiProjectFolderPreview({required this.id, required this.content});

  /// Stable identity for this preview.
  final String id;

  /// Preview artwork.
  final Widget content;
}

/// A folder card that fans out previews and opens them in a modal grid.
class BeuiProjectFolder extends StatefulWidget {
  /// Creates a project folder.
  const BeuiProjectFolder({
    required this.title,
    this.description,
    this.previews = const [],
    this.count,
    this.itemLabel,
    this.open,
    this.defaultOpen = false,
    this.onOpenChange,
    this.expanded,
    this.defaultExpanded = false,
    this.onExpandedChange,
    this.onClick,
    this.disabled = false,
    this.semanticLabel,
    this.labels,
    super.key,
  });

  /// Folder title.
  final String title;

  /// Supporting footer text. Defaults to the `description` string
  /// (`Updated recently`).
  final String? description;

  /// Preview cards; only the first five are displayed.
  final List<BeuiProjectFolderPreview> previews;

  /// Footer item count. Defaults to [previews].length.
  final int? count;

  /// Singular noun for the count, such as `file`, pluralized the English way by
  /// adding an `s`. Pass it for English copy only. Null uses the translatable
  /// `countOne` and `countOther` strings.
  final String? itemLabel;

  /// Controls the fanned state when non-null.
  final bool? open;

  /// Initial fanned state when [open] is uncontrolled.
  final bool defaultOpen;

  /// Called when the fanned state changes.
  final ValueChanged<bool>? onOpenChange;

  /// Controls the dialog state when non-null.
  final bool? expanded;

  /// Initial dialog state when [expanded] is uncontrolled.
  final bool defaultExpanded;

  /// Called when the dialog state changes.
  final ValueChanged<bool>? onExpandedChange;

  /// Called after the folder is activated.
  final VoidCallback? onClick;

  /// Disables folder interaction.
  final bool disabled;

  /// Accessible button label. Defaults to [title].
  final String? semanticLabel;

  /// Overrides any built-in string (see [beuiProjectFolderMessages]). A
  /// [description] or [itemLabel] passed directly wins over these.
  final BeuiMessages? labels;

  @override
  State<BeuiProjectFolder> createState() => _BeuiProjectFolderState();
}

const int _maxPreviews = 5;

/// How long the cards get to fly home before the folder takes them back.
const Duration _overlayMotionDuration = Duration(milliseconds: 520);

/// The backdrop's and the header's fade (source `duration: 0.18`).
const Duration _overlayFade = Duration(milliseconds: 180);

/// The overlay's insets (source `inset-x-6 inset-y-8`) and grid gaps.
const double _insetX = 24;
const double _insetY = 32;
const double _gridGap = 12;
const double _headerGap = 24;

class _BeuiProjectFolderState extends State<BeuiProjectFolder> {
  final GlobalKey _buttonKey = GlobalKey();
  final FocusNode _buttonFocus = FocusNode(debugLabel: 'BeuiProjectFolder');
  final FocusNode _closeFocus = FocusNode(debugLabel: 'BeuiProjectFolderClose');
  bool _internalOpen = false;
  bool _internalExpanded = false;
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;
  bool _restoreFocus = false;

  /// Whether the overlay holds the cards, so the folder must not draw them too.
  /// Trails the overlay by a frame when it opens, and lasts until the cards are
  /// home when it closes.
  bool _cardsAway = false;

  /// Whether the overlay was open from the first frame: nothing flies then.
  bool _startedExpanded = false;
  bool _lastExpanded = false;
  Timer? _restoreTimer;

  List<BeuiProjectFolderPreview> get _previews =>
      widget.previews.take(_maxPreviews).toList(growable: false);

  bool get _isExpanded => widget.expanded ?? _internalExpanded;
  bool get _isOpen => (widget.open ?? _internalOpen) || _isExpanded;

  int get _count => widget.count ?? widget.previews.length;

  BeuiTranslator get _t => BeuiTranslator.of(
    context,
    'projectFolder',
    beuiProjectFolderMessages,
    widget.labels,
  );

  String get _countText {
    final noun = widget.itemLabel;
    return noun != null
        ? '$_count $noun${_count == 1 ? '' : 's'}'
        : _t(_count == 1 ? 'countOne' : 'countOther', {'count': _count});
  }

  @override
  void initState() {
    super.initState();
    _internalOpen = widget.defaultOpen;
    _internalExpanded = widget.defaultExpanded;
    _lastExpanded = _startedExpanded = _cardsAway = _isExpanded;
    if (_isExpanded) _focusClose();
    BeuiInputModality.attach();
    BeuiInputModality.keyboard.addListener(_onModality);
  }

  @override
  void didUpdateWidget(covariant BeuiProjectFolder oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncExpanded();
  }

  @override
  void dispose() {
    BeuiInputModality.keyboard.removeListener(_onModality);
    BeuiInputModality.detach();
    _restoreTimer?.cancel();
    _buttonFocus.dispose();
    _closeFocus.dispose();
    super.dispose();
  }

  void _onModality() {
    if (mounted && _buttonFocus.hasFocus) setState(() {});
  }

  void _focusClose() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _isExpanded) _closeFocus.requestFocus();
    });
  }

  void _setOpen(bool value) {
    if (widget.disabled) return;
    if (widget.open == null) setState(() => _internalOpen = value);
    widget.onOpenChange?.call(value);
  }

  void _setExpanded(bool value) {
    if (widget.disabled || (value && _previews.isEmpty)) return;
    if (widget.expanded == null) {
      setState(() => _internalExpanded = value);
      _syncExpanded();
    }
    widget.onExpandedChange?.call(value);
  }

  /// Follows the overlay's state, whoever changed it.
  void _syncExpanded() {
    final expanded = _isExpanded;
    if (expanded == _lastExpanded) return;
    _lastExpanded = expanded;
    _restoreTimer?.cancel();
    if (expanded) {
      _restoreFocus = false;
      _focusClose();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _isExpanded) setState(() => _cardsAway = true);
      });
      return;
    }
    _startedExpanded = false;
    _restoreFocus = true;
    _restoreTimer = Timer(
      MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : _overlayMotionDuration,
      () {
        if (!mounted || _isExpanded) return;
        setState(() => _cardsAway = false);
        if (_restoreFocus && !_buttonFocus.hasFocus) {
          _buttonFocus.requestFocus();
        }
      },
    );
  }

  void _activate() {
    if (widget.disabled) return;
    _setExpanded(true);
    _setOpen(true);
    widget.onClick?.call();
  }

  void _close() {
    _setExpanded(false);
    _setOpen(false);
  }

  Rect _buttonRect() {
    final box = _buttonKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return Rect.zero;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  ({double x, double y, double rotate, double scale, double opacity, int z})
  _previewTransform(int index, int count, {required bool open}) {
    final offset = index - (count - 1) / 2;
    final distance = offset.abs();
    final lift = math.max(0.0, 2 - distance) * 8;
    var x = offset * 44.0;
    var y = 8 - lift;
    var rotate = offset * 6.0;
    var scale = distance == 0 ? 1.04 : (distance == 1 ? 0.95 : 0.88);
    var opacity = distance == 0 ? 1.0 : (distance == 1 ? 0.78 : 0.58);
    if (open) {
      x *= 1.4;
      y -= 8;
      rotate *= 1.3;
      scale *= 1.02;
      opacity = math.min(1, opacity + 0.18);
    }
    return (
      x: x,
      y: y,
      rotate: rotate,
      scale: scale,
      opacity: opacity,
      z: 10 - distance.round(),
    );
  }

  /// Where a card sits in the folder, before its rotation.
  Rect _sourceRect(int index, int count, {required bool open}) {
    final origin = _buttonRect();
    final t = _previewTransform(index, count, open: open);
    final width = 96.0 * t.scale;
    final height = 160.0 * t.scale;
    return Rect.fromLTWH(
      origin.left + origin.width / 2 - 48 + t.x + (96 - width) / 2,
      origin.top + t.y + (160 - height) / 2,
      width,
      height,
    );
  }

  /// The overlay's layout on a [viewport]: the source's `max-w-[61rem]` panel,
  /// from the top on a phone and centred from 640px up, with cards of at most
  /// 160px centred in 2, 3 or 5 equal columns.
  ({double height, Rect header, List<Rect> cards}) _layout(
    Size viewport,
    int count,
    TextScaler scaler,
  ) {
    final columns = viewport.width < 640
        ? 2
        : viewport.width < 1024
        ? 3
        : 5;
    final width = math.max(0.0, math.min(976.0, viewport.width - 2 * _insetX));
    final cell = math.max(0.0, (width - (columns - 1) * _gridGap) / columns);
    final cardWidth = math.min(160.0, cell);
    final cardHeight = cardWidth * 4 / 3;
    final rows = (count / columns).ceil();
    final headerHeight = math.max(
      40.0,
      scaler.scale(20) * 1.4 + 4 + scaler.scale(14) * 20 / 14,
    );
    final content =
        headerHeight +
        _headerGap +
        rows * cardHeight +
        math.max(0, rows - 1) * _gridGap;
    final left = (viewport.width - width) / 2;
    final top = viewport.width < 640
        ? _insetY
        : math.max(_insetY, (viewport.height - content) / 2);
    final gridTop = top + headerHeight + _headerGap;
    return (
      height: math.max(viewport.height, top + content + _insetY),
      header: Rect.fromLTWH(left, top, width, headerHeight),
      cards: [
        for (var i = 0; i < count; i++)
          Rect.fromLTWH(
            left + (i % columns) * (cell + _gridGap) + (cell - cardWidth) / 2,
            gridTop + (i ~/ columns) * (cardHeight + _gridGap),
            cardWidth,
            cardHeight,
          ),
      ],
    );
  }

  Widget _buildOverlay(
    BuildContext context,
    Animation<double> animation,
    LayerLink link,
  ) {
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final viewport = MediaQuery.sizeOf(context);
    final previews = _previews;
    final open = _isExpanded;
    final from = _startedExpanded ? 1.0 : 0.0;
    final layout = _layout(
      viewport,
      previews.length,
      MediaQuery.textScalerOf(context),
    );
    final order = List<int>.generate(previews.length, (i) => i)
      ..sort(
        (a, b) => _previewTransform(
          a,
          previews.length,
          open: true,
        ).z.compareTo(_previewTransform(b, previews.length, open: true).z),
      );

    final page = SizedBox(
      width: viewport.width,
      height: layout.height,
      child: Stack(
        children: [
          Positioned.fromRect(
            rect: layout.header,
            child: SingleMotionBuilder(
              value: open ? 1 : 0,
              from: from,
              active: !reduce,
              motion: const CurvedMotion(_overlayFade, Curves.ease),
              builder: (context, value, child) {
                final p = reduce ? 1.0 : value.clamp(0.0, 1.0);
                // In from 8px below, out to 8px above.
                return Opacity(
                  opacity: p,
                  child: Transform.translate(
                    offset: Offset(0, (open ? 8 : -8) * (1 - p)),
                    child: child,
                  ),
                );
              },
              child: _header(colors),
            ),
          ),
          for (final i in order)
            _FlyingCard(
              key: ValueKey(previews[i].id),
              source: _sourceRect(i, previews.length, open: _isOpen),
              pose: _previewTransform(i, previews.length, open: _isOpen),
              target: layout.cards[i],
              open: open,
              from: from,
              reduce: reduce,
              colors: colors,
              child: previews[i].content,
            ),
        ],
      ),
    );

    return Semantics(
      container: true,
      explicitChildNodes: true,
      role: SemanticsRole.dialog,
      label: widget.title,
      scopesRoute: true,
      namesRoute: true,
      // It scrolls only where the cards do not fit. A scroll view takes the
      // presses meant for the backdrop, so there the page closes itself.
      child: layout.height <= viewport.height
          ? page
          : SingleChildScrollView(
              physics: open
                  ? const ClampingScrollPhysics()
                  : const NeverScrollableScrollPhysics(),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTap: _close,
                child: page,
              ),
            ),
    );
  }

  Widget _header(BeuiColors colors) => Row(
    children: [
      Expanded(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colors.foreground,
                fontSize: 20,
                height: 1.4, // text-xl
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _countText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colors.mutedForeground,
                fontSize: 14,
                height: 20 / 14, // text-sm
              ),
            ),
          ],
        ),
      ),
      const SizedBox(width: 16),
      BeuiPressTarget(
        label: _t('close', {'title': widget.title}),
        focusNode: _closeFocus,
        ringRadius: 20,
        onActivate: (_) => _close(),
        builder: (context, state) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: colors.background.withValues(alpha: 0.5),
            border: Border.all(color: colors.foreground.withValues(alpha: 0.1)),
          ),
          child: Icon(
            LucideIcons.x,
            size: 16,
            color: state.hovered ? colors.foreground : colors.mutedForeground,
          ),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final previews = _previews;
    final isExpanded = _isExpanded;
    final isOpen = _isOpen;
    final focusVisible =
        _buttonFocus.hasFocus && BeuiInputModality.keyboard.value;
    final layoutMotion = motionFor(context, beuiSpringLayout, isMovement: true);
    final pressMotion = motionFor(context, beuiSpringPress, isMovement: true);
    final openTargets = [
      for (var i = 0; i < previews.length; i++)
        _previewTransform(i, previews.length, open: true),
    ];
    final restTargets = [
      for (var i = 0; i < previews.length; i++)
        _previewTransform(i, previews.length, open: false),
    ];
    final fanOrder = List<int>.generate(previews.length, (i) => i)
      ..sort((a, b) => restTargets[a].z.compareTo(restTargets[b].z));

    return BeuiOverlay(
      open: isExpanded,
      onDismiss: _close,
      barrierColor: colors.background.withValues(alpha: 0.8),
      barrierBlur: beuiBlurSigma(24),
      barrierLabel: _t('closeOverlay'),
      barrierEnterDuration: reduce ? Duration.zero : _overlayFade,
      barrierExitDuration: reduce ? Duration.zero : _overlayFade,
      enterDuration: reduce ? Duration.zero : _overlayMotionDuration,
      exitDuration: reduce ? Duration.zero : _overlayMotionDuration,
      overlayBuilder: _buildOverlay,
      child: SizedBox(
        width: 288,
        height: 224,
        child: Focus(
          focusNode: _buttonFocus,
          canRequestFocus: !widget.disabled,
          skipTraversal: isExpanded,
          onFocusChange: (focused) {
            if (_restoreFocus && focused) {
              _restoreFocus = false;
              setState(() => _focused = false);
              return;
            }
            setState(() => _focused = focused);
            if (!isExpanded && !_restoreFocus) _setOpen(focused || _hovered);
          },
          onKeyEvent: (node, event) {
            if (event is KeyDownEvent &&
                (event.logicalKey == LogicalKeyboardKey.enter ||
                    event.logicalKey == LogicalKeyboardKey.space)) {
              _activate();
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: Semantics(
            button: true,
            enabled: !widget.disabled,
            label: widget.semanticLabel ?? widget.title,
            expanded: isExpanded,
            hint: 'Opens a dialog',
            onTap: widget.disabled ? null : _activate,
            child: GestureDetector(
              key: _buttonKey,
              behavior: HitTestBehavior.opaque,
              onTap: widget.disabled ? null : _activate,
              onTapDown: widget.disabled
                  ? null
                  : (_) => setState(() => _pressed = true),
              onTapUp: widget.disabled
                  ? null
                  : (_) => setState(() => _pressed = false),
              onTapCancel: () => setState(() => _pressed = false),
              child: MouseRegion(
                cursor: widget.disabled
                    ? SystemMouseCursors.basic
                    : SystemMouseCursors.click,
                onEnter: (_) {
                  _hovered = true;
                  if (!isExpanded) _setOpen(true);
                },
                onExit: (_) {
                  _hovered = false;
                  if (!isExpanded) _setOpen(_focused);
                },
                child: SingleMotionBuilder(
                  value: _pressed && !reduce ? 0.98 : 1,
                  motion: pressMotion,
                  builder: (context, scale, child) =>
                      Transform.scale(scale: scale, child: child),
                  child: Opacity(
                    opacity: widget.disabled ? 0.5 : 1,
                    child: BeuiFocusRing(
                      focused: focusVisible,
                      borderRadius: BorderRadius.circular(16),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned.fill(
                            child: SingleMotionBuilder(
                              value: isOpen && !reduce ? 15.0 : 0.0,
                              motion: layoutMotion,
                              builder: (context, angle, child) => Transform(
                                alignment: Alignment.bottomCenter,
                                transform: Matrix4.identity()
                                  ..setEntry(3, 2, 1 / 1200)
                                  ..rotateX(
                                    (reduce ? 0 : angle) * math.pi / 180,
                                  ),
                                child: child,
                              ),
                              // Source `bg-background/25 backdrop-blur-xl`.
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(16),
                                child: BackdropFilter(
                                  filter: ImageFilter.blur(
                                    sigmaX: beuiBlurSigma(24),
                                    sigmaY: beuiBlurSigma(24),
                                  ),
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: colors.background.withValues(
                                        alpha: 0.25,
                                      ),
                                      border: Border.all(
                                        color: colors.border.withValues(
                                          alpha: colors.border.a * 0.7,
                                        ),
                                      ),
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (!_cardsAway)
                            for (final i in fanOrder)
                              _FanPreview(
                                preview: previews[i],
                                colors: colors,
                                rest: restTargets[i],
                                open: openTargets[i],
                                isOpen: isOpen && !reduce,
                                motion: layoutMotion,
                              ),
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: SingleMotionBuilder(
                              value: isOpen && !reduce ? -25.0 : 0.0,
                              motion: layoutMotion,
                              builder: (context, angle, child) => Transform(
                                alignment: Alignment.bottomCenter,
                                transform: Matrix4.identity()
                                  ..setEntry(3, 2, 1 / 1200)
                                  ..rotateX(
                                    (reduce ? 0 : angle) * math.pi / 180,
                                  ),
                                child: child,
                              ),
                              child: _FolderFront(
                                title: widget.title,
                                countText: _countText,
                                description:
                                    widget.description ?? _t('description'),
                                colors: colors,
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
        ),
      ),
    );
  }
}

class _FanPreview extends StatelessWidget {
  const _FanPreview({
    required this.preview,
    required this.colors,
    required this.rest,
    required this.open,
    required this.isOpen,
    required this.motion,
  });

  final BeuiProjectFolderPreview preview;
  final BeuiColors colors;
  final ({
    double x,
    double y,
    double rotate,
    double scale,
    double opacity,
    int z,
  })
  rest;
  final ({
    double x,
    double y,
    double rotate,
    double scale,
    double opacity,
    int z,
  })
  open;
  final bool isOpen;
  final Motion motion;

  Rect _rect(
    ({double x, double y, double rotate, double scale, double opacity, int z})
    value,
  ) {
    final width = 96.0 * value.scale;
    final height = 160.0 * value.scale;
    return Rect.fromLTWH(
      96 + value.x + (96 - width) / 2,
      value.y + (160 - height) / 2,
      width,
      height,
    );
  }

  @override
  Widget build(BuildContext context) => MotionBuilder<Rect>(
    value: _rect(isOpen ? open : rest),
    motion: motion,
    converter: const RectMotionConverter(),
    builder: (context, rect, child) {
      final start = _rect(rest);
      final end = _rect(open);
      final dx = end.left - start.left;
      final dy = end.top - start.top;
      final progress = dx.abs() >= dy.abs()
          ? (dx == 0 ? 0.0 : (rect.left - start.left) / dx)
          : (dy == 0 ? 0.0 : (rect.top - start.top) / dy);
      final t = progress.clamp(0.0, 1.0);
      return Positioned.fromRect(
        rect: rect,
        child: Transform.rotate(
          angle:
              (rest.rotate + (open.rotate - rest.rotate) * t) * math.pi / 180,
          child: Opacity(
            opacity: rest.opacity + (open.opacity - rest.opacity) * t,
            child: child,
          ),
        ),
      );
    },
    child: DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(
          color: colors.border.withValues(alpha: colors.border.a * 0.8),
        ),
        borderRadius: BorderRadius.circular(8),
        color: colors.background.withValues(alpha: 0.45),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(7),
        child: preview.content,
      ),
    ),
  );
}

class _FolderFront extends StatelessWidget {
  const _FolderFront({
    required this.title,
    required this.countText,
    required this.description,
    required this.colors,
  });

  final String title;
  final String countText;
  final String description;
  final BeuiColors colors;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(16),
    // Source `bg-background/60 backdrop-blur-2xl`: the cards show through, soft.
    child: BackdropFilter(
      filter: ImageFilter.blur(
        sigmaX: beuiBlurSigma(40),
        sigmaY: beuiBlurSigma(40),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.background.withValues(alpha: 0.6),
          border: Border.all(
            color: colors.border.withValues(alpha: colors.border.a * 0.8),
          ),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 64),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                heightFactor: 1,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.foreground,
                      fontSize: 20,
                      height: 1.25, // leading-tight
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ),
            Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: colors.border.withValues(
                      alpha: colors.border.a * 0.65,
                    ),
                  ),
                ),
              ),
              child: Row(
                children: [
                  Text(
                    countText,
                    style: TextStyle(
                      color: colors.foreground.withValues(alpha: 0.7),
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        color: colors.mutedForeground,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// One card on its way between the folder and the grid. It leaves the folder's
/// tilt, fade and corners behind as it goes, and takes them back on the way
/// home, so the hand-over to the folder's own card is not seen.
class _FlyingCard extends StatelessWidget {
  const _FlyingCard({
    required this.source,
    required this.pose,
    required this.target,
    required this.open,
    required this.from,
    required this.reduce,
    required this.colors,
    required this.child,
    super.key,
  });

  final Rect source;
  final ({
    double x,
    double y,
    double rotate,
    double scale,
    double opacity,
    int z,
  })
  pose;
  final Rect target;
  final bool open;
  final double from;
  final bool reduce;
  final BeuiColors colors;
  final Widget child;

  Widget _at(double p, Widget content) {
    final shown = p.clamp(0.0, 1.0);
    final radius = 8 + 4 * shown;
    return Positioned.fromRect(
      rect: Rect.lerp(source, target, p)!,
      child: Transform.rotate(
        angle: pose.rotate * (1 - p) * math.pi / 180,
        child: Opacity(
          opacity: pose.opacity + (1 - pose.opacity) * shown,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: colors.background.withValues(alpha: 0.5),
              border: Border.all(
                color: colors.border.withValues(alpha: colors.border.a * 0.8),
              ),
              borderRadius: BorderRadius.circular(radius),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(radius - 1),
              child: content,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => reduce
      ? _at(open ? 1 : 0, child)
      : SingleMotionBuilder(
          value: open ? 1 : 0,
          from: from,
          motion: beuiSpringLayout,
          builder: (context, p, child) => _at(p, child!),
          child: child,
        );
}
