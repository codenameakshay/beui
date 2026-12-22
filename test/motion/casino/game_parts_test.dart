import 'package:beui/src/motion/casino/_game_parts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('floor2', () {
    test('floors, never rounds up', () {
      expect(floor2(2.999), 2.99);
      expect(floor2(1.239), 1.23);
    });

    test('keeps 2.3 from flooring to 2.29 on float noise', () {
      expect(floor2(2.3), 2.3);
      expect(floor2(0.1 + 0.2), 0.3);
    });
  });

  group('multiplier format', () {
    test('two decimals under 10,000', () {
      expect(casinoFormatMultiplier(2.5), '2.50×');
      expect(casinoFormatMultiplier(9999.99), '9999.99×');
    });

    test('truncates compact values, never rounds up', () {
      expect(casinoFormatMultiplier(10960), '10.9K×');
      expect(casinoFormatMultiplier(12500), '12.5K×');
    });

    test('shows huge multipliers in scientific form', () {
      expect(casinoFormatMultiplier(1e100), '1e100×');
      expect(casinoFormatMultiplier(1.4e20), '1.4e20×');
    });

    test('short labels drop trailing zeros', () {
      expect(casinoFormatShort(2), '2×');
      expect(casinoFormatShort(1.5), '1.5×');
      expect(casinoFormatShort(1.25), '1.25×');
      expect(casinoFormatShort(1200), '1.2K×');
    });
  });

  group('heat', () {
    test('cool under 2, warm to 10, hot beyond', () {
      expect(casinoHeat(1.99), BeuiCasinoHeat.cool);
      expect(casinoHeat(2), BeuiCasinoHeat.warm);
      expect(casinoHeat(9.99), BeuiCasinoHeat.warm);
      expect(casinoHeat(10), BeuiCasinoHeat.hot);
    });

    test('tier colours are green and amber, never violet', () {
      for (final heat in [BeuiCasinoHeat.warm, BeuiCasinoHeat.hot]) {
        for (final brightness in Brightness.values) {
          final color = casinoHeatText(heat, brightness, Colors.black);
          expect(color.b <= color.g, isTrue, reason: '$heat/$brightness');
        }
      }
    });
  });
}
