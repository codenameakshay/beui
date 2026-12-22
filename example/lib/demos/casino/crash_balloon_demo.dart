import 'package:beui/src/motion/casino/_game_parts.dart';
import 'package:beui/src/motion/casino/crash_balloon.dart';
import 'package:beui/src/theme/beui_colors.dart';
import 'package:flutter/material.dart';

/// Gallery route for [BeuiCrashBalloon].
Widget crashBalloonDemo(BuildContext context) => const CrashBalloonDemo();

/// Gallery preview of the Crash game and its best-cash-out counter, matching
/// components/previews/casino/crash.preview.tsx.
class CrashBalloonDemo extends StatefulWidget {
  const CrashBalloonDemo({super.key});

  @override
  State<CrashBalloonDemo> createState() => _CrashBalloonDemoState();
}

class _CrashBalloonDemoState extends State<CrashBalloonDemo> {
  double _best = 0;

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text.rich(
          TextSpan(
            text: 'Best cash out  ',
            children: [
              TextSpan(
                text: beuiCasinoFormatMultiplier(_best),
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
        BeuiCrashBalloon(
          onCashOut: (multiplier) {
            if (!mounted) return;
            setState(() => _best = _best > multiplier ? _best : multiplier);
          },
        ),
      ],
    );
  }
}
