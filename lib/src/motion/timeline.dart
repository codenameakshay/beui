import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../locale/beui_locale.dart';
import '../theme/beui_colors.dart';
import '_engine.dart';
import '_focus_ring.dart';
import '_input_modality.dart';

// The source's flick glide is deliberately softer than the shared layout
// token, preserving a little of the pointer velocity as the track settles.
const _timelineGlideSpring = SpringMotion(
  SpringDescription(mass: 1, stiffness: 120, damping: 24),
);

// Projected events per unit of release velocity (events/s), capped.
const double _flickMomentum = 0.3;
const double _maxFlickEvents = 4;

// Past either end the track follows the pointer at this fraction.
const double _rubberBand = 0.3;

// The wheel has no release, so the track settles this long after the last tick.
const Duration _wheelSettle = Duration(milliseconds: 140);

/// English defaults for [BeuiTimeline]. Override one string per instance with
/// `labels`, or app-wide with [BeuiLocaleProvider].
const Map<String, String> beuiTimelineMessages = {
  'label': 'Timeline',
  'hint': 'Use the left and right arrow keys to move between events.',
};

// Clear at both ends, solid from 6% in.
const _edgeFade = [
  Color(0x00000000),
  Color(0xFF000000),
  Color(0xFF000000),
  Color(0x00000000),
];
const List<double> _edgeFadeStops = [0, 0.06, 0.94, 1];

/// Position of a card at [offset] events from the centre, in track pixels.
/// Within one step the card travels [near]; beyond that, [step] per event.
double _cardX(double offset, double step, double near) {
  final a = offset.abs();
  return offset.sign * (a <= 1 ? a * near : near + (a - 1) * step);
}

/// Scale of a card at [offset] events from the centre.
double _cardScale(double offset) => 1 - 0.28 * math.min(offset.abs(), 1);

/// A dated entry displayed by [BeuiTimeline].
@immutable
class BeuiTimelineEvent {
  /// Creates an event. [date] accepts a [DateTime] or an ISO date string.
  const BeuiTimelineEvent({
    required this.id,
    required this.date,
    required this.title,
    this.media,
    this.meta,
  });

  /// Stable identity used by `value` and `defaultValue`.
  final String id;

  /// A [DateTime] or parseable ISO date string. String dates are read in UTC.
  final Object date;

  /// Event heading.
  final String title;

  /// Optional card media.
  final Widget? media;

  /// Optional footer content.
  final Widget? meta;

  /// Resolves the event date to UTC, preserving the source's date-only behavior.
  DateTime get dateTime {
    final value = date;
    if (value is DateTime) return value.toUtc();
    if (value is String) {
      final dateOnly = RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value);
      if (dateOnly) {
        final parts = value.split('-').map(int.parse).toList();
        return DateTime.utc(parts[0], parts[1], parts[2]);
      }
      return DateTime.parse(value).toUtc();
    }
    throw ArgumentError.value(
      date,
      'date',
      'Use DateTime or an ISO date string.',
    );
  }
}

/// A draggable horizontal event timeline with keyboard navigation.
///
/// [value] makes the timeline controlled; otherwise [defaultValue] seeds its
/// internal selection. The track follows a drag, a trackpad swipe or a
/// horizontal wheel, and a release glides on at the same speed before settling
/// on an event. With reduced motion it goes straight there.
class BeuiTimeline extends StatefulWidget {
  /// Creates a timeline from [events].
  const BeuiTimeline({
    required this.events,
    this.value,
    this.defaultValue,
    this.onChanged,
    this.onValueChange,
    this.itemWidth = 340,
    this.height = 600,
    this.years = true,
    this.ruler = true,
    this.cables = true,
    this.formatDate,
    this.formatYear,
    this.semanticLabel,
    this.labels,
    super.key,
  });

  /// Events in chronological display order.
  final List<BeuiTimelineEvent> events;

  /// Selected event id (controlled).
  final String? value;

  /// Initial selected id in uncontrolled mode.
  final String? defaultValue;

  /// Called when selection changes; alias matching Flutter conventions.
  final ValueChanged<String>? onChanged;

  /// Called when selection changes; source API spelling.
  final ValueChanged<String>? onValueChange;

  /// Maximum card width at full scale.
  final double itemWidth;

  /// Stage height.
  final double height;

  /// Whether large parallax year labels are shown.
  final bool years;

  /// Whether tick groups appear between cards.
  final bool ruler;

  /// Whether the center-to-card cable lines are shown.
  final bool cables;

  /// Formats the date shown on each card. Null writes a short English date
  /// such as "Mar 4 ’24"; pass a formatter to match another language.
  final String Function(DateTime date)? formatDate;

  /// Formats the large year labels.
  final String Function(DateTime date)? formatYear;

  /// Accessible label for the timeline region. Null uses the translated
  /// `label` (default "Timeline"); a value passed here always wins.
  final String? semanticLabel;

  /// Per-instance overrides for [beuiTimelineMessages]. They win over the
  /// app-wide [BeuiLocaleProvider].
  final BeuiMessages? labels;

  @override
  State<BeuiTimeline> createState() => _BeuiTimelineState();
}

class _BeuiTimelineState extends State<BeuiTimeline>
    with SingleTickerProviderStateMixin {
  late String? _internalValue;

  /// Track position in events: event `i` is centred at `i`.
  late final SingleMotionController _track;
  final Map<String, FocusNode> _focusNodes = {};
  Timer? _wheelTimer;

  /// The event last reported as selected.
  int _active = 0;

  /// Where a running glide will land; null while the track is still or held.
  int? _glideTarget;
  bool _dragging = false;
  bool _dragMoved = false;
  double _dragDistance = 0;
  double _dragStartPosition = 0;
  double _step = 1;
  bool _reduce = false;

  int get _last => math.max(0, widget.events.length - 1);
  bool get _controlled => widget.value != null;
  String? get _selectedId => _controlled ? widget.value : _internalValue;
  int get _selectedIndex {
    final index = widget.events.indexWhere((event) => event.id == _selectedId);
    return index < 0 ? 0 : index;
  }

  @override
  void initState() {
    super.initState();
    _internalValue =
        widget.defaultValue ??
        (widget.events.isEmpty ? null : widget.events.first.id);
    _active = _selectedIndex;
    _track = SingleMotionController(
      motion: _timelineGlideSpring,
      vsync: this,
      initialValue: _active.toDouble(),
    );
    _syncFocusNodes();
  }

  @override
  void didUpdateWidget(covariant BeuiTimeline oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncFocusNodes();
    _active = _selectedIndex;
    if (_dragging || _wheelTimer != null) return;
    // Follow a value changed from outside, or a list that changed under it.
    if ((_glideTarget ?? _track.value.round()) != _active) _glideTo(_active);
  }

  void _syncFocusNodes() {
    final ids = widget.events.map((event) => event.id).toSet();
    for (final id in _focusNodes.keys.toList()) {
      if (!ids.contains(id)) _focusNodes.remove(id)?.dispose();
    }
    for (final id in ids) {
      _focusNodes.putIfAbsent(id, () => FocusNode(debugLabel: 'Timeline $id'));
    }
  }

  void _commit(int index) {
    if (index == _active || index >= widget.events.length) return;
    _active = index;
    final id = widget.events[index].id;
    if (!_controlled) setState(() => _internalValue = id);
    widget.onChanged?.call(id);
    if (!identical(widget.onChanged, widget.onValueChange)) {
      widget.onValueChange?.call(id);
    }
  }

  void _stopGlide() {
    _glideTarget = null;
    _track.stop(canceled: true);
  }

  /// Selects [index] and moves the track there, keeping the speed it has.
  void _glideTo(int index, {double? velocity}) {
    if (widget.events.isEmpty) return;
    final target = index.clamp(0, _last);
    final speed = velocity ?? (_track.isAnimating ? _track.velocity : 0.0);
    _stopGlide();
    _commit(target);
    if (!mounted) return;
    if (_reduce) {
      _track.value = target.toDouble();
      return;
    }
    _glideTarget = target;
    _track.animateTo(target.toDouble(), withVelocity: speed).whenComplete(() {
      if (_glideTarget == target) _glideTarget = null;
    });
  }

  void _choose(int index) {
    final target = index.clamp(0, _last);
    _glideTo(target);
    _focusNodes[widget.events[target].id]?.requestFocus();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event, int index) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final target = switch (key) {
      LogicalKeyboardKey.arrowRight => index + 1,
      LogicalKeyboardKey.arrowLeft => index - 1,
      LogicalKeyboardKey.home => 0,
      LogicalKeyboardKey.end => _last,
      LogicalKeyboardKey.enter ||
      LogicalKeyboardKey.numpadEnter ||
      LogicalKeyboardKey.space => index,
      _ => null,
    };
    if (target == null) return KeyEventResult.ignored;
    _choose(target);
    return KeyEventResult.handled;
  }

  /// Moves the track by hand; selection follows the event nearest the centre.
  void _scrub(double position) {
    _track.value = position;
    _commit(position.round().clamp(0, _last));
  }

  void _pointerDown(PointerDownEvent event) => _stopGlide();

  // A press that caught a glide and let go without dragging sends the track on
  // to its event, rather than leaving it between two.
  void _pointerUp(PointerEvent event) {
    if (_dragging || _glideTarget != null || _track.value == _active) return;
    _glideTo(_active);
  }

  void _dragStart(DragStartDetails details) {
    _wheelTimer?.cancel();
    _wheelTimer = null;
    _stopGlide();
    setState(() => _dragging = true);
    _dragMoved = false;
    _dragDistance = 0;
    _dragStartPosition = _track.value;
  }

  void _dragUpdate(DragUpdateDetails details) {
    if (!_dragging || widget.events.isEmpty) return;
    _dragMoved = true;
    // Summed, not read from the pointer: a screen reader's scroll action has
    // a distance and no pointer.
    _dragDistance += details.delta.dx;
    final raw = _dragStartPosition - _dragDistance / _step;
    _scrub(
      raw < 0
          ? raw * _rubberBand
          : raw > _last
          ? _last + (raw - _last) * _rubberBand
          : raw,
    );
  }

  void _dragEnd(DragEndDetails details) {
    if (!_dragging) return;
    setState(() => _dragging = false);
    // On the bare stage a press alone starts a drag. Without movement it only
    // held the track, which goes on to its event.
    if (!_dragMoved) {
      _glideTo(_active);
      return;
    }
    // Velocity in events per second, projected a fraction of a second ahead
    // and capped, as the source's flick does.
    final velocity = -details.velocity.pixelsPerSecond.dx / _step;
    final projected =
        _track.value +
        (velocity * _flickMomentum).clamp(-_maxFlickEvents, _maxFlickEvents);
    _glideTo(projected.round(), velocity: velocity);
  }

  // Only a sideways wheel moves the track; a vertical one is the page's.
  void _pointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || widget.events.isEmpty) return;
    final delta = event.scrollDelta;
    if (delta.dx.abs() <= delta.dy.abs()) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      _stopGlide();
      _wheelTimer?.cancel();
      _wheelTimer = Timer(_wheelSettle, () {
        _wheelTimer = null;
        _glideTo(_track.value.round(), velocity: 0);
      });
      _scrub((_track.value + delta.dx / _step).clamp(-0.3, _last + 0.3));
    });
  }

  String _dateLabel(DateTime date) =>
      widget.formatDate?.call(date) ??
      '${_month(date.month)} ${date.day} ’${(date.year % 100).toString().padLeft(2, '0')}';

  String _yearLabel(DateTime date) =>
      widget.formatYear?.call(date) ??
      '’${(date.year % 100).toString().padLeft(2, '0')}';

  String _month(int month) => const [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ][month - 1];

  @override
  void dispose() {
    _wheelTimer?.cancel();
    _track.dispose();
    for (final node in _focusNodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    _reduce = MediaQuery.disableAnimationsOf(context);
    final t = BeuiTranslator.of(
      context,
      'timeline',
      beuiTimelineMessages,
      widget.labels,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 800.0;
        final cardWidth = math.min(
          widget.itemWidth,
          width * (width < 640 ? 0.58 : 0.36),
        );
        final gap = (cardWidth * 0.22).clamp(40.0, 72.0);
        _step = cardWidth * 0.72 + gap;
        return Semantics(
          container: true,
          explicitChildNodes: true,
          label: widget.semanticLabel ?? t('label'),
          hint: t('hint'),
          child: SizedBox(
            height: widget.height,
            width: width,
            child: ClipRect(
              child: Listener(
                onPointerDown: _pointerDown,
                onPointerUp: _pointerUp,
                onPointerCancel: _pointerUp,
                onPointerSignal: _pointerSignal,
                child: MouseRegion(
                  cursor: _dragging
                      ? SystemMouseCursors.grabbing
                      : SystemMouseCursors.grab,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onHorizontalDragStart: _dragStart,
                    onHorizontalDragUpdate: _dragUpdate,
                    onHorizontalDragEnd: _dragEnd,
                    // The source fades the whole stage at both edges together,
                    // so a card never turns see-through over the cables.
                    child: ShaderMask(
                      blendMode: BlendMode.dstIn,
                      shaderCallback: const LinearGradient(
                        colors: _edgeFade,
                        stops: _edgeFadeStops,
                      ).createShader,
                      child: AnimatedBuilder(
                        animation: _track,
                        builder: (context, _) => _buildStage(
                          context,
                          colors: colors,
                          position: _track.value,
                          width: width,
                          cardWidth: cardWidth,
                          gap: gap,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildStage(
    BuildContext context, {
    required BeuiColors colors,
    required double position,
    required double width,
    required double cardWidth,
    required double gap,
  }) {
    final center = width / 2;
    final height = widget.height;
    final children = <Widget>[];
    if (widget.years) {
      var previousYear = -1;
      for (var i = 0; i < widget.events.length; i++) {
        final date = widget.events[i].dateTime;
        if (date.year == previousYear) continue;
        previousYear = date.year;
        final markPosition = i == 0 ? 0.0 : i - 0.5;
        children.add(
          Positioned(
            left: center + (markPosition - position) * _step * 0.5,
            top: height * 0.066,
            child: FractionalTranslation(
              translation: const Offset(-0.5, 0),
              // Scenery sized by the stage, so it is neither read out nor
              // scaled with the user's text.
              child: ExcludeSemantics(
                child: Text(
                  _yearLabel(date),
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: colors.foreground.withValues(alpha: 0.06),
                    fontSize: height * 0.2,
                    height: 1,
                    fontWeight: FontWeight.w500,
                    // Source: tracking-tighter, -0.05em of the numeral's size.
                    letterSpacing: -height * 0.2 * 0.05,
                  ),
                ),
              ),
            ),
          ),
        );
      }
    }
    final near = (cardWidth * (1 + 0.72)) / 2 + gap;
    if (widget.cables) {
      children.add(
        Positioned.fill(
          child: IgnorePointer(
            // Source: fades the cables out at the top and bottom edges.
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: _edgeFade,
                stops: _edgeFadeStops,
              ).createShader,
              child: CustomPaint(
                painter: _TimelineCablesPainter(
                  position: position,
                  count: widget.events.length,
                  step: _step,
                  near: near,
                  cardWidth: cardWidth,
                  height: height,
                  color: colors.foreground.withValues(alpha: 0.14),
                ),
              ),
            ),
          ),
        ),
      );
    }
    children.add(
      Positioned(
        left: center - 0.5,
        top: 0,
        bottom: 0,
        child: IgnorePointer(
          child: Container(
            width: 1,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  colors.foreground.withValues(alpha: 0),
                  colors.foreground.withValues(alpha: 0.8),
                  colors.foreground.withValues(alpha: 0.8),
                  colors.foreground.withValues(alpha: 0),
                ],
                stops: _edgeFadeStops,
              ),
            ),
          ),
        ),
      ),
    );
    if (widget.ruler) {
      // Source: five ticks spread over 70% of the gap, centred in it. The
      // gap is measured between the cards' scaled edges.
      const tickCount = 5;
      final spacing = (gap * 0.7) / (tickCount - 1);
      for (var i = 0; i < _last; i++) {
        final o = i - position;
        final right = _cardX(o, _step, near) + cardWidth * _cardScale(o) / 2;
        final left =
            _cardX(o + 1, _step, near) - cardWidth * _cardScale(o + 1) / 2;
        children.add(
          Positioned(
            left: center + (right + left) / 2,
            top: height * 0.5,
            child: FractionalTranslation(
              translation: const Offset(-0.5, -0.5),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var tick = 0; tick < tickCount; tick++) ...[
                    if (tick > 0) SizedBox(width: spacing - 1),
                    Container(
                      width: 1,
                      height: cardWidth * (tick == 2 ? 0.2 : 0.13),
                      decoration: BoxDecoration(
                        color: colors.foreground.withValues(
                          alpha: tick == 2 ? 0.45 : 0.25,
                        ),
                        borderRadius: BorderRadius.circular(1),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      }
    }
    for (var i = 0; i < widget.events.length; i++) {
      final event = widget.events[i];
      final date = event.dateTime;
      final relative = i - position;
      final veil = 0.45 * math.min(relative.abs(), 1);
      children.add(
        Positioned(
          key: ValueKey(event.id),
          left: center + _cardX(relative, _step, near) - cardWidth / 2,
          top: 0,
          bottom: 0,
          width: cardWidth,
          // A card taller than the stage is cut off by it, not squeezed.
          child: OverflowBox(
            minHeight: 0,
            maxHeight: double.infinity,
            child: Transform.scale(
              scale: _cardScale(relative),
              // The source veils the card in the stage colour instead of
              // fading it, so it stays solid.
              child: _TimelineCard(
                event: event,
                dateLabel: _dateLabel(date),
                width: cardWidth,
                active: i == _selectedIndex,
                veil: veil,
                colors: colors,
                focusNode: _focusNodes[event.id]!,
                onTap: () => _choose(i),
                onKeyEvent: (node, key) => _onKey(node, key, i),
              ),
            ),
          ),
        ),
      );
    }
    return Stack(clipBehavior: Clip.hardEdge, children: children);
  }
}

class _TimelineCard extends StatefulWidget {
  const _TimelineCard({
    required this.event,
    required this.dateLabel,
    required this.width,
    required this.active,
    required this.veil,
    required this.colors,
    required this.focusNode,
    required this.onTap,
    required this.onKeyEvent,
  });

  final BeuiTimelineEvent event;
  final String dateLabel;
  final double width;
  final bool active;

  /// Opacity of the stage-coloured veil over the card (0 = none).
  final double veil;
  final BeuiColors colors;
  final FocusNode focusNode;
  final VoidCallback onTap;
  final KeyEventResult Function(FocusNode, KeyEvent) onKeyEvent;

  @override
  State<_TimelineCard> createState() => _TimelineCardState();
}

class _TimelineCardState extends State<_TimelineCard> {
  bool _focusVisible = false;

  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(_syncFocus);
    BeuiInputModality.attach();
    BeuiInputModality.keyboard.addListener(_syncFocus);
  }

  @override
  void didUpdateWidget(covariant _TimelineCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      oldWidget.focusNode.removeListener(_syncFocus);
      widget.focusNode.addListener(_syncFocus);
    }
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_syncFocus);
    BeuiInputModality.keyboard.removeListener(_syncFocus);
    BeuiInputModality.detach();
    super.dispose();
  }

  // Also rebuilds on plain focus, which the semantics below report.
  void _syncFocus() {
    if (!mounted) return;
    setState(() {
      _focusVisible =
          widget.focusNode.hasFocus && BeuiInputModality.keyboard.value;
    });
  }

  @override
  Widget build(BuildContext context) {
    final event = widget.event;
    final colors = widget.colors;
    final radius = BorderRadius.circular(24);
    return Semantics(
      container: true,
      explicitChildNodes: true,
      button: true,
      focusable: true,
      focused: widget.focusNode.hasFocus,
      selected: widget.active,
      inMutuallyExclusiveGroup: true,
      label: '${widget.dateLabel}, ${event.title}',
      onTap: widget.onTap,
      onFocus: widget.focusNode.requestFocus,
      child: Focus(
        focusNode: widget.focusNode,
        skipTraversal: !widget.active,
        includeSemantics: false,
        onKeyEvent: widget.onKeyEvent,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            // The button above carries the tap for assistive technology.
            excludeFromSemantics: true,
            onTap: widget.onTap,
            child: BeuiFocusRing(
              focused: _focusVisible,
              offset: 0,
              color: colors.foreground,
              borderRadius: radius,
              child: Container(
                width: widget.width,
                decoration: BoxDecoration(
                  color: colors.card,
                  border: Border.all(color: colors.border),
                  borderRadius: radius,
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  children: [
                    _content(event, colors),
                    if (widget.veil > 0)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: ColoredBox(
                            color: colors.background.withValues(
                              alpha: widget.veil,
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
    );
  }

  Widget _content(BeuiTimelineEvent event, BeuiColors colors) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.dateLabel,
              style: TextStyle(
                color: colors.mutedForeground,
                fontSize: 12,
                height: 16 / 12,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            Text(
              event.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colors.foreground,
                fontSize: 16,
                height: 24 / 16,
                fontWeight: FontWeight.w500,
                // tracking-tight: -0.025em of 16px.
                letterSpacing: -0.4,
              ),
            ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: AspectRatio(
          aspectRatio: 16 / 10,
          child: Container(
            decoration: BoxDecoration(
              color: colors.background,
              border: Border.all(color: colors.border),
              borderRadius: BorderRadius.circular(16),
            ),
            clipBehavior: Clip.antiAlias,
            child: event.media,
          ),
        ),
      ),
      if (event.meta case final meta?)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          // Merged, so the meta keeps the app's font.
          child: DefaultTextStyle.merge(
            style: TextStyle(
              color: colors.mutedForeground,
              fontSize: 14,
              height: 20 / 14,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
            child: meta,
          ),
        )
      else
        const SizedBox(height: 8),
    ],
  );
}

class _TimelineCablesPainter extends CustomPainter {
  const _TimelineCablesPainter({
    required this.position,
    required this.count,
    required this.step,
    required this.near,
    required this.cardWidth,
    required this.height,
    required this.color,
  });

  final double position;
  final int count;
  final double step;
  final double near;
  final double cardWidth;
  final double height;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    final center = size.width / 2;
    for (var i = 0; i < count; i++) {
      final offset = i - position;
      final distance = offset.abs();
      final opacity = ((1.6 - distance) / 0.6).clamp(0.0, 1.0);
      if (opacity == 0) continue;
      paint.color = color.withValues(alpha: color.a * opacity);
      final scale = _cardScale(offset);
      final x = center + _cardX(offset, step, near);
      // Each cable meets the card's near corners, 80% of the way to its edge.
      final reach = cardWidth * scale * 0.4;
      for (final y in [0.0, height]) {
        canvas.drawLine(
          Offset(center, y),
          Offset(x - reach, height / 2),
          paint,
        );
        canvas.drawLine(
          Offset(center, y),
          Offset(x + reach, height / 2),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _TimelineCablesPainter oldDelegate) =>
      oldDelegate.position != position ||
      oldDelegate.count != count ||
      oldDelegate.step != step ||
      oldDelegate.near != near ||
      oldDelegate.cardWidth != cardWidth ||
      oldDelegate.height != height ||
      oldDelegate.color != color;
}
