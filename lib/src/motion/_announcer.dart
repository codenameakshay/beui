/// Speaks a status change to screen readers without taking any space.
///
/// Package-internal. Not exported from `lib/beui.dart`.
library;

import 'package:flutter/widgets.dart';

/// A polite live region, the port of the source's `sr-only` spans.
///
/// Announces [message] each time it changes; an empty one is silent. It takes
/// no room in the layout. Flutter drops semantics nodes with an empty
/// rectangle, so a live region around `SizedBox.shrink()` never speaks: this
/// one keeps a single invisible pixel.
class BeuiAnnouncer extends StatelessWidget {
  /// Creates an announcer for [message].
  const BeuiAnnouncer(this.message, {super.key});

  /// What to say. Empty says nothing.
  final String message;

  @override
  Widget build(BuildContext context) {
    if (message.isEmpty) return const SizedBox.shrink();
    return SizedBox.shrink(
      child: OverflowBox(
        minWidth: 1,
        maxWidth: 1,
        minHeight: 1,
        maxHeight: 1,
        child: Semantics(
          container: true,
          liveRegion: true,
          label: message,
          child: const SizedBox.square(dimension: 1),
        ),
      ),
    );
  }
}
