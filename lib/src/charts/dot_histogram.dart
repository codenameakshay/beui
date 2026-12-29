/// Interactive dot histogram that pours a selected range into a year timeline.
library;

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show PointerDeviceKind, SemanticsRole;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../locale/beui_locale.dart';
import '../motion/_engine.dart' show SingleMotionController;
import '../motion/_focus_ring.dart';
import '../motion/_input_modality.dart';
import '../motion/button/base.dart';
import '../motion/tooltip.dart';
import '../theme/beui_colors.dart';
import '../theme/beui_text_theme.dart';
import '../tokens/icons.dart' show LucideIcons;
import '../tokens/motion.dart' show beuiEaseOut, beuiSpringGlide, motionFor;
import '_shared.dart' show beuiChartFormatNumber;
import 'dot_histogram/model.dart';
import 'dot_histogram/paint.dart';
import 'dot_histogram/simulation.dart';

export 'dot_histogram/model.dart'
    show BeuiDotHistogramBrush, BeuiDotHistogramPoint, BeuiDotHistogramRange;

/// English defaults for [BeuiDotHistogram] (upstream `dotHistogram` namespace).
const beuiDotHistogramMessages = <String, String>{
  'label': 'Dot histogram',
  'unit': 'points',
  'empty': 'No data',
  'hint': 'Drag across the pile to take everything this low or lower',
  'hintRange': 'Drag across the dots to pick a range',
  'hintAdjust': 'Drag an edge or the whole box to change it',
  'clear': 'Clear selection',
  'answer': 'About {perYear} a year, {count} {unit} in all',
  'answerRare': 'About once every {years} years, {count} {unit} in all',
  'showTimeline': 'Show by year',
  'putBack': 'Put back',
  'all': 'All',
  'below': 'Below {value}',
  'above': 'Above {value}',
  'between': '{low} to {high}',
  'everything': 'Every value',
  'rangeChip': '{range} · {count} {unit}',
  'countShare': '{count} {unit} · {share}',
  'count': 'Count',
  'often': 'How often',
  'oftenValue': '1 in {n}',
  'average': 'Average',
  'peak': 'Busiest year',
  'peakValue': '{year} · {count}',
  'span': 'Years',
  'spanValue': '{from} to {to}',
  'rangeStart': '{label}: range start',
  'rangeEnd': '{label}: range end',
  'caption': '{label} data',
  'rangeHeader': 'Range',
  'countHeader': 'Count',
};

const double _pad = 6.0;
const double _edgeReachMouse = 8.0;
const double _edgeReachTouch = 18.0;
const double _minGrabHeight = 44.0;
const Color _defaultSelectedColor = Color(0xFFEF4444);
const Duration _fadeDuration = Duration(milliseconds: 120);
const Duration _statusFadeDuration = Duration(milliseconds: 250);

double _clampLabel(double center, double size, double width) =>
    math.max(0.0, math.min(width - size, center - size / 2));

String _defaultFormat(double value) =>
    beuiChartFormatNumber(value, maximumFractionDigits: 2);

enum _Grip { newSelection, start, end, move }

class _Drag {
  _Drag({
    required this.grip,
    required this.from,
    required this.previous,
    required this.wasReleased,
    required this.moved,
  });

  final _Grip grip;
  final double from;
  final (int, int)? previous;
  final bool wasReleased;
  bool moved;
}

class _SelectionData {
  const _SelectionData({
    required this.mask,
    required this.rank,
    required this.count,
    required this.sum,
    required this.peak,
  });

  final Uint8List mask;
  final Float32List rank;
  final int count;
  final double sum;
  final ({int year, int count})? peak;
}

/// A dot histogram you drag across to select a value range.
///
/// Releasing a new selection pours the chosen dots into a timeline stacked by
/// year, oldest first; "Put back" bends the stream back into the pile.
class BeuiDotHistogram extends StatefulWidget {
  /// Creates a dot histogram.
  const BeuiDotHistogram({
    required this.data,
    super.key,
    this.title,
    this.label,
    this.unit,
    this.bins = 48,
    this.domain,
    this.brush = BeuiDotHistogramBrush.range,
    this.color,
    this.formatValue,
    this.autoRelease = true,
    this.onSelectionChange,
    this.height = 288,
    this.labels,
  });

  /// One point per event. Points without a finite value or parseable date are
  /// skipped.
  final List<BeuiDotHistogramPoint> data;

  /// Optional heading shown above the plot.
  final Widget? title;

  /// Accessible chart name. Defaults to `'Dot histogram'`.
  final String? label;

  /// Plural noun for a point shown in counts. Defaults to `'points'`.
  final String? unit;

  /// Target number of value columns, rounded to a clean step. Defaults to `48`.
  final int bins;

  /// Fixed value range `(min, max)`. Defaults to the 0.5th–99.5th percentile
  /// rounded outward; outliers join the edge columns.
  final (double, double)? domain;

  /// Whether a new drag spans from start to end or from the minimum up to the
  /// pointer. Defaults to [BeuiDotHistogramBrush.range].
  final BeuiDotHistogramBrush brush;

  /// Color of selected dots. Defaults to `#ef4444`.
  final Color? color;

  /// Formats values on the axis, in range labels, and in the average.
  final String Function(double value)? formatValue;

  /// Lays a new selection out by year as soon as its drag ends. Adjusting an
  /// existing box waits for the button. Defaults to `true`.
  final bool autoRelease;

  /// Called with the selected range as it changes, or `null` when cleared.
  final ValueChanged<BeuiDotHistogramRange?>? onSelectionChange;

  /// Plot height in logical pixels. Defaults to `288` (source `h-72`).
  final double height;

  /// Overrides built-in strings, keyed by `dotHistogram` message names.
  final Map<String, String>? labels;

  @override
  State<BeuiDotHistogram> createState() => _BeuiDotHistogramState();
}

class _BeuiDotHistogramState extends State<BeuiDotHistogram>
    with TickerProviderStateMixin, BeuiInputModalityAware {
  late DotHistogramModel _model;
  late Uint16List _dotBins;
  late _SelectionData _selection;
  late double _totalAverage;

  (int, int)? _range;
  bool _released = false;
  int? _hover;
  bool _dragging = false;
  _Grip _grip = _Grip.newSelection;
  _Drag? _drag;
  int? _activeMousePointer;
  Offset? _touchDownPos;

  double _plotWidth = 0;
  double _plotHeight = 0;
  DotLayout? _home;
  DotLayout? _timeline;

  DotSimulation? _sim;
  DotScene? _scene;
  final DotPaintCache _paintCache = DotPaintCache();
  final ValueNotifier<int> _repaint = ValueNotifier<int>(0);
  final ValueNotifier<BrushBox> _chipBox = ValueNotifier<BrushBox>(
    const BrushBox(left: 0, right: 0, top: 0),
  );
  final GlobalKey _chipKey = GlobalKey(debugLabel: 'dot-histogram-chip');
  final GlobalKey _cardKey = GlobalKey(debugLabel: 'dot-histogram-hover-card');

  late final Ticker _ticker;
  Duration? _lastElapsed;
  bool _reduceMotion = false;
  bool _initializedDeps = false;

  late final SingleMotionController _cardX;
  late final SingleMotionController _cardY;
  bool _cardShown = false;
  double _cardWidth = 0;
  double _chipWidth = 0;

  final FocusNode _startFocus = FocusNode(debugLabel: 'dot-histogram-start');
  final FocusNode _endFocus = FocusNode(debugLabel: 'dot-histogram-end');
  bool _sliderFocused = false;
  bool _lastKeyActivatedClear = false;

  int get _binCount => _model.bins.length;
  double get _column => _binCount > 0 ? _plotWidth / _binCount : 0;
  double get _base => _plotHeight - 1;
  double get _timelineBase => _plotHeight * 0.5;
  String Function(double) get _format => widget.formatValue ?? _defaultFormat;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    _cardX = SingleMotionController(
      vsync: this,
      motion: beuiSpringGlide,
      initialValue: 0,
    );
    _cardY = SingleMotionController(
      vsync: this,
      motion: beuiSpringGlide,
      initialValue: 0,
    );
    _startFocus.addListener(_onSliderFocusChange);
    _endFocus.addListener(_onSliderFocusChange);
    _rebuildModel();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextReduce = MediaQuery.disableAnimationsOf(context);
    final changed = !_initializedDeps || nextReduce != _reduceMotion;
    _reduceMotion = nextReduce;
    _initializedDeps = true;
    _cardX.motion = motionFor(context, beuiSpringGlide, isMovement: true);
    _cardY.motion = motionFor(context, beuiSpringGlide, isMovement: true);
    if (changed && _sim?.started == true) {
      _syncSimulation(widthChanged: false, releasedChanged: false);
    }
  }

  @override
  void didUpdateWidget(covariant BeuiDotHistogram oldWidget) {
    super.didUpdateWidget(oldWidget);
    final modelChanged =
        oldWidget.data != widget.data ||
        oldWidget.bins != widget.bins ||
        oldWidget.domain != widget.domain;
    if (modelChanged) {
      // New data means new columns: drop any selection made against the old ones.
      _range = null;
      _released = false;
      _hover = null;
      _dragging = false;
      _drag = null;
      _activeMousePointer = null;
      _rebuildModel();
      _rebuildLayouts();
      _resetSimulation();
      _syncSimulation(widthChanged: false, releasedChanged: false);
    } else if (oldWidget.color != widget.color ||
        oldWidget.height != widget.height) {
      _repaint.value++;
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _cardX.dispose();
    _cardY.dispose();
    _startFocus
      ..removeListener(_onSliderFocusChange)
      ..dispose();
    _endFocus
      ..removeListener(_onSliderFocusChange)
      ..dispose();
    _repaint.dispose();
    _chipBox.dispose();
    super.dispose();
  }

  @override
  void onModalityChanged() {
    if (mounted) setState(() {});
  }

  void _onSliderFocusChange() {
    final next = _startFocus.hasFocus || _endFocus.hasFocus;
    if (next != _sliderFocused && mounted) {
      setState(() => _sliderFocused = next);
    }
  }

  void _rebuildModel() {
    _model = buildDotHistogram(widget.data, widget.bins, widget.domain);
    _dotBins = Uint16List.fromList([
      for (final point in _model.points) point.bin,
    ]);
    var sum = 0.0;
    for (final point in _model.points) {
      sum += point.value;
    }
    _totalAverage = _model.points.isEmpty ? 0 : sum / _model.points.length;
    _selection = _computeSelection();
  }

  _SelectionData _computeSelection() {
    final countAll = _model.points.length;
    final mask = Uint8List(countAll);
    final rank = Float32List(countAll);
    var count = 0;
    var sum = 0.0;
    final perYear = <int, int>{};
    final r = _range;
    if (r != null) {
      for (var i = 0; i < countAll; i++) {
        final point = _model.points[i];
        if (point.bin >= r.$1 && point.bin < r.$2) {
          mask[i] = 1;
          count += 1;
          sum += point.value;
          perYear[point.year] = (perYear[point.year] ?? 0) + 1;
        }
      }
    }
    ({int year, int count})? peak;
    for (final entry in perYear.entries) {
      if (peak == null || entry.value > peak.count) {
        peak = (year: entry.key, count: entry.value);
      }
    }
    // Points are sorted by date, so this ranks the selection oldest first.
    var seen = 0;
    for (var i = 0; i < countAll; i++) {
      if (mask[i] == 1) {
        rank[i] = count > 1 ? seen / (count - 1) : 0;
        seen += 1;
      }
    }
    return _SelectionData(
      mask: mask,
      rank: rank,
      count: count,
      sum: sum,
      peak: peak,
    );
  }

  void _rebuildLayouts() {
    if (_plotWidth <= 0 || _plotHeight <= 0 || _model.points.isEmpty) {
      _home = null;
      _timeline = null;
      return;
    }
    final usableHeight = math.max(1.0, _plotHeight - _pad * 2);
    _home = histogramLayout(_model, _plotWidth, _base, usableHeight);
    if (_range != null) {
      final histGrid = fitDotGrid(_column, usableHeight, _model.maxCount);
      _timeline = timelineLayout(
        _model,
        _selection.mask,
        _plotWidth,
        _base,
        _timelineBase,
        _plotHeight * 0.34,
        histGrid.pitch * 3,
      );
    } else {
      _timeline = null;
    }
  }

  void _resetSimulation() {
    if (_model.points.isEmpty) {
      _ticker.stop();
      _lastElapsed = null;
      _sim = null;
      _scene = null;
      return;
    }
    _sim = DotSimulation(_model.points.length);
  }

  DotGrid get _grid => fitDotGrid(
    _column > 0 ? _column : 1,
    math.max(1.0, _plotHeight - _pad * 2),
    _model.maxCount,
  );

  double _columnTop(int tallest) {
    final grid = _grid;
    return math.max(
      0.0,
      _base - (tallest / grid.perRow).ceil() * grid.pitch - _pad,
    );
  }

  BrushBox? get _box {
    final r = _range;
    if (r == null || _released || _plotWidth <= 0 || _plotHeight <= 0) {
      return null;
    }
    var tallest = 0;
    for (var i = r.$1; i < r.$2; i++) {
      final c = _model.bins[i].count;
      if (c > tallest) tallest = c;
    }
    return BrushBox(
      left: r.$1 * _column,
      right: r.$2 * _column,
      top: _columnTop(tallest),
    );
  }

  DotHistogramBin? get _hoverBin {
    final h = _hover;
    if (h == null || _range != null || _dragging || _released) return null;
    if (h < 0 || h >= _binCount) return null;
    return _model.bins[h];
  }

  void _syncSimulation({
    required bool widthChanged,
    required bool releasedChanged,
    bool inBuild = false,
  }) {
    final home = _home;
    if (home == null || _plotWidth <= 0 || _plotHeight <= 0) return;
    _sim ??= DotSimulation(_model.points.length);
    final sim = _sim!;
    final hoverBin = _hoverBin;
    final box = _box;
    final scene = DotScene(
      mask: _selection.mask,
      bins: _dotBins,
      hover: hoverBin?.index ?? -1,
      hasRange: _range != null,
      box: box,
      height: _plotHeight,
    );
    _scene = scene;

    if (!sim.started) {
      sim.started = true;
      if (_reduceMotion) {
        settleDotSimulation(sim, home);
      } else {
        rainDotSimulation(sim, home, _plotHeight);
      }
      if (_released && _timeline != null) {
        pourDotSimulation(
          sim,
          _timeline!,
          true,
          _selection.mask,
          _selection.rank,
        );
      }
      if (inBuild) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _wake();
        });
      } else {
        _wake();
      }
      return;
    }

    final layout = _released && _timeline != null ? _timeline! : home;
    if (widthChanged) {
      sim.away = _released;
      sim.target = layout;
      finishDotSimulation(sim, scene);
      if (inBuild) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _emitFrame(sim);
        });
      } else {
        _emitFrame(sim);
      }
    } else if (releasedChanged) {
      pourDotSimulation(
        sim,
        layout,
        _released,
        _selection.mask,
        _selection.rank,
      );
    } else if (sim.target != layout && !_released) {
      sim.target = layout;
    }
    if (inBuild) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _wake();
      });
    } else {
      _wake();
    }
  }

  void _wake() {
    final sim = _sim;
    final scene = _scene;
    if (sim == null || !sim.started || scene == null) return;
    if (_reduceMotion) {
      if (_ticker.isActive) {
        _ticker.stop();
        _lastElapsed = null;
      }
      finishDotSimulation(sim, scene);
      _emitFrame(sim);
      return;
    }
    if (_ticker.isActive) return;
    _lastElapsed = null;
    _ticker.start();
  }

  void _onTick(Duration elapsed) {
    final sim = _sim;
    final scene = _scene;
    if (sim == null || scene == null) {
      _ticker.stop();
      _lastElapsed = null;
      return;
    }
    final dt = _lastElapsed == null
        ? 1 / 60
        : math.min((elapsed - _lastElapsed!).inMicroseconds / 1e6, 1 / 30);
    _lastElapsed = elapsed;
    final active = stepDotSimulation(sim, scene, dt);
    if (!active) {
      finishDotSimulation(sim, scene);
      _ticker.stop();
      _lastElapsed = null;
    }
    _emitFrame(sim);
  }

  void _emitFrame(DotSimulation sim) {
    _repaint.value++;
    _chipBox.value = BrushBox(
      left: sim.box.left,
      right: sim.box.right,
      top: sim.box.top,
    );
  }

  void _syncHoverCardPosition() {
    final hoverBin = _hoverBin;
    if (hoverBin == null) {
      _cardShown = false;
      return;
    }
    final center = (hoverBin.index + 0.5) * _column;
    final top = _columnTop(hoverBin.count);
    final x = _clampLabel(center, _cardWidth, _plotWidth);
    final y = math.max(0.0, top - 44);
    if (_cardShown && !_reduceMotion) {
      _cardX.animateTo(x);
      _cardY.animateTo(y);
    } else {
      _cardX.stop();
      _cardY.stop();
      _cardX.value = x;
      _cardY.value = y;
    }
    _cardShown = true;
  }

  void _measureFloatingSizes() {
    final chipRender = _chipKey.currentContext?.findRenderObject();
    if (chipRender is RenderBox && chipRender.hasSize) {
      final w = chipRender.size.width;
      if (w != _chipWidth) {
        _chipWidth = w;
        final sim = _sim;
        if (sim != null) {
          _chipBox.value = BrushBox(
            left: sim.box.left,
            right: sim.box.right,
            top: sim.box.top,
          );
        }
      }
    }
    final cardRender = _cardKey.currentContext?.findRenderObject();
    if (cardRender is RenderBox && cardRender.hasSize) {
      final w = cardRender.size.width;
      if (w != _cardWidth) {
        _cardWidth = w;
        _syncHoverCardPosition();
      }
    }
  }

  void _scheduleMeasureFloatingSizes() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _measureFloatingSizes();
    });
  }

  void _commitRange((int, int)? next) {
    if (next?.$1 == _range?.$1 && next?.$2 == _range?.$2) return;
    setState(() {
      _range = next;
      _selection = _computeSelection();
      _rebuildLayouts();
    });
    _syncSimulation(widthChanged: false, releasedChanged: false);
    _scheduleMeasureFloatingSizes();
    final cb = widget.onSelectionChange;
    if (cb == null) return;
    if (next == null) {
      cb(null);
      return;
    }
    var count = 0;
    for (var i = next.$1; i < next.$2; i++) {
      count += _model.bins[i].count;
    }
    cb(
      BeuiDotHistogramRange(
        low: _model.bins[next.$1].low,
        high: _model.bins[next.$2 - 1].high,
        count: count,
      ),
    );
  }

  void _setReleased(bool next) {
    if (_released == next) return;
    setState(() => _released = next);
    _syncSimulation(widthChanged: false, releasedChanged: true);
  }

  void _clear() {
    final wasReleased = _released;
    if (_released) _released = false;
    final hadRange = _range != null;
    if (hadRange) {
      _commitRange(null);
      if (wasReleased) {
        _syncSimulation(widthChanged: false, releasedChanged: true);
      }
    } else if (wasReleased) {
      setState(() {});
      _syncSimulation(widthChanged: false, releasedChanged: true);
    }
  }

  double _columnAt(double localX) =>
      _plotWidth > 0 ? (localX / _plotWidth) * _binCount : 0;

  int _binAt(double position) =>
      position.floor().clamp(0, math.max(0, _binCount - 1));

  _Grip _gripAt(Offset local, PointerDeviceKind kind) {
    final box = _box;
    if (box == null) return _Grip.newSelection;
    final reach = kind == PointerDeviceKind.touch
        ? _edgeReachTouch
        : _edgeReachMouse;
    if (local.dy < math.min(box.top - reach, _base - _minGrabHeight)) {
      return _Grip.newSelection;
    }
    if (local.dx < box.left - reach || local.dx > box.right + reach) {
      return _Grip.newSelection;
    }
    // A narrow box keeps its middle third for moving.
    final inside = math.min(reach, (box.right - box.left) / 3);
    if (local.dx > box.right - inside) return _Grip.end;
    if (local.dx < box.left + inside) return _Grip.start;
    return _Grip.move;
  }

  (int, int) _dragTo(_Drag drag, double position) {
    final previous = drag.previous;
    if (drag.grip == _Grip.newSelection || previous == null) {
      final bin = _binAt(position);
      final first = _binAt(drag.from);
      return widget.brush == BeuiDotHistogramBrush.below
          ? (0, bin + 1)
          : (math.min(first, bin), math.max(first, bin) + 1);
    }
    final (low, high) = previous;
    final shift = (position - drag.from).round();
    if (drag.grip == _Grip.move) {
      final by = shift.clamp(-low, _binCount - high);
      return (low + by, high + by);
    }
    // Dragging one edge past the other swaps them while keeping >= 1 column.
    final fixed = drag.grip == _Grip.start ? high : low;
    final edge = ((drag.grip == _Grip.start ? low : high) + shift).clamp(
      0,
      _binCount,
    );
    if (edge == fixed) {
      return drag.grip == _Grip.start ? (fixed - 1, fixed) : (fixed, fixed + 1);
    }
    return (math.min(edge, fixed), math.max(edge, fixed));
  }

  void _startDrag(Offset local, PointerDeviceKind kind) {
    if (_drag != null || _binCount == 0) return;
    final held = _gripAt(local, kind);
    final next = _Drag(
      grip: held,
      from: _columnAt(local.dx),
      previous: _range,
      wasReleased: _released,
      moved: false,
    );
    _drag = next;
    final hadBox = _box != null;
    setState(() {
      _grip = held;
      _dragging = true;
      _hover = null;
      _cardShown = false;
    });
    // With a selection on screen, wait: a press that never moves clears it.
    if (held != _Grip.newSelection || hadBox) {
      _syncSimulation(widthChanged: false, releasedChanged: false);
      return;
    }
    next.moved = true;
    final wasReleased = _released;
    if (_released) _released = false;
    _commitRange(_dragTo(next, next.from));
    if (wasReleased) {
      _syncSimulation(widthChanged: false, releasedChanged: true);
    }
  }

  void _moveDrag(Offset local) {
    final held = _drag;
    if (held == null) return;
    final position = _columnAt(local.dx);
    if (!held.moved && (position - held.from).abs() * _column < 4) return;
    held.moved = true;
    _commitRange(_dragTo(held, position));
  }

  void _endDrag({required bool cancelled}) {
    final held = _drag;
    if (held == null) return;
    _drag = null;
    setState(() => _dragging = false);
    if (cancelled) {
      final wasReleased = _released;
      _released = held.wasReleased;
      _commitRange(held.previous);
      if (wasReleased != held.wasReleased) {
        _syncSimulation(widthChanged: false, releasedChanged: true);
      }
      return;
    }
    if (held.grip == _Grip.newSelection) {
      if (!held.moved) {
        _clear();
      } else if (widget.autoRelease) {
        _setReleased(true);
      } else {
        _syncSimulation(widthChanged: false, releasedChanged: false);
      }
    } else {
      _syncSimulation(widthChanged: false, releasedChanged: false);
    }
  }

  void _onMouseDown(PointerDownEvent event) {
    if (event.kind == PointerDeviceKind.touch) return;
    if (event.buttons != kPrimaryButton || _activeMousePointer != null) return;
    _activeMousePointer = event.pointer;
    _startDrag(event.localPosition, event.kind);
  }

  void _onMouseMove(PointerMoveEvent event) {
    if (event.pointer != _activeMousePointer) return;
    _moveDrag(event.localPosition);
  }

  void _onMouseUp(PointerUpEvent event) {
    if (event.pointer != _activeMousePointer) return;
    _activeMousePointer = null;
    _endDrag(cancelled: false);
  }

  void _onMouseCancel(PointerCancelEvent event) {
    if (event.pointer != _activeMousePointer) return;
    _activeMousePointer = null;
    _endDrag(cancelled: true);
  }

  void _onHover(PointerHoverEvent event) {
    if (_drag != null || event.kind == PointerDeviceKind.touch) return;
    final nextGrip = _gripAt(event.localPosition, event.kind);
    final nextHover = _released
        ? null
        : _binAt(_columnAt(event.localPosition.dx));
    if (nextGrip == _grip && nextHover == _hover) return;
    setState(() {
      _grip = nextGrip;
      _hover = nextHover;
    });
    _syncHoverCardPosition();
    _syncSimulation(widthChanged: false, releasedChanged: false);
    _scheduleMeasureFloatingSizes();
  }

  void _onHoverExit(PointerExitEvent event) {
    if (_hover == null) return;
    setState(() {
      _hover = null;
      _cardShown = false;
    });
    _syncSimulation(widthChanged: false, releasedChanged: false);
  }

  MouseCursor get _cursor {
    if (_released) return SystemMouseCursors.precise;
    return switch (_grip) {
      _Grip.newSelection => SystemMouseCursors.precise,
      _Grip.start || _Grip.end => SystemMouseCursors.resizeLeftRight,
      _Grip.move =>
        _dragging ? SystemMouseCursors.grabbing : SystemMouseCursors.grab,
    };
  }

  KeyEventResult _handleSliderKey({
    required KeyEvent event,
    required bool isStart,
    required int current,
    required int startIndex,
    required int endIndex,
  }) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (_released) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      _commitRange(null);
      return KeyEventResult.handled;
    }
    final page = math.max(1, (_binCount / 10).round());
    final int? next = switch (key) {
      LogicalKeyboardKey.arrowLeft ||
      LogicalKeyboardKey.arrowDown => current - 1,
      LogicalKeyboardKey.arrowRight ||
      LogicalKeyboardKey.arrowUp => current + 1,
      LogicalKeyboardKey.pageDown => current - page,
      LogicalKeyboardKey.pageUp => current + page,
      LogicalKeyboardKey.home => 0,
      LogicalKeyboardKey.end => _binCount - 1,
      _ => null,
    };
    if (next == null) return KeyEventResult.ignored;
    final clamped = next.clamp(0, _binCount - 1);
    if (clamped == current) return KeyEventResult.handled;
    if (isStart) {
      _commitRange((clamped, math.max(clamped, endIndex) + 1));
    } else {
      _commitRange((math.min(startIndex, clamped), clamped + 1));
    }
    return KeyEventResult.handled;
  }

  String _describeRange(BeuiTranslator t, int lo, int hi) {
    final low = _format(_model.bins[lo].low);
    final high = _format(_model.bins[hi - 1].high);
    if (lo == 0 && hi == _binCount) return t('everything');
    if (lo == 0) return t('below', {'value': high});
    if (hi == _binCount) return t('above', {'value': low});
    return t('between', {'low': low, 'high': high});
  }

  void _updateSize(double width, double height) {
    if (width <= 0 || height <= 0) return;
    if (width == _plotWidth && height == _plotHeight) return;
    final first = _plotWidth == 0 || _plotHeight == 0;
    _plotWidth = width;
    _plotHeight = height;
    _rebuildLayouts();
    if (!first && _sim?.started == true) {
      _syncSimulation(
        widthChanged: true,
        releasedChanged: false,
        inBuild: true,
      );
    } else {
      _syncSimulation(
        widthChanged: false,
        releasedChanged: false,
        inBuild: true,
      );
    }
    if (_hoverBin != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _syncHoverCardPosition();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final textTheme = const BeuiTextTheme();
    final t = BeuiTranslator.of(
      context,
      'dotHistogram',
      beuiDotHistogramMessages,
      widget.labels,
    );
    final label = widget.label ?? t('label');
    final unit = widget.unit ?? t('unit');
    final selectedColor = widget.color ?? _defaultSelectedColor;

    if (_model.points.isEmpty) {
      return Semantics(
        container: true,
        label: label,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 48),
          child: Center(
            child: Text(
              t('empty'),
              style: TextStyle(fontSize: 14, color: colors.mutedForeground),
            ),
          ),
        ),
      );
    }

    final total = _model.points.length;
    final range = _range;
    final count = range != null ? _selection.count : total;
    final share = count / total;
    final average = range != null
        ? (count > 0 ? _selection.sum / count : 0.0)
        : _totalAverage;
    final yearSpan = _model.yearTo - _model.yearFrom + 1;
    final perYear = _selection.count / yearSpan;
    final answer = perYear >= 1 || _selection.count == 0
        ? t('answer', {
            'perYear': perYear.round(),
            'count': _selection.count,
            'unit': unit,
          })
        : t('answerRare', {
            'years': (1 / perYear).round(),
            'count': _selection.count,
            'unit': unit,
          });

    final startIndex = range != null ? range.$1 : 0;
    final endIndex = range != null ? range.$2 - 1 : _binCount - 1;
    final status = _released && range != null
        ? 'answer'
        : range != null && !_dragging
        ? 'adjust'
        : 'hint';
    final line = status == 'answer'
        ? answer
        : status == 'adjust'
        ? t('hintAdjust')
        : widget.brush == BeuiDotHistogramBrush.below
        ? t('hint')
        : t('hintRange');

    final hoverBin = _hoverBin;
    final showPlotFocus = _sliderFocused && focusFromKeyboard;
    final span = _model.max - _model.min != 0 ? _model.max - _model.min : 1.0;

    final monoStyle = TextStyle(
      fontFamily: textTheme.monoFamily,
      fontFamilyFallback: textTheme.monoFamilyFallback,
      fontSize: 11,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: label,
      child: LayoutBuilder(
        builder: (context, outerConstraints) {
          // Demo constrains maxWidth to 576px (max-w-xl), while Tailwind's sm:
          // tracks the viewport; 480px gives 4 columns there and 2 at 320px.
          final isWide = outerConstraints.maxWidth >= 480;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header: title + live status + Show by year / Put back button.
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (widget.title != null) ...[
                          DefaultTextStyle.merge(
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: colors.foreground,
                            ),
                            child: widget.title!,
                          ),
                          const SizedBox(height: 4),
                        ],
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: isWide ? 16 : 32,
                          ),
                          child: Semantics(
                            liveRegion: true,
                            child: AnimatedSwitcher(
                              duration: _statusFadeDuration,
                              switchInCurve: beuiEaseOut,
                              switchOutCurve: beuiEaseOut,
                              layoutBuilder: (currentChild, previousChildren) =>
                                  Stack(
                                    alignment: AlignmentDirectional.topStart,
                                    children: [
                                      ...previousChildren,
                                      ?currentChild,
                                    ],
                                  ),
                              child: Text(
                                line,
                                key: ValueKey(status),
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 16 / 12,
                                  color: colors.mutedForeground,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  BeuiButton(
                    size: BeuiButtonSize.sm,
                    variant: BeuiButtonVariant.outline,
                    onPressed: range == null
                        ? null
                        : () => _setReleased(!_released),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 72),
                      child: Text(
                        _released ? t('putBack') : t('showTimeline'),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Plot + x-axis ticks.
              Padding(
                padding: const EdgeInsets.only(bottom: 24),
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: BeuiFocusRing(
                    focused: showPlotFocus,
                    offset: 4,
                    borderRadius: BorderRadius.circular(2),
                    child: SizedBox(
                      height: widget.height,
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final width = constraints.maxWidth;
                          final height = constraints.maxHeight;
                          if (width > 0 &&
                              height > 0 &&
                              (width != _plotWidth || height != _plotHeight)) {
                            // Apply layout size before paint so first frame
                            // renders immediately with no blank tick.
                            _updateSize(width, height);
                          }
                          return Stack(
                            clipBehavior: Clip.none,
                            children: [
                              // Canvas layer (dots, timeline axis, brush box).
                              Positioned.fill(
                                child: ExcludeSemantics(
                                  child: RepaintBoundary(
                                    child: CustomPaint(
                                      painter: DotHistogramPainter(
                                        repaint: _repaint,
                                        cache: _paintCache,
                                        sim: _sim,
                                        ink: colors.foreground,
                                        selectedColor: selectedColor,
                                        yearFrom: _model.yearFrom,
                                        yearTo: _model.yearTo,
                                        timelineBase: _timelineBase,
                                        monoFamily: textTheme.monoFamily,
                                        monoFallback:
                                            textTheme.monoFamilyFallback,
                                      ),
                                    ),
                                  ),
                                ),
                              ),

                              // Interaction layer: mouse/trackpad drags
                              // immediately via Listener; touch uses horizontal
                              // drag so vertical swipes still scroll the page.
                              Positioned.fill(
                                child: ExcludeSemantics(
                                  child: MouseRegion(
                                    cursor: _cursor,
                                    onHover: _onHover,
                                    onExit: _onHoverExit,
                                    child: Listener(
                                      behavior: HitTestBehavior.opaque,
                                      onPointerDown: _onMouseDown,
                                      onPointerMove: _onMouseMove,
                                      onPointerUp: _onMouseUp,
                                      onPointerCancel: _onMouseCancel,
                                      child: RawGestureDetector(
                                        behavior: HitTestBehavior.translucent,
                                        gestures: {
                                          HorizontalDragGestureRecognizer:
                                              GestureRecognizerFactoryWithHandlers<
                                                HorizontalDragGestureRecognizer
                                              >(
                                                () =>
                                                    HorizontalDragGestureRecognizer(
                                                      supportedDevices: const {
                                                        PointerDeviceKind.touch,
                                                      },
                                                    ),
                                                (instance) {
                                                  instance
                                                    ..onDown = (details) {
                                                      _touchDownPos =
                                                          details.localPosition;
                                                    }
                                                    ..onStart = (details) {
                                                      final origin =
                                                          _touchDownPos ??
                                                          details.localPosition;
                                                      _touchDownPos = null;
                                                      _startDrag(
                                                        origin,
                                                        PointerDeviceKind.touch,
                                                      );
                                                    }
                                                    ..onUpdate = (details) {
                                                      _moveDrag(
                                                        details.localPosition,
                                                      );
                                                    }
                                                    ..onEnd = (_) {
                                                      _touchDownPos = null;
                                                      _endDrag(
                                                        cancelled: false,
                                                      );
                                                    }
                                                    ..onCancel = () {
                                                      _touchDownPos = null;
                                                      _endDrag(cancelled: true);
                                                    };
                                                },
                                              ),
                                          TapGestureRecognizer:
                                              GestureRecognizerFactoryWithHandlers<
                                                TapGestureRecognizer
                                              >(
                                                () => TapGestureRecognizer(
                                                  supportedDevices: const {
                                                    PointerDeviceKind.touch,
                                                  },
                                                ),
                                                (instance) {
                                                  instance.onTapUp = (details) {
                                                    _startDrag(
                                                      details.localPosition,
                                                      PointerDeviceKind.touch,
                                                    );
                                                    _endDrag(cancelled: false);
                                                  };
                                                },
                                              ),
                                        },
                                        child: const SizedBox.expand(),
                                      ),
                                    ),
                                  ),
                                ),
                              ),

                              // Selection range chip floating above the box.
                              Positioned.fill(
                                child: IgnorePointer(
                                  ignoring: _dragging,
                                  child: AnimatedSwitcher(
                                    duration: _fadeDuration,
                                    switchInCurve: beuiEaseOut,
                                    switchOutCurve: beuiEaseOut,
                                    layoutBuilder:
                                        (currentChild, previousChildren) =>
                                            Stack(
                                              clipBehavior: Clip.none,
                                              children: [
                                                ...previousChildren,
                                                ?currentChild,
                                              ],
                                            ),
                                    child: range != null && !_released
                                        ? ValueListenableBuilder<BrushBox>(
                                            key: const ValueKey('selection'),
                                            valueListenable: _chipBox,
                                            builder: (context, simBox, child) {
                                              final x = _clampLabel(
                                                (simBox.left + simBox.right) /
                                                    2,
                                                _chipWidth,
                                                width,
                                              );
                                              final y = math.max(
                                                -10.0,
                                                simBox.top - 32,
                                              );
                                              return Align(
                                                alignment: Alignment.topLeft,
                                                child: Transform.translate(
                                                  offset: Offset(x, y),
                                                  child: child,
                                                ),
                                              );
                                            },
                                            child: ConstrainedBox(
                                              constraints: BoxConstraints(
                                                maxWidth: width,
                                              ),
                                              child: Container(
                                                key: _chipKey,
                                                padding:
                                                    const EdgeInsets.fromLTRB(
                                                      8,
                                                      2,
                                                      2,
                                                      2,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: colors.background,
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                        999,
                                                      ),
                                                  border: Border.all(
                                                    color: colors.border,
                                                  ),
                                                ),
                                                child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Flexible(
                                                      child: ExcludeSemantics(
                                                        child: Text(
                                                          t('rangeChip', {
                                                            'range':
                                                                _describeRange(
                                                                  t,
                                                                  range.$1,
                                                                  range.$2,
                                                                ),
                                                            'count': _selection
                                                                .count,
                                                            'unit': unit,
                                                          }),
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style: monoStyle
                                                              .copyWith(
                                                                color: colors
                                                                    .foreground,
                                                              ),
                                                        ),
                                                      ),
                                                    ),
                                                    const SizedBox(width: 4),
                                                    BeuiTooltip(
                                                      content: Text(t('clear')),
                                                      child: _ClearChipButton(
                                                        label: t('clear'),
                                                        enabled: !_dragging,
                                                        onPressed: (fromKey) {
                                                          _lastKeyActivatedClear =
                                                              fromKey;
                                                          _clear();
                                                          if (_lastKeyActivatedClear) {
                                                            _endFocus
                                                                .requestFocus();
                                                          }
                                                        },
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          )
                                        : const SizedBox.shrink(),
                                  ),
                                ),
                              ),

                              // Hover readout card gliding between columns.
                              Positioned.fill(
                                child: IgnorePointer(
                                  child: ExcludeSemantics(
                                    child: AnimatedSwitcher(
                                      duration: _fadeDuration,
                                      switchInCurve: beuiEaseOut,
                                      switchOutCurve: beuiEaseOut,
                                      layoutBuilder:
                                          (currentChild, previousChildren) =>
                                              Stack(
                                                clipBehavior: Clip.none,
                                                children: [
                                                  ...previousChildren,
                                                  ?currentChild,
                                                ],
                                              ),
                                      child: hoverBin != null
                                          ? ListenableBuilder(
                                              key: const ValueKey('hover'),
                                              listenable: Listenable.merge([
                                                _cardX,
                                                _cardY,
                                              ]),
                                              builder: (context, child) =>
                                                  Align(
                                                    alignment:
                                                        Alignment.topLeft,
                                                    child: Transform.translate(
                                                      offset: Offset(
                                                        _cardX.value,
                                                        _cardY.value,
                                                      ),
                                                      child: child,
                                                    ),
                                                  ),
                                              child: Container(
                                                key: _cardKey,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 8,
                                                      vertical: 4,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: colors.background,
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                  border: Border.all(
                                                    color: colors.border,
                                                  ),
                                                ),
                                                child: Column(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      _describeRange(
                                                        t,
                                                        hoverBin.index,
                                                        hoverBin.index + 1,
                                                      ),
                                                      style: monoStyle.copyWith(
                                                        height: 1.25,
                                                        color: colors
                                                            .mutedForeground,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      t('countShare', {
                                                        'count': hoverBin.count,
                                                        'unit': unit,
                                                        'share':
                                                            '${((hoverBin.count / total) * 100).toStringAsFixed(1)}%',
                                                      }),
                                                      style: monoStyle.copyWith(
                                                        height: 1.25,
                                                        color:
                                                            colors.foreground,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            )
                                          : const SizedBox.shrink(),
                                    ),
                                  ),
                                ),
                              ),

                              // Accessible keyboard range sliders.
                              _RangeSliderControl(
                                focusNode: _startFocus,
                                label: t('rangeStart', {'label': label}),
                                valueText: _format(_model.bins[startIndex].low),
                                increasedValue: startIndex < _binCount - 1
                                    ? _format(_model.bins[startIndex + 1].low)
                                    : null,
                                decreasedValue: startIndex > 0
                                    ? _format(_model.bins[startIndex - 1].low)
                                    : null,
                                enabled: !_released,
                                canDecrease: startIndex > 0,
                                canIncrease: startIndex < _binCount - 1,
                                onDecrease: () {
                                  final lo = math.max(0, startIndex - 1);
                                  _commitRange((
                                    lo,
                                    math.max(lo, endIndex) + 1,
                                  ));
                                },
                                onIncrease: () {
                                  final lo = math.min(
                                    _binCount - 1,
                                    startIndex + 1,
                                  );
                                  _commitRange((
                                    lo,
                                    math.max(lo, endIndex) + 1,
                                  ));
                                },
                                onKeyEvent: (_, event) => _handleSliderKey(
                                  event: event,
                                  isStart: true,
                                  current: startIndex,
                                  startIndex: startIndex,
                                  endIndex: endIndex,
                                ),
                              ),
                              _RangeSliderControl(
                                focusNode: _endFocus,
                                label: t('rangeEnd', {'label': label}),
                                valueText: _format(_model.bins[endIndex].high),
                                increasedValue: endIndex < _binCount - 1
                                    ? _format(_model.bins[endIndex + 1].high)
                                    : null,
                                decreasedValue: endIndex > 0
                                    ? _format(_model.bins[endIndex - 1].high)
                                    : null,
                                enabled: !_released,
                                canDecrease: endIndex > 0,
                                canIncrease: endIndex < _binCount - 1,
                                onDecrease: () {
                                  final hi = math.max(0, endIndex - 1);
                                  _commitRange((
                                    math.min(startIndex, hi),
                                    hi + 1,
                                  ));
                                },
                                onIncrease: () {
                                  final hi = math.min(
                                    _binCount - 1,
                                    endIndex + 1,
                                  );
                                  _commitRange((
                                    math.min(startIndex, hi),
                                    hi + 1,
                                  ));
                                },
                                onKeyEvent: (_, event) => _handleSliderKey(
                                  event: event,
                                  isStart: false,
                                  current: endIndex,
                                  startIndex: startIndex,
                                  endIndex: endIndex,
                                ),
                              ),

                              // Value axis tick labels below the plot.
                              Positioned(
                                left: 0,
                                right: 0,
                                top: height + 8,
                                height: 16,
                                child: ExcludeSemantics(
                                  child: CustomSingleChildLayout(
                                    delegate: _AxisTickNoopLayout(),
                                    child: Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        for (final tick in _model.ticks)
                                          _AxisTickLabel(
                                            fraction:
                                                (tick - _model.min) / span,
                                            plotWidth: width,
                                            text: _format(tick),
                                            style: monoStyle.copyWith(
                                              color: colors.mutedForeground,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),

              // Summary statistics row.
              Container(
                padding: const EdgeInsets.only(top: 16),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: colors.border)),
                ),
                child: _StatsGrid(
                  fourColumns: isWide,
                  items: [
                    (label: t('count'), value: beuiChartFormatNumber(count)),
                    (
                      label: t('often'),
                      value: range == null
                          ? t('all')
                          : count == 0
                          ? '–'
                          : share >= 0.5
                          ? '${(share * 100).round()}%'
                          : t('oftenValue', {'n': (1 / share).round()}),
                    ),
                    (
                      label: t('average'),
                      value: count > 0 ? _format(average) : '–',
                    ),
                    (
                      label: range != null ? t('peak') : t('span'),
                      value: range != null
                          ? (_selection.peak != null
                                ? t('peakValue', {
                                    'year': '${_selection.peak!.year}',
                                    'count': _selection.peak!.count,
                                  })
                                : '–')
                          : t('spanValue', {
                              'from': '${_model.yearFrom}',
                              'to': '${_model.yearTo}',
                            }),
                    ),
                  ],
                  labelColor: colors.mutedForeground,
                  valueStyle: TextStyle(
                    fontFamily: textTheme.monoFamily,
                    fontFamilyFallback: textTheme.monoFamilyFallback,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: colors.foreground,
                  ),
                ),
              ),

              // Screen-reader data table matching upstream sr-only table.
              _DotHistogramDataTable(
                caption: t('caption', {'label': label}),
                rangeHeader: t('rangeHeader'),
                countHeader: t('countHeader'),
                bins: _model.bins,
                describe: (bin) => _describeRange(t, bin.index, bin.index + 1),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _AxisTickNoopLayout extends SingleChildLayoutDelegate {
  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints;
  @override
  Offset getPositionForChild(Size size, Size childSize) => Offset.zero;
  @override
  bool shouldRelayout(covariant _AxisTickNoopLayout oldDelegate) => false;
}

class _AxisTickLabel extends StatelessWidget {
  const _AxisTickLabel({
    required this.fraction,
    required this.plotWidth,
    required this.text,
    required this.style,
  });

  final double fraction;
  final double plotWidth;
  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final shift = fraction <= 0
        ? 0.0
        : fraction >= 1
        ? -1.0
        : -0.5;
    return Positioned(
      left: fraction * plotWidth,
      top: 0,
      child: FractionalTranslation(
        translation: Offset(shift, 0),
        child: Text(text, style: style, softWrap: false),
      ),
    );
  }
}

class _ClearChipButton extends StatefulWidget {
  const _ClearChipButton({
    required this.label,
    required this.enabled,
    required this.onPressed,
  });

  final String label;
  final bool enabled;
  final ValueChanged<bool> onPressed;

  @override
  State<_ClearChipButton> createState() => _ClearChipButtonState();
}

class _ClearChipButtonState extends State<_ClearChipButton> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    return Semantics(
      button: true,
      enabled: widget.enabled,
      label: widget.label,
      onTap: widget.enabled ? () => widget.onPressed(true) : null,
      child: FocusableActionDetector(
        enabled: widget.enabled,
        onShowHoverHighlight: (v) => setState(() => _hovered = v),
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onPressed(true);
              return null;
            },
          ),
        },
        child: BeuiFocusRing(
          focused: _focused,
          borderRadius: BorderRadius.circular(999),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.enabled ? () => widget.onPressed(false) : null,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                // Matches before:-inset-2 expanded tap target.
                const Positioned(
                  left: -8,
                  right: -8,
                  top: -8,
                  bottom: -8,
                  child: SizedBox.expand(),
                ),
                AnimatedContainer(
                  duration: _fadeDuration,
                  curve: beuiEaseOut,
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _hovered ? colors.muted : Colors.transparent,
                  ),
                  child: Icon(
                    LucideIcons.x,
                    size: 12,
                    color: _hovered
                        ? colors.foreground
                        : colors.mutedForeground,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RangeSliderControl extends StatelessWidget {
  const _RangeSliderControl({
    required this.focusNode,
    required this.label,
    required this.valueText,
    required this.increasedValue,
    required this.decreasedValue,
    required this.enabled,
    required this.canDecrease,
    required this.canIncrease,
    required this.onDecrease,
    required this.onIncrease,
    required this.onKeyEvent,
  });

  final FocusNode focusNode;
  final String label;
  final String valueText;
  final String? increasedValue;
  final String? decreasedValue;
  final bool enabled;
  final bool canDecrease;
  final bool canIncrease;
  final VoidCallback onDecrease;
  final VoidCallback onIncrease;
  final FocusOnKeyEventCallback onKeyEvent;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 0,
      top: 0,
      width: 1,
      height: 1,
      child: Focus(
        focusNode: focusNode,
        canRequestFocus: enabled,
        skipTraversal: !enabled,
        onKeyEvent: onKeyEvent,
        child: Semantics(
          slider: true,
          enabled: enabled,
          label: label,
          value: valueText,
          increasedValue: increasedValue ?? '',
          decreasedValue: decreasedValue ?? '',
          onIncrease: enabled && canIncrease ? onIncrease : null,
          onDecrease: enabled && canDecrease ? onDecrease : null,
          child: const SizedBox.square(dimension: 1),
        ),
      ),
    );
  }
}

class _StatsGrid extends StatelessWidget {
  const _StatsGrid({
    required this.fourColumns,
    required this.items,
    required this.labelColor,
    required this.valueStyle,
  });

  final bool fourColumns;
  final List<({String label, String value})> items;
  final Color labelColor;
  final TextStyle valueStyle;

  @override
  Widget build(BuildContext context) {
    Widget cell(({String label, String value}) item) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          item.label,
          style: TextStyle(fontSize: 12, height: 16 / 12, color: labelColor),
        ),
        const SizedBox(height: 6),
        Text(item.value, style: valueStyle),
      ],
    );

    if (fourColumns) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 16),
            Expanded(child: cell(items[i])),
          ],
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: cell(items[0])),
            const SizedBox(width: 16),
            Expanded(child: cell(items[1])),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: cell(items[2])),
            const SizedBox(width: 16),
            Expanded(child: cell(items[3])),
          ],
        ),
      ],
    );
  }
}

class _DotHistogramDataTable extends StatelessWidget {
  const _DotHistogramDataTable({
    required this.caption,
    required this.rangeHeader,
    required this.countHeader,
    required this.bins,
    required this.describe,
  });

  final String caption;
  final String rangeHeader;
  final String countHeader;
  final List<DotHistogramBin> bins;
  final String Function(DotHistogramBin) describe;

  @override
  Widget build(BuildContext context) => ExcludeFocus(
    child: IgnorePointer(
      child: Opacity(
        opacity: 0,
        alwaysIncludeSemantics: true,
        child: Semantics(
          container: true,
          explicitChildNodes: true,
          role: SemanticsRole.table,
          label: caption,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                container: true,
                role: SemanticsRole.row,
                explicitChildNodes: true,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [_header(rangeHeader), _header(countHeader)],
                ),
              ),
              for (final bin in bins)
                Semantics(
                  container: true,
                  role: SemanticsRole.row,
                  explicitChildNodes: true,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _header(describe(bin)),
                      Semantics(
                        container: true,
                        role: SemanticsRole.cell,
                        label: '${bin.count}',
                        child: const SizedBox.shrink(),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _header(String text) => Semantics(
    container: true,
    header: true,
    role: SemanticsRole.columnHeader,
    label: text,
    child: const SizedBox.shrink(),
  );
}
