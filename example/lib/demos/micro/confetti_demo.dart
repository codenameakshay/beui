import 'package:beui/beui.dart';
import 'package:beui/src/motion/micro/confetti.dart';
import 'package:flutter/widgets.dart';

/// Gallery route for [BeuiConfetti]. Still until a button is pressed.
Widget confettiDemo(BuildContext context) => BeuiConfetti(
  child: Wrap(
    alignment: WrapAlignment.center,
    spacing: 12,
    runSpacing: 12,
    children: [
      Builder(
        builder: (context) => BeuiButton(
          onPressed: () =>
              BeuiConfetti.burst(context, origin: _centreOf(context)),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.party_popper, size: 16),
              SizedBox(width: 8),
              Text('Celebrate'),
            ],
          ),
        ),
      ),
      Builder(
        builder: (context) => BeuiButton(
          variant: BeuiButtonVariant.secondary,
          onPressed: () => BeuiConfetti.burst(
            context,
            origin: _centreOf(context),
            count: 30,
            power: 0.6,
          ),
          child: const Text('Small pop'),
        ),
      ),
    ],
  ),
);

/// The centre of the button that was pressed, in global coordinates, so the
/// burst starts from it as the source does.
Offset? _centreOf(BuildContext context) {
  final box = context.findRenderObject();
  if (box is! RenderBox || !box.hasSize) return null;
  return box.localToGlobal(box.size.center(Offset.zero));
}
