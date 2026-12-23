/// Plays the icon swap only while a status change is on screen.
///
/// Package-internal. Not exported from `lib/beui.dart`.
library;

import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '_icon_swap.dart';

/// How long after a change the swap stays mounted. The swap spring settles in
/// about half a second, so this leaves room for the slowest frame.
const Duration _swapWindow = Duration(milliseconds: 800);

/// A [BeuiIconSwap] that is only in the tree while [id] is changing.
///
/// [BeuiIconSwap] keeps an opacity, a scale and a blur layer mounted at rest.
/// A transcript holds hundreds of settled rows, so a status icon must not
/// carry those layers once it has settled. This swaps for a short window after
/// each change and then shows [child] bare.
///
/// The swap needs the outgoing icon to be mounted when the new one arrives, so
/// a change first mounts the old id for one frame and moves to the new id
/// after it.
class BeuiTransientIconSwap extends StatefulWidget {
  /// Creates a transient swap showing [child] for [id].
  const BeuiTransientIconSwap({
    required this.id,
    required this.child,
    super.key,
  });

  /// Changes whenever the icon should change.
  final Object id;

  /// The icon.
  final Widget child;

  @override
  State<BeuiTransientIconSwap> createState() => _BeuiTransientIconSwapState();
}

class _BeuiTransientIconSwapState extends State<BeuiTransientIconSwap> {
  Timer? _settle;
  bool _swapping = false;
  late Object _shownId = widget.id;
  late Widget _shownChild = widget.child;

  @override
  void didUpdateWidget(BeuiTransientIconSwap old) {
    super.didUpdateWidget(old);
    if (widget.id == old.id) return;
    if (!_swapping) {
      // Mount the outgoing icon first, so the swap has something to fade out.
      _shownId = old.id;
      _shownChild = old.child;
    }
    _swapping = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _shownId = widget.id;
        _shownChild = widget.child;
      });
    });
    _settle?.cancel();
    _settle = Timer(_swapWindow, () {
      if (mounted) setState(() => _swapping = false);
    });
  }

  @override
  void dispose() {
    _settle?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_swapping) return widget.child;
    return BeuiIconSwap(id: _shownId, child: _shownChild);
  }
}
