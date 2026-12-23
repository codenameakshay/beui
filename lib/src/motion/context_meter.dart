/// A pill that shows how full a model's context window is, and grows into a
/// breakdown of what fills it.
///
/// Port of `components/agents/context-meter.tsx`.
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';

import '../locale/beui_locale.dart';
import '../overlay/beui_overlay.dart';
import '../theme/beui_colors.dart';
import '../tokens/icons.dart';
import '../tokens/motion.dart';
import '_announcer.dart';
import '_engine.dart';
import '_press_target.dart';
import '_spinner.dart';
import 'animated_number.dart';
import 'micro/_micro_button.dart' show MicroTween;
import 'tooltip.dart';

/// English strings for [BeuiContextMeter]. Override with `labels`.
const Map<String, String> beuiContextMeterMessages = {
  'trigger': 'Context window: {percent}% used, {used} of {limit} tokens',
  'collapse': 'Hide context breakdown',
  'tokens': '/ {limit} tokens',
  'free': 'Free',
  'warning': 'Nearing the limit. Compact to free up space.',
  'danger': 'Almost full. Older messages may be dropped.',
  'compact': 'Compact',
  'compacting': 'Compacting',
  'warningReached': 'Context window {percent}% full',
};

/// Which way the pill of a [BeuiContextMeter] grows into the panel.
enum BeuiContextMeterSide {
  /// Up from the pill.
  top,

  /// Down from the pill.
  bottom,
}

/// The edge of the pill the panel stays lined up with as it grows.
enum BeuiContextMeterAlign {
  /// The left edge.
  start,

  /// The right edge.
  end,
}

/// One part of what fills the context window.
@immutable
class BeuiContextSegment {
  /// Creates a segment with a stable [id].
  const BeuiContextSegment({
    required this.id,
    required this.label,
    required this.tokens,
  });

  /// Stable key for the segment.
  final String id;

  /// Name shown in the breakdown, such as "System prompt" or "Messages".
  final String label;

  /// Tokens this segment takes up.
  final int tokens;
}

enum _Level { normal, warning, danger }

// Springs from the source, resolved through motion's findSpring.
// { duration: 0.5, bounce: 0.2 }
const _morphOpen = SpringMotion(
  SpringDescription(mass: 1, stiffness: 323.589, damping: 28.782),
);
// { duration: 0.4, bounce: 0.12 }: the open bounce would pinch the pill.
const _morphClose = SpringMotion(
  SpringDescription(mass: 1, stiffness: 456.941, damping: 37.622),
);
// { duration: 0.55, bounce: 0.18 }
const _fill = SpringMotion(
  SpringDescription(mass: 1, stiffness: 259.652, damping: 26.426),
);

const _barDelay = 0.12;
const _barStagger = 0.05;
const _contentOut = CurvedMotion(Duration(milliseconds: 120), beuiEaseOut);
const _itemIn = CurvedMotion(Duration(milliseconds: 220), beuiEaseOut);
const _itemDelay = 0.06;
const _itemStagger = 0.03;
const _radius = 16.0;
const _rowHeight = 32.0;
const _panelWidth = 288.0;
const _ring = 16.0;
const _stroke = 2.0;
// Tailwind's default colour transition.
const _colorEase = Cubic(0.4, 0, 0.2, 1);

Duration _seconds(double value) =>
    Duration(microseconds: (value * 1e6).round());

/// `Intl.NumberFormat("en", { notation: "compact" })` with at most one decimal,
/// in lower case: 42.1k, 200k, 1m.
String _compactTokens(int tokens) {
  var value = tokens.toDouble();
  const units = ['', 'k', 'm', 'b', 't'];
  var unit = 0;
  while ((value * 10).round() / 10 >= 1000 && unit < units.length - 1) {
    value /= 1000;
    unit++;
  }
  final text = value.toStringAsFixed(1);
  final trimmed = text.endsWith('.0')
      ? text.substring(0, text.length - 2)
      : text;
  return '$trimmed${units[unit]}';
}

/// A pill with a ring that shows how much of a model's context window a chat
/// uses.
///
/// Pressing it grows the pill itself into a breakdown by segment, with what is
/// left and, near the limit, a warning. It folds back into the pill on close.
/// The app owns the counting: pass the [segments] in, and shrink them when it
/// compacts.
///
/// ```dart
/// BeuiContextMeter(
///   limit: 200000,
///   segments: const [
///     BeuiContextSegment(id: 'system', label: 'System prompt', tokens: 6200),
///     BeuiContextSegment(id: 'messages', label: 'Messages', tokens: 84000),
///   ],
///   onCompact: compact,
/// )
/// ```
///
/// A keyboard press opens it at once, with no morph, and moves focus into the
/// panel. Reduced motion drops the morph too.
class BeuiContextMeter extends StatefulWidget {
  /// Creates a context meter.
  const BeuiContextMeter({
    required this.segments,
    required this.limit,
    this.warnAt = 0.8,
    this.dangerAt = 0.95,
    this.onCompact,
    this.compacting = false,
    this.formatTokens,
    this.side = BeuiContextMeterSide.top,
    this.align = BeuiContextMeterAlign.start,
    this.labels,
    super.key,
  });

  /// What fills the context window, in display order. The meter shows the sum.
  final List<BeuiContextSegment> segments;

  /// Size of the context window in tokens.
  final int limit;

  /// Share of the window (0 to 1) where the meter turns to the warning color.
  final double warnAt;

  /// Share of the window (0 to 1) where the meter turns to the danger color.
  final double dangerAt;

  /// Shows a Compact button in the panel and runs when it is pressed. Shrink
  /// the segments yourself.
  final VoidCallback? onCompact;

  /// Shows the Compact button as busy and blocks it while your compaction runs.
  final bool compacting;

  /// Formats a token count. Default: compact notation, such as 42.1k.
  final String Function(int tokens)? formatTokens;

  /// Which way the pill grows into the panel.
  final BeuiContextMeterSide side;

  /// The pill's edge the panel stays lined up with as it grows.
  final BeuiContextMeterAlign align;

  /// Overrides for any string in [beuiContextMeterMessages].
  final Map<String, String>? labels;

  @override
  State<BeuiContextMeter> createState() => _BeuiContextMeterState();
}

class _BeuiContextMeterState extends State<BeuiContextMeter>
    with TickerProviderStateMixin {
  bool _open = false;
  // The panel stays built until it has folded back into the pill.
  bool _panelShown = false;
  // Opened or closed from the keyboard: no morph, and focus moves.
  bool _instant = false;
  // Counts opens from the closed state, so the entrance plays once for each.
  int _opening = 0;
  DateTime? _openedAt;
  late final SingleMotionController _morph;
  late final SingleMotionController _progress;
  // Where the ring is headed.
  late double _shownShare = _share;
  late _Level _lastLevel;
  String _announcement = '';

  final Object _tapGroup = Object();
  final GlobalKey _pillKey = GlobalKey();
  final FocusNode _pillFocus = FocusNode(debugLabel: 'context meter pill');
  final FocusNode _headerFocus = FocusNode(debugLabel: 'context meter header');
  final FocusNode _panelFocus = FocusNode(
    debugLabel: 'context meter panel',
    canRequestFocus: false,
    skipTraversal: true,
  );

  int get _used =>
      widget.segments.fold(0, (sum, s) => sum + math.max(0, s.tokens));

  double get _share => widget.limit > 0 ? math.min(1, _used / widget.limit) : 0;

  int get _percent => (_share * 100).round();

  // From the rounded percent, so the color always agrees with the number shown.
  _Level get _level => _percent >= widget.dangerAt * 100
      ? _Level.danger
      : _percent >= widget.warnAt * 100
      ? _Level.warning
      : _Level.normal;

  @override
  void initState() {
    super.initState();
    _morph = SingleMotionController(motion: _morphOpen, vsync: this);
    _progress = SingleMotionController(
      motion: _fill,
      vsync: this,
      initialValue: _shownShare,
    );
    _lastLevel = _level;
  }

  @override
  void didUpdateWidget(BeuiContextMeter oldWidget) {
    super.didUpdateWidget(oldWidget);
    final share = _share;
    if (share != _shownShare) {
      _shownShare = share;
      if (MediaQuery.disableAnimationsOf(context)) {
        _progress.value = share;
      } else {
        _progress.animateTo(share);
      }
    }
    // Announce crossing into warning or danger, not every change in between.
    final level = _level;
    if (level != _lastLevel) {
      final rising = level.index > _lastLevel.index;
      _lastLevel = level;
      _announcement = rising
          ? _translator('warningReached', {'percent': _percent})
          : '';
    }
  }

  @override
  void dispose() {
    _morph.dispose();
    _progress.dispose();
    _pillFocus.dispose();
    _headerFocus.dispose();
    _panelFocus.dispose();
    super.dispose();
  }

  BeuiTranslator get _translator => BeuiTranslator.of(
    context,
    'contextMeter',
    beuiContextMeterMessages,
    widget.labels,
  );

  void _setOpen(bool next, {required bool instant}) {
    if (next == _open) return;
    final jump = instant || MediaQuery.disableAnimationsOf(context);
    final hadFocus = _panelFocus.hasFocus;
    setState(() {
      _open = next;
      _instant = instant;
      if (next && !_panelShown) {
        _opening++;
        _openedAt = clock.now();
      }
      if (next) _panelShown = true;
      if (!next && jump) _panelShown = false;
    });
    if (jump) {
      // The overlay appears a frame after it is asked for. The pill waits for
      // it, so there is no frame with neither.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _morph.value = _open ? 1 : 0;
      });
    } else {
      _morph.motion = next ? _morphOpen : _morphClose;
      _morph.animateTo(next ? 1 : 0).whenCompleteOrCancel(() {
        // Folded into the pill: swap in the real one, which looks the same.
        if (mounted && !_open && !_morph.isAnimating && _panelShown) {
          setState(() => _panelShown = false);
          _morph.value = 0;
        }
      });
    }
    if (next && instant) {
      _afterFrames(2, () {
        if (_open) _headerFocus.requestFocus();
      });
    } else if (!next && hadFocus) {
      _afterFrames(1, () {
        if (!_open) _pillFocus.requestFocus();
      });
    }
  }

  /// The pill's size, read while painting.
  Size _pillSize() {
    final box = _pillKey.currentContext?.findRenderObject();
    return box is RenderBox && box.hasSize ? box.size : Size.zero;
  }

  void _afterFrames(int frames, VoidCallback run) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (frames <= 1) return run();
      _afterFrames(frames - 1, run);
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  Color _levelColor(BeuiColors colors) => switch (_level) {
    _Level.normal => colors.primary,
    _Level.warning => colors.warning,
    _Level.danger => colors.destructive,
  };

  /// The ring and percent, shared by the pill and the panel's header.
  Widget _readout(BeuiColors colors, bool reduce) {
    const style = TextStyle(
      fontSize: 12,
      height: 16 / 12,
      fontWeight: FontWeight.w500,
      fontFeatures: [ui.FontFeature.tabularFigures()],
    );
    return DefaultTextStyle.merge(
      style: style.copyWith(color: colors.foreground),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TweenAnimationBuilder<Color?>(
            tween: ColorTween(end: _levelColor(colors)),
            duration: const Duration(milliseconds: 200),
            curve: _colorEase,
            builder: (context, color, _) => CustomPaint(
              size: const Size.square(_ring),
              painter: _RingPainter(_progress, color!),
            ),
          ),
          const SizedBox(width: 6),
          // Fixed width so 9% and 100% take the same room and nothing shifts.
          _FourDigits(child: Text('$_percent%', maxLines: 1, softWrap: false)),
        ],
      ),
    );
  }

  Widget _pill(BeuiColors colors, bool reduce, BeuiTranslator t) {
    final format = widget.formatTokens ?? _compactTokens;
    return ExcludeFocus(
      excluding: _open,
      child: ExcludeSemantics(
        excluding: _open,
        child: AnimatedBuilder(
          animation: _morph,
          // Taps still reach the pill while the panel folds back over it.
          builder: (context, child) => Opacity(
            opacity: _morph.value == 0 ? 1 : 0,
            alwaysIncludeSemantics: true,
            child: child,
          ),
          child: BeuiPressTarget(
            label: t('trigger', {
              'percent': _percent,
              'used': format(_used),
              'limit': format(widget.limit),
            }),
            expanded: false,
            focusNode: _pillFocus,
            ringRadius: _radius,
            onActivate: (keyboard) => _setOpen(true, instant: keyboard),
            builder: (context, state) => AnimatedContainer(
              key: _pillKey,
              duration: const Duration(milliseconds: 150),
              curve: _colorEase,
              constraints: const BoxConstraints(minHeight: _rowHeight),
              // 1px of border, then the source's pl-2 and pr-3.
              padding: const EdgeInsets.only(left: 9, right: 13),
              decoration: BoxDecoration(
                color: state.hovered
                    ? colors.muted.withValues(alpha: colors.muted.a * 0.6)
                    : colors.background,
                borderRadius: BorderRadius.circular(_radius),
              ),
              foregroundDecoration: BoxDecoration(
                border: Border.all(color: colors.border),
                borderRadius: BorderRadius.circular(_radius),
              ),
              child: _readout(colors, reduce),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(BeuiColors colors, bool reduce, BeuiTranslator t) {
    final end = widget.align == BeuiContextMeterAlign.end;
    // Points the way the panel folds back: down toward a pill below it.
    final chevron = Icon(
      widget.side == BeuiContextMeterSide.top
          ? LucideIcons.chevron_down
          : LucideIcons.chevron_up,
      size: 16,
      color: colors.mutedForeground,
    );
    final readout = _readout(colors, reduce);
    return BeuiPressTarget(
      label: t('collapse'),
      expanded: true,
      focusNode: _headerFocus,
      onActivate: (keyboard) => _setOpen(false, instant: keyboard),
      builder: (context, state) => Container(
        constraints: const BoxConstraints(minHeight: _rowHeight),
        padding: const EdgeInsets.only(left: 8, right: 12),
        color: state.focusVisible
            ? colors.muted.withValues(alpha: colors.muted.a * 0.6)
            : null,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: end ? [chevron, readout] : [readout, chevron],
        ),
      ),
    );
  }

  Widget _body(BeuiColors colors, bool reduce, BeuiTranslator t) {
    final format = widget.formatTokens ?? _compactTokens;
    final still = reduce || _instant;
    final level = _level;
    final levelColor = _levelColor(colors);
    final muted = TextStyle(color: colors.mutedForeground);
    final used = _used;
    final limit = widget.limit;
    final usedStyle = TextStyle(
      fontSize: 20,
      height: 28 / 20,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.5,
      color: colors.foreground,
    );

    // Only the rows there at the start stagger. One that arrives later, such as
    // the warning, comes in at once.
    final opened = _openedAt;
    final entering =
        opened != null &&
        clock.now().difference(opened) < const Duration(milliseconds: 100);
    var slot = 0;
    Widget item(String key, Widget child) => _Item(
      key: ValueKey(key),
      delay: entering
          ? _seconds(_itemDelay + _itemStagger * slot++)
          : Duration.zero,
      still: still,
      child: child,
    );

    Widget row(Widget dot, String label, int tokens, int percent) => Row(
      children: [
        dot,
        const SizedBox(width: 8),
        Expanded(
          child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        const SizedBox(width: 8),
        Text(format(tokens), style: muted),
        const SizedBox(width: 8),
        _FourDigits(
          child: Text('$percent%', style: muted, maxLines: 1, softWrap: false),
        ),
      ],
    );

    var running = 0;
    final ends = <double>[];
    for (final segment in widget.segments) {
      running += math.max(0, segment.tokens);
      ends.add(limit > 0 ? math.min(1, running / limit) : 0);
    }
    Color shade(int index) => colors.primary.withValues(
      alpha: colors.primary.a * const [1, 0.65, 0.4, 0.25][math.min(index, 3)],
    );

    final compactLabel = t(widget.compacting ? 'compacting' : 'compact');
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          item(
            'total',
            Row(
              children: [
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      if (still)
                        Text(format(used), style: usedStyle, maxLines: 1)
                      else
                        BeuiAnimatedNumber(
                          value: used,
                          format: (value) => format(value.round()),
                          duration: const Duration(milliseconds: 600),
                          startOnView: false,
                          style: usedStyle,
                        ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          t('tokens', {'limit': format(limit)}),
                          style: muted,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                if (widget.onCompact != null) ...[
                  const SizedBox(width: 8),
                  BeuiTooltip(
                    content: Text(compactLabel),
                    child: BeuiPressTarget(
                      label: compactLabel,
                      available: !widget.compacting,
                      ringRadius: 14,
                      onActivate: (_) => widget.onCompact?.call(),
                      builder: (context, state) => AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        curve: _colorEase,
                        width: 28,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: state.hovered
                              ? colors.muted
                              : colors.muted.withValues(alpha: 0),
                        ),
                        child: _compactIcon(
                          state.hovered
                              ? colors.foreground
                              : level == _Level.normal
                              ? colors.mutedForeground
                              : levelColor,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          item(
            'bar',
            ExcludeSemantics(
              child: _MeterBar(
                ids: [for (final segment in widget.segments) segment.id],
                ends: ends,
                shade: shade,
                track: colors.muted,
                gap: colors.background,
                springIn: !still,
                reduce: reduce,
              ),
            ),
          ),
          const SizedBox(height: 12),
          for (final (index, segment) in widget.segments.indexed) ...[
            MergeSemantics(
              key: ValueKey('segment-${segment.id}'),
              child: item(
                segment.id,
                row(
                  _Dot(color: shade(index)),
                  segment.label,
                  math.max(0, segment.tokens),
                  limit > 0
                      ? (math.max(0, segment.tokens) / limit * 100).round()
                      : 0,
                ),
              ),
            ),
            const SizedBox(height: 6),
          ],
          MergeSemantics(
            child: item(
              'free',
              DefaultTextStyle.merge(
                style: muted,
                child: row(
                  _Dot(border: colors.border),
                  t('free'),
                  math.max(0, limit - used),
                  100 - _percent,
                ),
              ),
            ),
          ),
          if (level != _Level.normal)
            Padding(
              key: const ValueKey('notice'),
              padding: const EdgeInsets.only(top: 12),
              child: item(
                'notice',
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Icon(
                        LucideIcons.triangle_alert,
                        size: 14,
                        color: levelColor,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        t(level == _Level.danger ? 'danger' : 'warning'),
                        style: TextStyle(color: levelColor),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _compactIcon(Color color) => widget.compacting
      ? BeuiSpinner(size: 14, color: color)
      : Icon(LucideIcons.shrink, size: 16, color: color);

  Widget _panel(BuildContext context, LayerLink link) {
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final t = _translator;
    final top = widget.side == BeuiContextMeterSide.top;
    final end = widget.align == BeuiContextMeterAlign.end;
    // Both surfaces sit on the same corner, so the panel grows away from it.
    final corner = Alignment(end ? 1 : -1, top ? 1 : -1);
    final width = math.min(_panelWidth, MediaQuery.sizeOf(context).width - 32);

    final content = ExcludeFocus(
      excluding: !_open,
      child: ExcludeSemantics(
        excluding: !_open,
        child: FocusTraversalGroup(
          policy: OrderedTraversalPolicy(),
          child: Padding(
            padding: const EdgeInsets.all(1),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              verticalDirection: top
                  ? VerticalDirection.up
                  : VerticalDirection.down,
              children: [
                FocusTraversalOrder(
                  order: const NumericFocusOrder(0),
                  child: _header(colors, reduce, t),
                ),
                FocusTraversalOrder(
                  order: const NumericFocusOrder(1),
                  // Fades out fast as the panel folds, so the fold reads clean.
                  child: SingleMotionBuilder(
                    value: _open ? 1.0 : 0.0,
                    motion: _contentOut,
                    builder: (context, opacity, child) =>
                        Opacity(opacity: opacity.clamp(0.0, 1.0), child: child),
                    child: KeyedSubtree(
                      key: ValueKey(_opening),
                      child: _body(colors, reduce, t),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return Positioned(
      left: 0,
      top: 0,
      width: width,
      child: CompositedTransformFollower(
        link: link,
        showWhenUnlinked: false,
        targetAnchor: corner,
        followerAnchor: corner,
        child: TapRegion(
          groupId: _tapGroup,
          child: Focus(
            focusNode: _panelFocus,
            canRequestFocus: false,
            skipTraversal: true,
            child: AnimatedBuilder(
              animation: _morph,
              builder: (context, child) {
                final shape = _Surface(_morph.value, _pillSize, corner);
                return CustomPaint(
                  painter: _SurfacePainter(
                    shape,
                    fill: colors.background,
                    border: colors.border,
                  ),
                  child: ClipRRect(
                    clipper: _SurfaceClipper(shape),
                    child: child,
                  ),
                );
              },
              child: DefaultTextStyle.merge(
                style: TextStyle(
                  fontSize: 12,
                  height: 16 / 12,
                  color: colors.foreground,
                  fontFeatures: const [ui.FontFeature.tabularFigures()],
                ),
                child: content,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    return BeuiOverlay(
      open: _open,
      barrier: false,
      trapFocus: false,
      // Outlasts the fold; the panel is taken out when the fold itself ends.
      exitDuration: const Duration(seconds: 1),
      onDismiss: () => _setOpen(false, instant: true),
      overlayBuilder: (context, animation, link) =>
          _panelShown ? _panel(context, link) : const SizedBox.shrink(),
      child: TapRegion(
        groupId: _tapGroup,
        onTapOutside: (_) => _setOpen(false, instant: false),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            _pill(colors, reduce, _translator),
            Positioned(left: 0, top: 0, child: BeuiAnnouncer(_announcement)),
          ],
        ),
      ),
    );
  }
}

/// The room four digits take, as the source's `w-[4ch]`, with [child] against
/// the right edge.
class _FourDigits extends StatelessWidget {
  const _FourDigits({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.centerRight,
    children: [
      const ExcludeSemantics(
        child: Opacity(
          opacity: 0,
          child: Text('0000', maxLines: 1, softWrap: false),
        ),
      ),
      child,
    ],
  );
}

class _Dot extends StatelessWidget {
  const _Dot({this.color, this.border});

  final Color? color;
  final Color? border;

  @override
  Widget build(BuildContext context) => Container(
    width: 8,
    height: 8,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: color,
      border: border == null ? null : Border.all(color: border!),
    ),
  );
}

/// One row of the panel, rising 4px out of a 2px blur as it fades in.
class _Item extends StatelessWidget {
  const _Item({
    required this.delay,
    required this.still,
    required this.child,
    super.key,
  });

  final Duration delay;
  final bool still;
  final Widget child;

  @override
  Widget build(BuildContext context) => MicroTween(
    from: 0,
    target: 1,
    animateOnMount: true,
    reduce: still,
    delay: delay,
    motion: _itemIn,
    builder: (context, p) {
      final sigma = beuiBlurSigma(2 * (1 - p).clamp(0.0, 1.0));
      return Transform.translate(
        offset: Offset(0, 4 * (1 - p)),
        child: ImageFiltered(
          enabled: sigma > 0.01,
          imageFilter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
          child: Opacity(
            opacity: p.clamp(0.0, 1.0),
            alwaysIncludeSemantics: true,
            child: child,
          ),
        ),
      );
    },
  );
}

/// Each segment is a full-width layer drawn to where it ends, earlier ones on
/// top, with a gap riding on each end. The segments spring out from zero one
/// after another once per open; later changes spring with no delay.
class _MeterBar extends StatefulWidget {
  const _MeterBar({
    required this.ids,
    required this.ends,
    required this.shade,
    required this.track,
    required this.gap,
    required this.springIn,
    required this.reduce,
  });

  final List<String> ids;
  final List<double> ends;
  final Color Function(int index) shade;
  final Color track;
  final Color gap;
  final bool springIn;
  final bool reduce;

  @override
  State<_MeterBar> createState() => _MeterBarState();
}

class _MeterBarState extends State<_MeterBar> {
  late final bool _springIn = widget.springIn;
  late bool _entered = !_springIn;

  Widget _layer(int index, {required bool gap}) => Positioned.fill(
    key: ValueKey('${gap ? 'gap' : 'fill'}-${widget.ids[index]}'),
    child: MicroTween(
      from: 0,
      target: widget.ends[index],
      animateOnMount: _springIn,
      reduce: widget.reduce,
      motion: _fill,
      delay: _entered
          ? Duration.zero
          : _seconds(_barDelay + index * _barStagger),
      onSettled: !gap && !_entered && index == widget.ids.length - 1
          ? () => setState(() => _entered = true)
          : null,
      builder: (context, value) => CustomPaint(
        painter: _LayerPainter(
          value,
          gap ? widget.gap : widget.shade(index),
          gap: gap,
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(4),
    child: Container(
      height: 8,
      color: widget.track,
      child: Stack(
        children: [
          for (var i = widget.ids.length - 1; i >= 0; i--)
            _layer(i, gap: false),
          for (var i = 0; i < widget.ids.length; i++) _layer(i, gap: true),
        ],
      ),
    ),
  );
}

class _LayerPainter extends CustomPainter {
  const _LayerPainter(this.value, this.color, {required this.gap});

  final double value;
  final Color color;
  final bool gap;

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width * value;
    canvas.drawRect(
      gap
          ? Rect.fromLTRB(x - 1, 0, x + 1, size.height)
          : Rect.fromLTRB(0, 0, math.max(0, x), size.height),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_LayerPainter old) =>
      old.value != value || old.color != color || old.gap != gap;
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.progress, this.color) : super(repaint: progress);

  final Animation<double> progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    const radius = (_ring - _stroke) / 2;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(
      center,
      radius,
      paint..color = color.withValues(alpha: color.a * 0.2),
    );
    // A round cap draws a dot at 0, so the arc hides until there is something.
    final value = progress.value.clamp(0.0, 1.0);
    if (value <= 0.001) return;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      value * 2 * math.pi,
      false,
      paint..color = color,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.color != color || old.progress != progress;
}

/// The one surface that is the pill at 0 and the panel at 1. A bounce takes it
/// a little past either end.
@immutable
class _Surface {
  const _Surface(this.t, this.pill, this.corner);

  final double t;
  final Size Function() pill;
  final Alignment corner;

  RRect outline(Size panel) {
    final from = pill();
    final size = Size(
      math.max(0, ui.lerpDouble(from.width, panel.width, t)!),
      math.max(0, ui.lerpDouble(from.height, panel.height, t)!),
    );
    return RRect.fromRectAndRadius(
      Offset(
            corner.x < 0 ? 0 : panel.width - size.width,
            corner.y < 0 ? 0 : panel.height - size.height,
          ) &
          size,
      const Radius.circular(_radius),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is _Surface &&
      other.t == t &&
      other.pill == pill &&
      other.corner == corner;

  @override
  int get hashCode => Object.hash(t, pill, corner);
}

class _SurfacePainter extends CustomPainter {
  const _SurfacePainter(this.shape, {required this.fill, required this.border});

  final _Surface shape;
  final Color fill;
  final Color border;

  @override
  void paint(Canvas canvas, Size size) {
    final outline = shape.outline(size);
    canvas.drawRRect(outline, Paint()..color = fill);
    canvas.drawDRRect(outline, outline.deflate(1), Paint()..color = border);
  }

  @override
  bool shouldRepaint(_SurfacePainter old) =>
      old.shape != shape || old.fill != fill || old.border != border;
}

class _SurfaceClipper extends CustomClipper<RRect> {
  const _SurfaceClipper(this.shape);

  final _Surface shape;

  @override
  RRect getClip(Size size) => shape.outline(size).deflate(1);

  @override
  bool shouldReclip(_SurfaceClipper old) => old.shape != shape;
}
