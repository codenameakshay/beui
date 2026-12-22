import 'package:beui/src/motion/casino/_game_parts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('beuiCasinoFloor2', () {
    test('floors, never rounds up', () {
      expect(beuiCasinoFloor2(2.999), 2.99);
      expect(beuiCasinoFloor2(1.239), 1.23);
    });

    test('keeps 2.3 from flooring to 2.29 on float noise', () {
      expect(beuiCasinoFloor2(2.3), 2.3);
      expect(beuiCasinoFloor2(0.1 + 0.2), 0.3);
    });
  });

  group('multiplier format', () {
    test('two decimals under 10,000', () {
      expect(beuiCasinoFormatMultiplier(2.5), '2.50×');
      expect(beuiCasinoFormatMultiplier(9999.99), '9999.99×');
    });

    test('truncates compact values, never rounds up', () {
      expect(beuiCasinoFormatMultiplier(10960), '10.9K×');
      expect(beuiCasinoFormatMultiplier(12500), '12.5K×');
    });

    test('shows huge multipliers in scientific form', () {
      expect(beuiCasinoFormatMultiplier(1e100), '1e100×');
      expect(beuiCasinoFormatMultiplier(1.4e20), '1.4e20×');
    });

    test('short labels drop trailing zeros', () {
      expect(beuiCasinoFormatShort(2), '2×');
      expect(beuiCasinoFormatShort(1.5), '1.5×');
      expect(beuiCasinoFormatShort(1.25), '1.25×');
      expect(beuiCasinoFormatShort(1200), '1.2K×');
    });
  });

  group('heat', () {
    test('cool under 2, warm to 10, hot beyond', () {
      expect(beuiCasinoHeat(1.99), BeuiCasinoHeat.cool);
      expect(beuiCasinoHeat(2), BeuiCasinoHeat.warm);
      expect(beuiCasinoHeat(9.99), BeuiCasinoHeat.warm);
      expect(beuiCasinoHeat(10), BeuiCasinoHeat.hot);
    });

    test('tier colours are green and amber, never violet', () {
      for (final heat in [BeuiCasinoHeat.warm, BeuiCasinoHeat.hot]) {
        for (final brightness in Brightness.values) {
          final color = beuiCasinoHeatText(heat, brightness, Colors.black);
          expect(color.b <= color.g, isTrue, reason: '$heat/$brightness');
        }
      }
    });
  });
}
