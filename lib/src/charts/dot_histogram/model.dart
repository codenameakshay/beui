/// Data binning and dot-layout geometry for [BeuiDotHistogram].
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show immutable;

import '../_xy.dart' show niceBeuiXYDomain;

/// One event point displayed as a single dot in a dot histogram.
@immutable
class BeuiDotHistogramPoint {
  /// Creates a dot-histogram point.
  ///
  /// [date] accepts a [DateTime], an ISO-8601 [String], or a millisecond epoch
  /// [num]. Points without a finite [value] or parseable [date] are skipped.
  const BeuiDotHistogramPoint({
    required this.id,
    required this.value,
    required this.date,
  });

  /// Stable identifier for this point, such as a date key.
  final String id;

  /// Value placed along the horizontal axis.
  final double value;

  /// When the point occurred, as a [DateTime], ISO-8601 [String], or
  /// millisecond epoch [num], which is read in UTC. The timeline view stacks
  /// points by its year.
  final Object date;
}

/// The selected value interval reported by `onSelectionChange`.
@immutable
class BeuiDotHistogramRange {
  /// Creates a selected range summary.
  const BeuiDotHistogramRange({
    required this.low,
    required this.high,
    required this.count,
  });

  /// Lower edge of the selected range, in data units.
  final double low;

  /// Upper edge of the selected range, in data units.
  final double high;

  /// Number of points inside the selected range.
  final int count;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BeuiDotHistogramRange &&
          other.low == low &&
          other.high == high &&
          other.count == count;

  @override
  int get hashCode => Object.hash(low, high, count);
}

/// What a new drag selects on the pile.
enum BeuiDotHistogramBrush {
  /// Selects from where the drag starts to where it ends.
  range,

  /// Always selects from the lowest value up to the pointer.
  below,
}

/// One rounded value column in a dot histogram.
class DotHistogramBin {
  /// Creates a bin descriptor.
  const DotHistogramBin({
    required this.index,
    required this.low,
    required this.high,
    required this.count,
  });

  /// Zero-based column index.
  final int index;

  /// Inclusive lower bound in data units.
  final double low;

  /// Upper bound in data units.
  final double high;

  /// Number of points assigned to this column.
  final int count;
}

/// A validated, binned point with its column slot.
class PreparedDotPoint {
  /// Creates a prepared point.
  const PreparedDotPoint({
    required this.id,
    required this.value,
    required this.time,
    required this.year,
    required this.bin,
    required this.slot,
  });

  /// Stable point identifier.
  final String id;

  /// Original numeric value.
  final double value;

  /// Milliseconds since epoch.
  final int time;

  /// Calendar year of the point's date.
  final int year;

  /// Assigned column index.
  final int bin;

  /// Zero-based position inside the column, oldest first.
  final int slot;
}

/// Precomputed bins, axis ticks, and sorted points.
class DotHistogramModel {
  /// Creates a dot histogram model.
  const DotHistogramModel({
    required this.points,
    required this.bins,
    required this.min,
    required this.max,
    required this.ticks,
    required this.yearFrom,
    required this.yearTo,
    required this.maxCount,
  });

  /// Valid points sorted oldest first.
  final List<PreparedDotPoint> points;

  /// Rounded value columns.
  final List<DotHistogramBin> bins;

  /// Axis lower bound.
  final double min;

  /// Axis upper bound.
  final double max;

  /// Axis tick values.
  final List<double> ticks;

  /// Earliest year in [points], or 0 when empty.
  final int yearFrom;

  /// Latest year in [points], or 0 when empty.
  final int yearTo;

  /// Largest bin count, clamped to at least 1.
  final int maxCount;
}

/// Grid spacing and dots per row inside a column.
class DotGrid {
  /// Creates a grid metric.
  const DotGrid({required this.pitch, required this.perRow});

  /// Distance between neighboring dot centers.
  final double pitch;

  /// Number of dots placed per horizontal row.
  final int perRow;
}

/// Flat coordinate arrays for all dots.
class DotLayout {
  /// Creates a layout with parallel typed arrays of length `n`.
  DotLayout(int count)
    : x = Float32List(count),
      y = Float32List(count),
      r = Float32List(count);

  /// Center X positions.
  final Float32List x;

  /// Center Y positions.
  final Float32List y;

  /// Dot radii.
  final Float32List r;
}

const double _dotFill = 0.38;

/// The range of a [DateTime], in milliseconds either side of the epoch.
const double _maxTimeMs = 8.64e15;

/// Timestamps are read in UTC. A [DateTime] or a string keeps its own calendar,
/// so 1 January stays in its year in every time zone.
DateTime? _parseDate(Object date) => switch (date) {
  DateTime() => date,
  num() when date.isFinite && date.abs() <= _maxTimeMs =>
    DateTime.fromMillisecondsSinceEpoch(date.truncate(), isUtc: true),
  String() => DateTime.tryParse(date),
  _ => null,
};

double _quantile(List<double> sorted, double q) {
  if (sorted.isEmpty) return 0;
  final position = (sorted.length - 1) * q;
  final base = position.floor();
  final next = base + 1 < sorted.length ? sorted[base + 1] : sorted[base];
  return sorted[base] + (next - sorted[base]) * (position - base);
}

/// Bins [data] by value. Points outside the domain join the edge columns.
DotHistogramModel buildDotHistogram(
  List<BeuiDotHistogramPoint> data,
  int binCount, [
  (double, double)? domain,
]) {
  final valid = <({String id, double value, int time, int year})>[];
  for (final point in data) {
    final date = _parseDate(point.date);
    if (!point.value.isFinite || date == null) continue;
    valid.add((
      id: point.id,
      value: point.value,
      time: date.millisecondsSinceEpoch,
      year: date.year,
    ));
  }
  final sorted = [for (final p in valid) p.value]..sort();

  final hasValidDomain =
      domain != null && domain.$1.isFinite && domain.$2.isFinite;
  // niceBeuiXYDomain throws if fixed.$1 >= fixed.$2; let equal bounds pad
  // the same way upstream niceDomain does.
  final fixedDomain = hasValidDomain && domain.$1 < domain.$2 ? domain : null;
  final scale = niceBeuiXYDomain(
    hasValidDomain
        ? [domain.$1, domain.$2]
        : [_quantile(sorted, 0.005), _quantile(sorted, 0.995)],
    count: 6,
    fixed: fixedDomain,
  );

  // Snap the column width to a round step so column edges read cleanly.
  final span = scale.max - scale.min != 0 ? scale.max - scale.min : 1.0;
  final raw = span / math.max(1, binCount);
  final power = math.pow(10.0, (math.log(raw) / math.ln10).floor()).toDouble();
  double? snapped;
  for (final m in const [1.0, 2.0, 2.5, 5.0, 10.0]) {
    final s = m * power;
    if (s >= raw * 0.8 && span / s >= 1) {
      snapped = s;
      break;
    }
  }
  final step = snapped ?? raw;
  final bins = math.max(1, (span / step).round());
  final width = span / bins;

  int binOf(double value) => ((value - scale.min) / (width != 0 ? width : 1.0))
      .floor()
      .clamp(0, bins - 1);

  final counts = List<int>.filled(bins, 0);
  // Oldest first inside each column, so the timeline fills in the same order.
  valid.sort((a, b) => a.time.compareTo(b.time));
  final points = <PreparedDotPoint>[];
  var yearFrom = 0;
  var yearTo = 0;
  for (var i = 0; i < valid.length; i++) {
    final point = valid[i];
    final bin = binOf(point.value);
    final slot = counts[bin];
    counts[bin] = slot + 1;
    if (i == 0) {
      yearFrom = point.year;
      yearTo = point.year;
    } else {
      if (point.year < yearFrom) yearFrom = point.year;
      if (point.year > yearTo) yearTo = point.year;
    }
    points.add(
      PreparedDotPoint(
        id: point.id,
        value: point.value,
        time: point.time,
        year: point.year,
        bin: bin,
        slot: slot,
      ),
    );
  }

  final binList = <DotHistogramBin>[
    for (var i = 0; i < bins; i++)
      DotHistogramBin(
        index: i,
        low: scale.min + i * width,
        high: scale.min + (i + 1) * width,
        count: counts[i],
      ),
  ];

  var maxCount = 1;
  for (final c in counts) {
    if (c > maxCount) maxCount = c;
  }

  return DotHistogramModel(
    points: points,
    bins: binList,
    min: scale.min,
    max: scale.max,
    ticks: scale.ticks,
    yearFrom: yearFrom,
    yearTo: yearTo,
    maxCount: maxCount,
  );
}

/// Pitch and row length fitting [count] dots into a [width] × [height] column.
DotGrid fitDotGrid(
  double width,
  double height,
  int count, [
  double maxPitch = double.infinity,
]) {
  final ideal = math.min(
    maxPitch,
    math.sqrt((width * height) / math.max(1, count)),
  );
  final perRow = math.max(1, (width / math.max(ideal, 0.5)).ceil());
  return DotGrid(pitch: width / perRow, perRow: perRow);
}

/// Every dot stacked in its value column, bottom at [base], inside [height].
DotLayout histogramLayout(
  DotHistogramModel model,
  double width,
  double base,
  double height,
) {
  final layout = DotLayout(model.points.length);
  final column = width / model.bins.length;
  final grid = fitDotGrid(column, height, model.maxCount);
  final radius = math.max(0.5, grid.pitch * _dotFill);
  for (var i = 0; i < model.points.length; i++) {
    final point = model.points[i];
    final col = point.slot % grid.perRow;
    final row = point.slot ~/ grid.perRow;
    layout.x[i] = point.bin * column + (col + 0.5) * grid.pitch;
    layout.y[i] = base - (row + 0.5) * grid.pitch;
    layout.r[i] = radius;
  }
  return layout;
}

/// Selected dots stacked by year above [timelineBase]; others piled below.
DotLayout timelineLayout(
  DotHistogramModel model,
  Uint8List selected,
  double width,
  double height,
  double timelineBase,
  double histogramHeight,
  double maxPitch,
) {
  final pile = histogramLayout(model, width, height, histogramHeight);
  final yearCount = math.max(1, model.yearTo - model.yearFrom + 1);
  final column = width / yearCount;
  final usable = column * 0.84;
  final perYear = List<int>.filled(yearCount, 0);
  var peak = 0;
  for (var i = 0; i < model.points.length; i++) {
    if (selected[i] == 1) {
      final idx = model.points[i].year - model.yearFrom;
      final next = perYear[idx] + 1;
      perYear[idx] = next;
      if (next > peak) peak = next;
    }
  }
  final grid = fitDotGrid(usable, timelineBase * 0.92, peak, maxPitch);
  final radius = math.max(0.5, grid.pitch * _dotFill);
  final filled = List<int>.filled(yearCount, 0);
  for (var i = 0; i < model.points.length; i++) {
    if (selected[i] != 1) continue;
    final year = model.points[i].year - model.yearFrom;
    final slot = filled[year];
    filled[year] = slot + 1;
    final left = year * column + (column - grid.perRow * grid.pitch) / 2;
    pile.x[i] = left + ((slot % grid.perRow) + 0.5) * grid.pitch;
    pile.y[i] = timelineBase - ((slot ~/ grid.perRow) + 0.5) * grid.pitch;
    pile.r[i] = radius;
  }
  return pile;
}
