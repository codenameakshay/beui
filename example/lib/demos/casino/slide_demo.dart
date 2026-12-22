// ignore_for_file: implementation_imports (BeuiSlideGame is not in the barrel yet)
// The Slide gallery route, matching components/previews/casino/slide-game.preview.tsx.
// BeuiSlideGame is not in the barrel yet, so this imports it from its source
// file; the barrel export is listed in the lane report.
import 'package:beui/src/motion/casino/slide_game.dart';
import 'package:beui/beui.dart';
import 'package:flutter/material.dart';

/// Gallery route for [BeuiSlideGame].
Widget slideDemo(BuildContext context) => const SlideDemo();

/// The Slide game with the session profit the preview shows above it.
class SlideDemo extends StatefulWidget {
  /// Creates the demo.
  const SlideDemo({super.key});

  @override
  State<SlideDemo> createState() => _SlideDemoState();
}

class _SlideDemoState extends State<SlideDemo> {
  double _profit = 0;

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final sign = _profit >= 0 ? '+' : '−';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text.rich(
          TextSpan(
            text: 'Session profit  ',
            children: [
              TextSpan(
                text: '$sign\$${_profit.abs().toStringAsFixed(2)}',
                style: TextStyle(
                  color: colors.foreground,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          style: TextStyle(
            color: colors.mutedForeground,
            fontSize: 14,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 12),
        BeuiSlideGame(
          onResult: (result, target, bet) {
            if (!mounted) return;
            setState(() {
              _profit += result >= target ? bet * (target - 1) : -bet;
            });
          },
        ),
      ],
    );
  }
}
