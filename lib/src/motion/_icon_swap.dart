/// Port of `components/agents/icon-swap.tsx`.
///
/// Package-internal. Not exported from `lib/beui.dart`.
library;

import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../tokens/motion.dart';
import '_engine.dart';
import 'micro/_micro_button.dart';

/// Crossfades one status icon into the next with a little scale and a 2px blur,
/// so the change reads as one icon morphing. Reduced motion keeps the fade.
class BeuiIconSwap extends StatelessWidget {
  /// Creates a swap showing [child] for [id].
  const BeuiIconSwap({required this.id, required this.child, super.key});

  /// Changes whenever the icon should change.
  final Object id;

  /// The icon.
  final Widget child;

  static const _fade = CurvedMotion(
    Duration(milliseconds: 120),
    Curves.easeInOut,
  );

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final icon = child;
    return MicroSwitch(
      id: id,
      enter: reduce ? _fade : beuiSpringSwap,
      exit: reduce ? _fade : beuiSpringSwap,
      face: (p) {
        final faded = Opacity(opacity: p.clamp(0.0, 1.0), child: icon);
        if (reduce) return faded;
        final sigma = beuiBlurSigma(2 * (1 - p).clamp(0.0, 1.0));
        return Transform.scale(
          scale: 0.6 + 0.4 * p,
          child: ImageFiltered(
            enabled: sigma > 0.01,
            imageFilter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
            child: faded,
          ),
        );
      },
    );
  }
}
