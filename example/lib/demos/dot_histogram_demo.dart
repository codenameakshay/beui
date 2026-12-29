import 'dart:math' as math;

import 'package:beui/beui.dart';
import 'package:flutter/material.dart';

/// Source-preview demo for [BeuiDotHistogram] matching beui.dev.
Widget dotHistogramDemo(BuildContext context) => const _DotHistogramDemo();

const Map<int, double> _stormyYears = {
  2000: 1.3,
  2001: 1.4,
  2002: 1.6,
  2003: 1.1,
  2008: 2.6,
  2009: 1.7,
  2010: 1.1,
  2011: 1.4,
  2015: 1.0,
  2018: 1.1,
  2020: 2.1,
  2022: 1.5,
};

/// Web-safe 32-bit signed conversion for Dart VM (64-bit) and JS (53-bit).
int _i32(int value) {
  final u = value & 0xffffffff;
  return u >= 0x80000000 ? u - 0x100000000 : u;
}

int _urshift32(int value, int shift) => (value & 0xffffffff) >>> shift;

/// Web-safe port of JavaScript's `Math.imul` (exact 32-bit signed multiply).
int dotHistogramDemoImul(int a, int b) {
  final ah = (a & 0xffffffff) >>> 16;
  final al = a & 0xffff;
  final bh = (b & 0xffffffff) >>> 16;
  final bl = b & 0xffff;
  final low = al * bl;
  final mid = ((ah * bl + al * bh) & 0xffff) << 16;
  return _i32(low + mid);
}

/// Exact port of upstream Mulberry32 seeded PRNG.
double Function() dotHistogramDemoSeeded(int seed) {
  var state = _i32(seed);
  return () {
    state = _i32(state + 0x6d2b79f5);
    var mix = dotHistogramDemoImul(state ^ _urshift32(state, 15), 1 | state);
    mix =
        _i32(mix + dotHistogramDemoImul(mix ^ _urshift32(mix, 7), 61 | mix)) ^
        mix;
    return ((mix ^ _urshift32(mix, 14)) & 0xffffffff) / 4294967296.0;
  };
}

/// Builds the 7,035 weekday points from 2000-01-03 through 2026-12-18.
List<BeuiDotHistogramPoint> buildDotHistogramDemoDays() {
  final random = dotHistogramDemoSeeded(7);
  final start = DateTime.utc(2000, 1, 3).millisecondsSinceEpoch;
  final end = DateTime.utc(2026, 12, 18).millisecondsSinceEpoch;
  const dayMs = 86400000;
  final days = <BeuiDotHistogramPoint>[];
  for (var time = start; time <= end; time += dayMs) {
    final date = DateTime.fromMillisecondsSinceEpoch(time, isUtc: true);
    if (date.weekday == DateTime.saturday || date.weekday == DateTime.sunday) {
      continue;
    }
    final u1 = random();
    final u2 = random();
    final normal =
        math.sqrt(-2 * math.log(u1 != 0 ? u1 : 1e-9)) *
        math.cos(2 * math.pi * u2);
    final shock = random() < 0.04 ? 2.4 : 1.0;
    final sigma = (_stormyYears[date.year] ?? 0.8) * shock;
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    days.add(
      BeuiDotHistogramPoint(
        id: '$y-$m-$d',
        value: 0.04 + normal * sigma,
        date: time,
      ),
    );
  }
  return days;
}

final List<BeuiDotHistogramPoint> _days = buildDotHistogramDemoDays();

String _formatPercent(double value) {
  final formatted = beuiChartFormatNumber(value, maximumFractionDigits: 2);
  if (formatted == '0' || formatted == '-0') return '0%';
  if (value > 0 && !formatted.startsWith('+')) return '+$formatted%';
  return '$formatted%';
}

class _DotHistogramDemo extends StatelessWidget {
  const _DotHistogramDemo();

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 576),
      child: BeuiDotHistogram(
        data: _days,
        title: const Text('A stock index, day by day'),
        label: 'Daily index moves',
        unit: 'days',
        formatValue: _formatPercent,
        domain: const (-5, 5),
      ),
    ),
  );
}
