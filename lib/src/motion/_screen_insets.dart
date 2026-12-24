/// The on-screen keyboard and the home indicator, as the whole screen sees them.
///
/// Package-internal. Not exported from `lib/beui.dart`.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Rebuilds [builder] with the space the keyboard and the bottom safe area take
/// from the bottom of the screen.
///
/// A sheet or a modal is drawn over the whole screen, but reads its
/// [MediaQuery] from the place in the page that opened it. A `Scaffold` around
/// that place takes the keyboard inset out of it, and one with a bottom bar the
/// safe area too, as it has already made room for its own body. So this also
/// asks the view, and follows its metrics.
class BeuiScreenInsets extends StatefulWidget {
  /// Creates the builder.
  const BeuiScreenInsets({required this.builder, super.key});

  /// Builds with the height of the keyboard and of the bottom safe area.
  final Widget Function(
    BuildContext context,
    double keyboard,
    double safeBottom,
  )
  builder;

  @override
  State<BeuiScreenInsets> createState() => _BeuiScreenInsetsState();
}

class _BeuiScreenInsetsState extends State<BeuiScreenInsets>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeMetrics() => setState(() {});

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final view = View.of(context);
    double logical(double physical) => physical / view.devicePixelRatio;
    return widget.builder(
      context,
      math.max(
        MediaQuery.viewInsetsOf(context).bottom,
        logical(view.viewInsets.bottom),
      ),
      math.max(
        MediaQuery.paddingOf(context).bottom,
        logical(view.padding.bottom),
      ),
    );
  }
}
