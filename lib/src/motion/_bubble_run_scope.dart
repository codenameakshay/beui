/// Whether a message bubble continues a run from the same speaker.
///
/// Package-internal. Not exported from `lib/beui.dart`. Set by the bubble group
/// and the message group, read by the bubble content when it picks its corners.
library;

import 'package:flutter/widgets.dart';

/// Marks a bubble as following one from the same speaker, so its top corner on
/// that side tightens and the run reads as one turn.
class BubbleRunScope extends InheritedWidget {
  /// Creates a run scope for [child].
  const BubbleRunScope({
    required this.followsSame,
    required super.child,
    super.key,
  });

  /// Whether the bubble below follows one from the same speaker.
  final bool followsSame;

  /// The nearest scope's answer, or false when there is none.
  static bool of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<BubbleRunScope>()
          ?.followsSame ??
      false;

  @override
  bool updateShouldNotify(BubbleRunScope oldWidget) =>
      followsSame != oldWidget.followsSame;
}
