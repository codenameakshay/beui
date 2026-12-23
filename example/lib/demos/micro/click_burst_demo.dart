import 'package:beui/beui.dart';
// The preview draws its own tick, from the source's path data.
// ignore: implementation_imports
import 'package:beui/src/motion/_svg_path.dart';
import 'package:flutter/widgets.dart';

/// Gallery route for [BeuiClickBurst]. Click to tick; the burst fires on the
/// tick, not on the untick.
Widget clickBurstDemo(BuildContext context) => const _ClickBurstDemo();

class _ClickBurstDemo extends StatefulWidget {
  const _ClickBurstDemo();

  @override
  State<_ClickBurstDemo> createState() => _ClickBurstDemoState();
}

class _ClickBurstDemoState extends State<_ClickBurstDemo> {
  bool _done = false;

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Bursts when it is ticked, not when it is unticked.
        BeuiClickBurst(
          enabled: !_done,
          origin: BeuiBurstOrigin.center,
          count: 14,
          spread: 44,
          child: MergeSemantics(
            child: Semantics(
              checked: _done,
              label: 'Done',
              child: GestureDetector(
                onTap: () => setState(() => _done = !_done),
                child: Container(
                  width: 56,
                  height: 56,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _done ? const Color(0xFF10B981) : null,
                    border: Border.all(
                      color: _done ? const Color(0xFF10B981) : colors.border,
                      width: 1,
                    ),
                  ),
                  child: CustomPaint(
                    size: const Size.square(24),
                    painter: _TickPainter(
                      done: _done,
                      muted: colors.mutedForeground,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          _done ? 'Click to undo' : 'Click to tick',
          style: TextStyle(fontSize: 12, color: colors.mutedForeground),
        ),
      ],
    );
  }
}

/// The tick: a 24-unit path, white on the filled circle and muted otherwise.
class _TickPainter extends CustomPainter {
  const _TickPainter({required this.done, required this.muted});

  final bool done;
  final Color muted;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    canvas.drawPath(
      beuiSvgPath('M5 12.5l4.5 4.5L19 7.5'),
      Paint()
        ..color = done ? const Color(0xFFFFFFFF) : muted
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_TickPainter oldDelegate) =>
      oldDelegate.done != done || oldDelegate.muted != muted;
}
