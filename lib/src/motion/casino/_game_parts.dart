// Pieces the casino games share, so each one only draws its own stage: the
// multiplier format, heat colours, the press guard and the timing tokens.
// Ported from components/motion/casino/game-parts.tsx. Not exported from the
// barrel; the games in this folder are the public surface.

import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Presses this soon after a round starts or ends are the same press repeated
/// (a double tap, a held key), not the next action.
const Duration casinoPressGuard = Duration(milliseconds: 400);

/// Status lines and markers swap on a spring with no bounce: 0.3s at bounce 0.
final SpringDescription casinoSwapSpring = beuiCasinoSpringFor(0.3, 0);

/// A milestone or a win swells the readout and lets it settle with a little
/// give: a 0.35s spring at bounce 0.3.
final SpringDescription casinoPulseSpring = beuiCasinoSpringFor(0.35, 0.3);

/// Exits are shorter than entrances.
const Duration casinoExitDuration = Duration(milliseconds: 120);

/// A loss shakes the readout once, quickly.
const Duration casinoShakeDuration = Duration(milliseconds: 300);

/// The mass 1 spring for the source's `{ type: "spring", duration, bounce }`.
/// The duration is when the motion's envelope has all but died away, so the
/// frequency has to be solved for: this is `findSpring` from motion 12.43.0,
/// step for step. (`2π / duration` gives a visibly softer spring.)
SpringDescription beuiCasinoSpringFor(double duration, double bounce) {
  const safeMin = 0.001;
  final ratio = (1 - bounce).clamp(0.05, 1.0);
  var omega = 5 / duration;
  for (var i = 1; i < 12; i++) {
    final double envelope;
    final double derivative;
    if (ratio < 1) {
      final damped = math.sqrt(1 - ratio * ratio);
      final decay = math.exp(-omega * ratio * duration);
      envelope = safeMin - ratio / damped * decay;
      final factor = -envelope + safeMin > 0 ? -1 : 1;
      derivative = factor * -(ratio * ratio * duration * decay) / damped;
    } else {
      final decay = math.exp(-omega * duration);
      envelope = decay * (omega * duration + 1) - safeMin;
      derivative = -decay * omega * duration * duration;
    }
    omega -= envelope / derivative;
  }
  return SpringDescription(
    mass: 1,
    stiffness: omega * omega,
    damping: 2 * ratio * omega,
  );
}

/// How hot a multiplier reads: cool under 2×, warm to 10×, hot beyond.
enum BeuiCasinoHeat {
  /// Under 2×.
  cool,

  /// From 2× to 10×.
  warm,

  /// From 10× on.
  hot,
}

/// The heat of a multiplier. Readouts, history and tiles colour by it, so
/// size reads without the digits.
BeuiCasinoHeat beuiCasinoHeat(double multiplier) {
  if (multiplier >= 10) return BeuiCasinoHeat.hot;
  if (multiplier >= 2) return BeuiCasinoHeat.warm;
  return BeuiCasinoHeat.cool;
}

const Color _emerald400 = Color(0xFF34D399);
const Color _emerald700 = Color(0xFF047857);
const Color _amber400 = Color(0xFFFBBF24);
const Color _amber700 = Color(0xFFB45309);
const Color _rose400 = Color(0xFFFB7185);
const Color _rose700 = Color(0xFFBE123C);

/// Readout colour per heat, on light or dark surfaces. Cool keeps the theme's
/// foreground, passed in as [foreground]: near-black primary is too close to
/// neutral to read as a tier, so the tiers use green and amber.
Color beuiCasinoHeatText(
  BeuiCasinoHeat heat,
  Brightness brightness,
  Color foreground,
) {
  final dark = brightness == Brightness.dark;
  switch (heat) {
    case BeuiCasinoHeat.cool:
      return foreground;
    case BeuiCasinoHeat.warm:
      return dark ? _emerald400 : _emerald700;
    case BeuiCasinoHeat.hot:
      return dark ? _amber400 : _amber700;
  }
}

/// Pill tint per heat, for the recent-rounds strip.
Color beuiCasinoHeatPillFill(BeuiCasinoHeat heat) {
  switch (heat) {
    case BeuiCasinoHeat.cool:
      return const Color(0x0D000000);
    case BeuiCasinoHeat.warm:
      return const Color(0x2610B981);
    case BeuiCasinoHeat.hot:
      return const Color(0x26F59E0B);
  }
}

/// Pill text per heat, on light or dark surfaces.
Color beuiCasinoHeatPillText(
  BeuiCasinoHeat heat,
  Brightness brightness,
  Color muted,
) {
  final dark = brightness == Brightness.dark;
  switch (heat) {
    case BeuiCasinoHeat.cool:
      return muted;
    case BeuiCasinoHeat.warm:
      return dark ? _emerald400 : _emerald700;
    case BeuiCasinoHeat.hot:
      return dark ? _amber400 : _amber700;
  }
}

/// The jackpot tier, for games that mark 100× and up.
Color beuiCasinoJackpotText(Brightness brightness) =>
    brightness == Brightness.dark ? _rose400 : _rose700;

/// The jackpot tint behind a jackpot pill.
const Color casinoJackpotFill = Color(0x26F43F5E);

/// Floors to two decimals, the precision every game settles at. The 1e-9
/// keeps 2.3 from flooring to 2.29.
double beuiCasinoFloor2(double value) =>
    (value * 100 + 1e-9).floorToDouble() / 100;

/// Truncates to one decimal, the way the compact format does: 10.96 is 10.9,
/// never 11. The 1e-9 keeps float noise from dropping a tenth.
String _truncOneDecimal(double value) {
  final truncated = (value * 10 + 1e-9).floorToDouble() / 10;
  if (truncated == truncated.truncateToDouble()) {
    return truncated.toInt().toString();
  }
  return truncated.toStringAsFixed(1);
}

String _compact(double value) {
  const units = <(double, String)>[
    (1e12, 'T'),
    (1e9, 'B'),
    (1e6, 'M'),
    (1e3, 'K'),
  ];
  for (final (size, suffix) in units) {
    if (value >= size) return '${_truncOneDecimal(value / size)}$suffix';
  }
  return _truncOneDecimal(value);
}

/// Large values: compact up to trillions, then scientific (1.4e100), since
/// compact notation stops at T and would print 1e100 as a 100-digit string.
String _formatLarge(double multiplier) {
  if (multiplier < 1e15) return _compact(multiplier);
  // From toExponential, not log10: 1e100 / 10 ** 100 is 0.999….
  final parts = multiplier.toStringAsExponential(6).split('e');
  final mantissa = double.parse(parts[0]);
  final exponent = int.parse(parts[1]);
  final shown = (mantissa * 10 + 1e-9).floorToDouble() / 10;
  final text = shown == shown.truncateToDouble()
      ? shown.toInt().toString()
      : shown.toStringAsFixed(1);
  return '${text}e$exponent';
}

/// A multiplier's number without the sign: 2.50, or shortened when large
/// (12.5K, 1.4e20).
String beuiCasinoFormatOdds(double multiplier) {
  return multiplier < 10000
      ? multiplier.toStringAsFixed(2)
      : _formatLarge(multiplier);
}

/// A multiplier as the games show it: 2.50×, or shortened when large
/// (12.5K×, 1.4e20×).
String beuiCasinoFormatMultiplier(double multiplier) =>
    '${beuiCasinoFormatOdds(multiplier)}×';

/// Scale and menu labels: 1.5×, 2×, 1.2K×.
String beuiCasinoFormatShort(double multiplier) {
  if (multiplier < 1000) {
    final fixed = multiplier.toStringAsFixed(2);
    final trimmed = fixed.replaceFirst(RegExp(r'\.?0+$'), '');
    return '$trimmed×';
  }
  return '${_formatLarge(multiplier)}×';
}
