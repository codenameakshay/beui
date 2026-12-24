import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../locale/beui_locale.dart';
import '../theme/beui_colors.dart';
import '../tokens/motion.dart';
import '_engine.dart';
import '_input_modality.dart';
import '_svg_path.dart';
import 'micro/_micro_button.dart';
import 'action_swap.dart';
import 'tooltip.dart';

/// English defaults for [BeuiPredictionMarketCard]. Pass
/// [BeuiPredictionMarketCard.labels] to override one, or a
/// [BeuiLocaleProvider] to translate the whole app.
///
/// `{outcome}`, `{volume}`, `{title}` and `{percent}` fill the placeholders.
const Map<String, String> beuiPredictionMarketCardMessages = {
  'payoutHint':
      'Potential payout per \$1 if this outcome wins, including your stake. Before fees; based on the displayed price.',
  'payoutFor': 'Potential payout for {outcome}',
  'volume': '{volume} vol.',
  'bookmark': 'Bookmark {title}',
  'trade': 'Trade {outcome} at {percent}%',
  'percent': '{percent}%',
  'yes': 'Yes',
  'no': 'No',
};

/// One possible outcome in a [BeuiPredictionMarketCard].
@immutable
class BeuiPredictionMarketCardOutcome {
  /// Creates an outcome with a probability in the inclusive range 0..1.
  const BeuiPredictionMarketCardOutcome({
    required this.id,
    required this.label,
    required this.probability,
    this.icon,
    this.color,
  });

  /// Stable identifier returned in [BeuiPredictionMarketCardSelection].
  final String id;

  /// Human-readable outcome label.
  final String label;

  /// Outcome probability, clamped to 0..1 when rendered.
  final double probability;

  /// Optional outcome artwork.
  final Widget? icon;

  /// Optional accent color for the probability indicator.
  final Color? color;
}

/// The side selected from an outcome row.
enum BeuiPredictionMarketCardSide { yes, no }

/// The outcome and side chosen from a market card.
@immutable
class BeuiPredictionMarketCardSelection {
  /// Creates a selection.
  const BeuiPredictionMarketCardSelection({
    required this.outcomeId,
    required this.side,
  });

  /// The selected outcome ID.
  final String outcomeId;

  /// Whether the user chose Yes or No.
  final BeuiPredictionMarketCardSide side;
}

/// Compact market listing with outcomes, trade odds, volume and bookmarking.
class BeuiPredictionMarketCard extends StatefulWidget {
  /// Creates a prediction market card.
  const BeuiPredictionMarketCard({
    required this.title,
    required this.volume,
    required this.outcomes,
    this.icon,
    this.category,
    this.volumeHistory,
    this.status,
    this.live = false,
    this.onOutcomeClick,
    this.bookmarked,
    this.defaultBookmarked = false,
    this.onBookmarkChange,
    this.labels,
    super.key,
  });

  /// Market headline.
  final String title;

  /// Optional leading market artwork.
  final Widget? icon;

  /// Optional category displayed with the status.
  final String? category;

  /// Display-formatted market volume.
  final String volume;

  /// Optional chronological samples for the footer sparkline.
  final List<double>? volumeHistory;

  /// Scheduled time or current live status.
  final String? status;

  /// Whether [status] is currently live.
  final bool live;

  /// Available market outcomes.
  final List<BeuiPredictionMarketCardOutcome> outcomes;

  /// Called when an outcome CTA is selected.
  ///
  /// The side is the button's own label: yes on the 1st, 3rd, ... outcome and no
  /// on the others.
  final ValueChanged<BeuiPredictionMarketCardSelection>? onOutcomeClick;

  /// Controlled bookmark state. When null, state is managed internally.
  final bool? bookmarked;

  /// Initial bookmark state in uncontrolled mode.
  final bool defaultBookmarked;

  /// Called when the bookmark is toggled.
  final ValueChanged<bool>? onBookmarkChange;

  /// Overrides for any built-in string, over [BeuiLocaleProvider] and the
  /// English defaults in [beuiPredictionMarketCardMessages].
  final Map<String, String>? labels;

  @override
  State<BeuiPredictionMarketCard> createState() =>
      _BeuiPredictionMarketCardState();
}

class _BeuiPredictionMarketCardState extends State<BeuiPredictionMarketCard> {
  late bool _internalBookmark = widget.defaultBookmarked;

  bool get _bookmarked => widget.bookmarked ?? _internalBookmark;

  void _toggleBookmark() {
    final next = !_bookmarked;
    if (widget.bookmarked == null) setState(() => _internalBookmark = next);
    widget.onBookmarkChange?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final t = BeuiTranslator.of(
      context,
      'predictionMarketCard',
      beuiPredictionMarketCardMessages,
      widget.labels,
    );
    return Semantics(
      container: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.card,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    if (widget.icon != null) ...[
                      Container(
                        width: 48,
                        height: 48,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: colors.background,
                          shape: BoxShape.circle,
                          border: Border.all(color: colors.border),
                        ),
                        alignment: Alignment.center,
                        child: widget.icon,
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              widget.title,
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(
                                    color: colors.foreground,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w500,
                                    letterSpacing: -0.4,
                                    height: 1.375,
                                  ),
                            ),
                          ),
                          if (widget.status != null || widget.category != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 6,
                                children: [
                                  if (widget.status != null)
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (widget.live) ...[
                                          Container(
                                            width: 6,
                                            height: 6,
                                            decoration: BoxDecoration(
                                              color: colors.destructive,
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                        ],
                                        Text(
                                          widget.status!,
                                          style: TextStyle(
                                            color: widget.live
                                                ? colors.destructive
                                                : colors.mutedForeground,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                  if (widget.status != null &&
                                      widget.category != null)
                                    Text(
                                      '·',
                                      style: TextStyle(
                                        color: colors.mutedForeground,
                                        fontSize: 12,
                                      ),
                                    ),
                                  if (widget.category != null)
                                    Text(
                                      widget.category!,
                                      style: TextStyle(
                                        color: colors.mutedForeground,
                                        fontSize: 12,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: colors.background,
                  borderRadius: BorderRadius.circular(16), // rounded-2xl
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < widget.outcomes.length; i++) ...[
                      if (i > 0) const SizedBox(height: 12),
                      _OutcomeRow(
                        outcome: widget.outcomes[i],
                        index: i,
                        colors: colors,
                        t: t,
                        onSelected: (side) => widget.onOutcomeClick?.call(
                          BeuiPredictionMarketCardSelection(
                            outcomeId: widget.outcomes[i].id,
                            side: side,
                          ),
                        ),
                      ),
                    ],
                    if (widget.volumeHistory != null &&
                        widget.volumeHistory!.length > 1) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          SizedBox(
                            width: 48,
                            height: 22,
                            child: CustomPaint(
                              painter: _SparklinePainter(
                                widget.volumeHistory!,
                                Theme.of(context).brightness == Brightness.dark
                                    ? const Color(0xff34d399)
                                    : const Color(0xff10b981),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            t('volume', {'volume': widget.volume}),
                            style: TextStyle(
                              color: colors.mutedForeground,
                              fontSize: 12,
                            ),
                          ),
                          const Spacer(),
                          _BookmarkButton(
                            title: widget.title,
                            saved: _bookmarked,
                            colors: colors,
                            t: t,
                            onPressed: _toggleBookmark,
                          ),
                        ],
                      ),
                    ] else ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Text(
                            t('volume', {'volume': widget.volume}),
                            style: TextStyle(
                              color: colors.mutedForeground,
                              fontSize: 12,
                            ),
                          ),
                          const Spacer(),
                          _BookmarkButton(
                            title: widget.title,
                            saved: _bookmarked,
                            colors: colors,
                            t: t,
                            onPressed: _toggleBookmark,
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OutcomeRow extends StatelessWidget {
  const _OutcomeRow({
    required this.outcome,
    required this.index,
    required this.colors,
    required this.t,
    required this.onSelected,
  });

  final BeuiPredictionMarketCardOutcome outcome;
  final int index;
  final BeuiColors colors;
  final BeuiTranslator t;
  final ValueChanged<BeuiPredictionMarketCardSide> onSelected;

  @override
  Widget build(BuildContext context) {
    final probability = outcome.probability.isFinite
        ? outcome.probability.clamp(0.0, 1.0)
        : 0.0;
    // The side follows the row: the 1st, 3rd, ... outcome is Yes, the rest No.
    final side = index.isEven
        ? BeuiPredictionMarketCardSide.yes
        : BeuiPredictionMarketCardSide.no;
    final yes = side == BeuiPredictionMarketCardSide.yes;
    // An en dash where there is no payout (source "–").
    final payout = probability <= 0
        ? '\u2013'
        : '${(1 / probability).toStringAsFixed(1)}×';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40),
          child: Row(
            children: [
              if (outcome.icon != null) ...[
                ClipOval(
                  child: SizedBox(
                    width: 32,
                    height: 32,
                    child: ColoredBox(color: colors.muted, child: outcome.icon),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  outcome.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.foreground,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              // The payout target is 8px wider than its text on each side
              // (source `-mx-2 px-2`): its box starts where the label ends and
              // ends where the odds button starts, so there is no gap here.
              BeuiTooltip(
                content: SizedBox(
                  width: 176,
                  child: Text(t('payoutHint'), textAlign: TextAlign.center),
                ),
                child: Semantics(
                  label: t('payoutFor', {'outcome': outcome.label}),
                  child: TextButton(
                    onPressed: () {},
                    style: TextButton.styleFrom(
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 8,
                      ),
                      shape: const StadiumBorder(),
                      foregroundColor: colors.mutedForeground,
                    ),
                    child: Text(
                      payout,
                      style: const TextStyle(
                        fontSize: 14,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),
              _OddsButton(
                outcomeLabel: outcome.label,
                percent: (probability * 100).round(),
                side: side,
                accent: yes ? _yesFill : _noFill,
                labelColor: yes ? _yesLabel : _noLabel,
                t: t,
                onPressed: () => onSelected(side),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        SingleMotionBuilder(
          value: probability,
          motion: const CurvedMotion(Duration(milliseconds: 250), beuiEaseOut),
          builder: (context, value, _) => SizedBox(
            width: 96,
            height: 2,
            child: FractionallySizedBox(
              widthFactor: MediaQuery.disableAnimationsOf(context)
                  ? probability
                  : value.clamp(0.0, 1.0),
              alignment: Alignment.centerLeft,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color:
                      outcome.color ??
                      const Color(0xff34d399).withValues(
                        alpha: Theme.of(context).brightness == Brightness.dark
                            ? .4
                            : .7,
                      ),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

const _yesFill = Color(0xFF10B981);
const _noFill = Color(0xFFF43F5E);
const _yesLabel = Color(0xFF34D399);
const _noLabel = Color(0xFFFB7185);

class _OddsButton extends StatefulWidget {
  const _OddsButton({
    required this.outcomeLabel,
    required this.percent,
    required this.side,
    required this.accent,
    required this.labelColor,
    required this.t,
    required this.onPressed,
  });

  final String outcomeLabel;
  final int percent;
  final BeuiPredictionMarketCardSide side;
  final Color accent;
  final Color labelColor;
  final BeuiTranslator t;
  final VoidCallback onPressed;

  @override
  State<_OddsButton> createState() => _OddsButtonState();
}

class _OddsButtonState extends State<_OddsButton> {
  final _focusNode = FocusNode();
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    BeuiInputModality.attach();
    BeuiInputModality.keyboard.addListener(_onModality);
  }

  @override
  void dispose() {
    BeuiInputModality.keyboard.removeListener(_onModality);
    BeuiInputModality.detach();
    _focusNode.dispose();
    super.dispose();
  }

  void _onModality() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final motion = motionFor(context, beuiSpringPress, isMovement: true);
    final active = _hovered || _focused;
    // Focus-visible: a keyboard focus shows the ring, a pointer focus does not.
    final focusVisible = _focused && BeuiInputModality.keyboard.value;
    final yes = widget.side == BeuiPredictionMarketCardSide.yes;
    final action = yes ? widget.t('yes') : widget.t('no');
    final percent = widget.t('percent', {'percent': widget.percent});
    final targetScale = _pressed && !reduce ? .96 : 1.0;
    final face = Semantics(
      button: true,
      excludeSemantics: true,
      label: widget.t('trade', {
        'outcome': widget.outcomeLabel,
        'percent': widget.percent,
      }),
      child: CustomPaint(
        painter: _LipPainter(widget.accent.withValues(alpha: .2)),
        child: Container(
          constraints: const BoxConstraints(minWidth: 64),
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: widget.accent.withValues(alpha: active ? 0.15 : 0.1),
            borderRadius: BorderRadius.circular(20), // rounded-full
            border: Border.all(color: widget.accent.withValues(alpha: .25)),
          ),
          child: BeuiActionSwapText(
            value: active ? action : percent,
            text: active ? action : percent,
            variant: BeuiActionSwapVariant.roll,
            style: TextStyle(
              color: Theme.of(context).brightness == Brightness.dark
                  ? widget.labelColor
                  : yes
                  ? const Color(0xff047857)
                  : const Color(0xffbe123c),
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    );
    final scaled = motion is NoMotion
        ? face
        : MotionBuilder<Size>(
            value: Size(targetScale, targetScale),
            from: const Size(1, 1),
            converter: const SizeMotionConverter(),
            motion: motion,
            builder: (context, scale, child) =>
                Transform.scale(scale: scale.width, child: child),
            child: face,
          );
    // Hover is a mouse MouseRegion, so a touch never leaves it stuck on.
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Material(
        type: MaterialType.transparency,
        child: FocusableActionDetector(
          focusNode: _focusNode,
          onFocusChange: (focused) {
            if (_focused != focused) setState(() => _focused = focused);
          },
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                widget.onPressed();
                return null;
              },
            ),
          },
          child: InkWell(
            onTapDown: (_) => setState(() => _pressed = true),
            onTapCancel: () => setState(() => _pressed = false),
            onTapUp: (_) => setState(() => _pressed = false),
            onTap: () {
              _focusNode.requestFocus();
              widget.onPressed();
            },
            canRequestFocus: false,
            overlayColor: const WidgetStatePropertyAll(Colors.transparent),
            child: CustomPaint(
              foregroundPainter: focusVisible
                  ? _RingPainter(BeuiColors.resolve(context).ring)
                  : null,
              child: scaled,
            ),
          ),
        ),
      ),
    );
  }
}

/// The source focus outline: a 2px ring, [spread] px outside the box, following
/// the box's own rounding (a pill for the odds, a circle for the bookmark).
class _RingPainter extends CustomPainter {
  const _RingPainter(this.color, {this.spread = 3});

  final Color color;
  final double spread;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).inflate(spread);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(rect.shortestSide / 2)),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      color != oldDelegate.color || spread != oldDelegate.spread;
}

/// Lucide `bookmark`, exact.
final Path _bookmark = beuiSvgPath(
  'M17 3a2 2 0 0 1 2 2v15a1 1 0 0 1-1.496.868l-4.512-2.578a2 2 0 0 0-1.984 0'
  'l-4.512 2.578A1 1 0 0 1 5 20V5a2 2 0 0 1 2-2z',
);

class _BookmarkButton extends StatefulWidget {
  const _BookmarkButton({
    required this.title,
    required this.saved,
    required this.colors,
    required this.t,
    required this.onPressed,
  });

  final String title;
  final bool saved;
  final BeuiColors colors;
  final BeuiTranslator t;
  final VoidCallback onPressed;

  @override
  State<_BookmarkButton> createState() => _BookmarkButtonState();
}

class _BookmarkButtonState extends State<_BookmarkButton> {
  final _focusNode = FocusNode();
  bool _pressed = false;
  bool _hovered = false;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    BeuiInputModality.attach();
    BeuiInputModality.keyboard.addListener(_onModality);
  }

  @override
  void dispose() {
    BeuiInputModality.keyboard.removeListener(_onModality);
    BeuiInputModality.detach();
    _focusNode.dispose();
    super.dispose();
  }

  void _onModality() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final scale = _pressed && !reduce ? .85 : 1.0;
    final motion = motionFor(context, beuiSpringPress, isMovement: true);
    final focusVisible = _focused && BeuiInputModality.keyboard.value;
    final face = Semantics(
      button: true,
      enabled: true,
      toggled: widget.saved,
      excludeSemantics: true,
      label: widget.t('bookmark', {'title': widget.title}),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150), // transition-colors
        width: 36, // size-9
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: _hovered ? widget.colors.muted : Colors.transparent,
        ),
        // Drawn from its path: the icon font has no fill axis, so an
        // `Icon(fill: 1)` looks no different. Saving gives it a small swell.
        child: MicroTween(
          target: widget.saved ? 1 : 0,
          motion: const CurvedMotion(
            Duration(milliseconds: 220),
            Curves.linear,
          ),
          reduce: reduce,
          builder: (context, p) => Transform.scale(
            scale: widget.saved
                ? microKeyframe(
                    p,
                    const [1, 1.2, 1],
                    curves: const [beuiEaseOut],
                  )
                : 1,
            child: MicroGlyph(
              paths: [_bookmark],
              fillColor: widget.saved ? widget.colors.foreground : null,
              strokeColor: widget.colors.foreground,
            ),
          ),
        ),
      ),
    );
    final scaled = motion is NoMotion
        ? face
        : MotionBuilder<Size>(
            value: Size(scale, scale),
            from: const Size(1, 1),
            converter: const SizeMotionConverter(),
            motion: motion,
            builder: (context, value, child) =>
                Transform.scale(scale: value.width, child: child),
            child: face,
          );
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          focusNode: _focusNode,
          onFocusChange: (focused) {
            if (_focused != focused) setState(() => _focused = focused);
          },
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.onPressed,
          canRequestFocus: true,
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          child: CustomPaint(
            foregroundPainter: focusVisible
                ? _RingPainter(widget.colors.ring, spread: 1)
                : null,
            child: scaled,
          ),
        ),
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  const _SparklinePainter(this.samples, this.color);

  final List<double> samples;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final values = samples.where((sample) => sample.isFinite).toList();
    if (values.length < 2) return;
    final low = values.reduce(math.min);
    final range = values.reduce(math.max) - low;
    final points = <Offset>[
      for (var i = 0; i < values.length; i++)
        Offset(
          1 + i / (values.length - 1) * (size.width - 2),
          size.height -
              2 -
              (range == 0 ? .5 : (values[i] - low) / range) * (size.height - 5),
        ),
    ];
    final line = Paint()
      ..color = color
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      path.lineTo(point.dx, point.dy);
    }
    final fill = Path()
      ..moveTo(points.first.dx, size.height)
      ..lineTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      fill.lineTo(point.dx, point.dy);
    }
    fill
      ..lineTo(points.last.dx, size.height)
      ..close();
    canvas.drawPath(fill, Paint()..color = color.withValues(alpha: 0.22));
    canvas.drawPath(path, line);
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) =>
      oldDelegate.samples != samples || oldDelegate.color != color;
}

/// The button's 3px lip (`shadow-[0_3px_0]`), only where it shows below the
/// button: CSS keeps a shadow out from under a see-through box, Flutter does
/// not.
class _LipPainter extends CustomPainter {
  const _LipPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final face = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(20),
    );
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRRect(face.shift(const Offset(0, 3))),
        Path()..addRRect(face),
      ),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_LipPainter oldDelegate) => oldDelegate.color != color;
}
