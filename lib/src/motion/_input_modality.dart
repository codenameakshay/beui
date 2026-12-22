/// Whether the last thing the user touched was the keyboard.
///
/// Package-internal. Not exported from `lib/beui.dart`.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

/// Tells focus that came from the keyboard apart from focus that a widget moved
/// after a press, the way `:focus-visible` does in a browser. Flutter's own
/// highlight mode counts a mouse as a keyboard, so it cannot.
///
/// Widgets call [attach] in `initState` and [detach] in `dispose`. It listens
/// only while something is attached.
abstract final class BeuiInputModality {
  static int _clients = 0;

  /// True after a key press, false after a pointer press. Starts true, so focus
  /// moved before any input is shown.
  static final ValueNotifier<bool> keyboard = ValueNotifier<bool>(true);

  /// Starts listening for the first client.
  static void attach() {
    if (_clients++ > 0) return;
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  /// Stops listening after the last client.
  static void detach() {
    if (--_clients > 0) return;
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    HardwareKeyboard.instance.removeHandler(_onKey);
    keyboard.value = true;
  }

  static void _onPointer(PointerEvent event) {
    if (event is PointerDownEvent) keyboard.value = false;
  }

  static bool _onKey(KeyEvent event) {
    if (event is KeyDownEvent) keyboard.value = true;
    return false;
  }
}
