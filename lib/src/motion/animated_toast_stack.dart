import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter, PointerDeviceKind;

import 'package:clock/clock.dart';
import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../locale/beui_locale.dart';
import '../sound/sound_provider.dart';
import '../sound/sounds.dart';
import '../theme/beui_colors.dart';
import '../tokens/icons.dart';
import '../tokens/motion.dart';
import '_engine.dart';
import '_focus_ring.dart';
import '_focusable_detector.dart';
import '_input_modality.dart';
import 'tooltip.dart';

/// English strings for [BeuiAnimatedToastStack]. Override per instance with `labels`, or
/// app-wide with `BeuiLocaleProvider` under the `animatedToastStack` namespace.
const Map<String, String> beuiAnimatedToastStackMessages = {
  'dismiss': 'Dismiss toast',
  'region': 'Notifications',
};

/// Status of a toast — a fixed, exhaustive set mirroring the source
/// `ToastStatus` union. The stack draws its own filled glyph per status;
/// override it per toast with [BeuiToast.icon] or per stack with
/// [BeuiAnimatedToastStack.icons].
enum BeuiToastStatus {
  /// Informationless; shows no icon.
  neutral(LucideIcons.bell),

  /// Informational.
  info(LucideIcons.info),

  /// In progress; spins and never times out.
  loading(LucideIcons.loader_circle),

  /// Completed successfully.
  success(LucideIcons.check),

  /// Needs attention.
  warning(LucideIcons.triangle_alert),

  /// Failed.
  error(LucideIcons.circle_alert);

  const BeuiToastStatus(this.icon);

  /// The closest Lucide glyph, for showing this status outside the stack.
  final IconData icon;
}

/// Where the stack sits and how it grows (source `ToastPosition`).
///
/// In Flutter the consumer positions the widget (an `Align`/`Positioned` in a
/// `Stack`, or an app-level `Overlay` entry) — the analog of the source's
/// default `placement: "static"`; there is no `document.body` portal to reach
/// for; [BeuiToaster] does the positioning for a whole app. The position still
/// matters to the widget itself: the newest toast sits at the anchored edge and
/// older ones tuck behind it, away from that edge.
enum BeuiToastPosition {
  /// Anchored top-left; the stack grows downward.
  topLeft,

  /// Anchored top-center; the stack grows downward.
  topCenter,

  /// Anchored top-right; the stack grows downward.
  topRight,

  /// Anchored bottom-left; the stack grows upward.
  bottomLeft,

  /// Anchored bottom-center; the stack grows upward.
  bottomCenter,

  /// Anchored bottom-right; the stack grows upward.
  bottomRight;

  /// Whether this is a bottom edge position.
  bool get isBottom =>
      this == bottomLeft || this == bottomCenter || this == bottomRight;
}

/// A direction a toast can be swiped away in (source `ToastSwipeDirection`).
enum BeuiToastSwipeDirection {
  /// Toward the top edge.
  top,

  /// Toward the right edge.
  right,

  /// Toward the bottom edge.
  bottom,

  /// Toward the left edge.
  left,
}

/// A button at the end of a toast (source `AnimatedToastAction`).
@immutable
class BeuiToastAction {
  /// Creates a toast action.
  const BeuiToastAction({
    required this.label,
    required this.onPressed,
    this.keepOpen = false,
  });

  /// The button label.
  final String label;

  /// Called with the owning toast when pressed. The toast then closes, unless
  /// [keepOpen] is set.
  final ValueChanged<BeuiToast> onPressed;

  /// Keeps the toast open after a press (the source's `preventDefault()`).
  final bool keepOpen;
}

/// One toast's data (source `AnimatedToast`). Immutable — update a toast by
/// replacing it in the list (or via [BeuiToastController.update]).
@immutable
class BeuiToast {
  /// Creates a toast. [id] must be unique within the stack.
  const BeuiToast({
    required this.id,
    required this.title,
    this.description,
    this.status = BeuiToastStatus.neutral,
    this.icon,
    this.action,
    this.cancel,
    this.content,
    this.duration,
    this.dismissible = true,
    this.closeButton,
    this.richColors,
    this.position,
    this.onDismiss,
    this.onAutoClose,
  });

  /// Unique identity — drives enter/exit animations across list updates.
  final String id;

  /// Main line, one line that truncates.
  final String title;

  /// Muted second line, up to two lines. Turns the pill into a small card.
  final String? description;

  /// Selects the icon and its color.
  final BeuiToastStatus status;

  /// Icon shown before the title in place of the status glyph.
  final Widget? icon;

  /// Pill button at the end, such as Undo.
  final BeuiToastAction? action;

  /// Quiet button before the action, such as Cancel. It always closes.
  final BeuiToastAction? cancel;

  /// Your own content in place of the built-in pill (source `jsx`).
  final Widget? content;

  /// Auto-dismiss timeout, used by [BeuiToastController]. `null` means the
  /// controller default; [Duration.zero] or less means sticky (never
  /// auto-dismissed). A loading toast never times out.
  final Duration? duration;

  /// Whether the toast can be swiped or closed by hand.
  final bool dismissible;

  /// Shows a close button. `null` follows the stack.
  final bool? closeButton;

  /// Tints the toast in its status color. `null` follows the stack.
  final bool? richColors;

  /// Edge for this toast; [BeuiToaster] shows it in its own stack there.
  final BeuiToastPosition? position;

  /// Called when someone closes the toast: close button, swipe, action, cancel.
  final ValueChanged<BeuiToast>? onDismiss;

  /// Called when the toast closes because its time ran out.
  final ValueChanged<BeuiToast>? onAutoClose;

  /// Copies with the given fields replaced. `null` arguments keep the current
  /// value (fields cannot be cleared through this — construct a new [BeuiToast]
  /// for that).
  BeuiToast copyWith({
    String? title,
    String? description,
    BeuiToastStatus? status,
    Widget? icon,
    BeuiToastAction? action,
    BeuiToastAction? cancel,
    Widget? content,
    Duration? duration,
    bool? dismissible,
    bool? closeButton,
    bool? richColors,
    BeuiToastPosition? position,
    ValueChanged<BeuiToast>? onDismiss,
    ValueChanged<BeuiToast>? onAutoClose,
  }) => BeuiToast(
    id: id,
    title: title ?? this.title,
    description: description ?? this.description,
    status: status ?? this.status,
    icon: icon ?? this.icon,
    action: action ?? this.action,
    cancel: cancel ?? this.cancel,
    content: content ?? this.content,
    duration: duration ?? this.duration,
    dismissible: dismissible ?? this.dismissible,
    closeButton: closeButton ?? this.closeButton,
    richColors: richColors ?? this.richColors,
    position: position ?? this.position,
    onDismiss: onDismiss ?? this.onDismiss,
    onAutoClose: onAutoClose ?? this.onAutoClose,
  );
}

class _Countdown {
  _Countdown(this.remaining);

  Duration remaining;
  DateTime? startedAt;
  Timer? timer;
}

/// The app-wide toasts shown by a [BeuiToaster] without its own controller —
/// the source's global `toast()`.
///
/// ```dart
/// beuiToast.success('Changes saved');
/// ```
final BeuiToastController beuiToast = BeuiToastController();

/// Owns a toast list with auto-dismiss timers — the port of the source's
/// `useAnimatedToastStack` hook and its `toast()` store. Hand it to a
/// [BeuiToaster], or listen to it and feed [toasts] to a
/// [BeuiAnimatedToastStack] yourself:
///
/// ```dart
/// final toasts = BeuiToastController();
/// toasts.show(title: 'Saved', status: BeuiToastStatus.success);
/// // ...
/// ListenableBuilder(
///   listenable: toasts,
///   builder: (context, _) => BeuiAnimatedToastStack(
///     toasts: toasts.toasts,
///     onDismiss: toasts.dismiss,
///     onPause: toasts.pause,
///     onResume: toasts.resume,
///   ),
/// )
/// ```
class BeuiToastController extends ChangeNotifier {
  /// Creates a controller. [defaultDuration] mirrors the source's 4000ms;
  /// [limit], when set, keeps only the newest N toasts.
  BeuiToastController({
    this.defaultDuration = const Duration(milliseconds: 4000),
    this.limit,
  });

  /// Auto-dismiss timeout applied when a toast has no [BeuiToast.duration].
  final Duration defaultDuration;

  /// Maximum retained toasts; older ones are dropped (source `slice(-limit)`).
  final int? limit;

  final List<BeuiToast> _toasts = [];
  final Map<String, _Countdown> _countdowns = {};
  int _seed = 0;
  bool _paused = false;
  bool _disposed = false;

  /// The live toasts, oldest first.
  List<BeuiToast> get toasts => List.unmodifiable(_toasts);

  /// Adds a toast and returns its id. When [id] is already showing, that toast
  /// is replaced in place and keeps its countdown, unless [duration] is given
  /// or it just stopped loading.
  String show({
    required String title,
    String? description,
    BeuiToastStatus status = BeuiToastStatus.neutral,
    Widget? icon,
    BeuiToastAction? action,
    BeuiToastAction? cancel,
    Widget? content,
    Duration? duration,
    bool dismissible = true,
    bool? closeButton,
    bool? richColors,
    BeuiToastPosition? position,
    ValueChanged<BeuiToast>? onDismiss,
    ValueChanged<BeuiToast>? onAutoClose,
    String? id,
  }) {
    final toastId = id ?? nextId();
    final index = _toasts.indexWhere((t) => t.id == toastId);
    final toast = BeuiToast(
      id: toastId,
      title: title,
      description: description,
      status: status,
      icon: icon,
      action: action,
      cancel: cancel,
      content: content,
      duration: duration ?? (index < 0 ? null : _toasts[index].duration),
      dismissible: dismissible,
      closeButton: closeButton,
      richColors: richColors,
      position: position,
      onDismiss: onDismiss,
      onAutoClose: onAutoClose,
    );
    if (index >= 0) {
      _replace(index, toast, restart: duration != null);
      return toastId;
    }
    _toasts.add(toast);
    if (limit case final limit?) {
      while (_toasts.length > math.max(1, limit)) {
        _cancel(_toasts.removeAt(0).id);
      }
    }
    _arm(toast);
    notifyListeners();
    return toastId;
  }

  /// A fresh toast id, for building content that needs to know its own.
  String nextId() => 'beui-toast-${_seed++}';

  /// Shows a toast with no icon.
  String message(String title, {String? description, String? id}) =>
      show(title: title, description: description, id: id);

  /// Shows a success toast.
  String success(String title, {String? description, String? id}) => show(
    title: title,
    description: description,
    status: BeuiToastStatus.success,
    id: id,
  );

  /// Shows an informational toast.
  String info(String title, {String? description, String? id}) => show(
    title: title,
    description: description,
    status: BeuiToastStatus.info,
    id: id,
  );

  /// Shows a warning toast.
  String warning(String title, {String? description, String? id}) => show(
    title: title,
    description: description,
    status: BeuiToastStatus.warning,
    id: id,
  );

  /// Shows an error toast.
  String error(String title, {String? description, String? id}) => show(
    title: title,
    description: description,
    status: BeuiToastStatus.error,
    id: id,
  );

  /// Shows a toast that spins and never times out; [update] it by id when the
  /// work is done.
  String loading(String title, {String? description, String? id}) => show(
    title: title,
    description: description,
    status: BeuiToastStatus.loading,
    id: id,
  );

  /// Shows your own content in place of the built-in pill.
  String custom(
    Widget Function(String id) builder, {
    Duration? duration,
    bool dismissible = true,
    String? id,
  }) {
    final toastId = id ?? nextId();
    return show(
      id: toastId,
      title: '',
      content: builder(toastId),
      duration: duration,
      dismissible: dismissible,
    );
  }

  /// Shows [loading] while [work] runs, then turns that toast into [success] or
  /// [error]. An outcome without a title just closes the loading toast.
  ///
  /// Returns the toast's id. Await [work] itself for its result; a failure is
  /// shown here, and still reaches your own `await`.
  String promise<T>(
    Future<T> work, {
    String? loading,
    String Function(T value)? success,
    String Function(Object error)? error,
    String? description,
    Duration? duration,
  }) {
    final id = nextId();
    if (loading != null) {
      show(
        id: id,
        title: loading,
        description: description,
        status: BeuiToastStatus.loading,
      );
    }
    void settle(BeuiToastStatus status, String? title) {
      if (_disposed) return;
      // Closed by hand while the work ran: the result still shows, as it does
      // in the source.
      if (title == null) {
        dismiss(id);
      } else {
        show(
          id: id,
          title: title,
          description: description,
          status: status,
          duration: duration,
        );
      }
    }

    work.then(
      (value) => settle(BeuiToastStatus.success, success?.call(value)),
      onError: (Object reason) =>
          settle(BeuiToastStatus.error, error?.call(reason)),
    );
    return id;
  }

  /// Patches the toast with [id]. Passing [duration] re-arms its auto-dismiss
  /// timer, and so does leaving [BeuiToastStatus.loading].
  void update(
    String id, {
    String? title,
    String? description,
    BeuiToastStatus? status,
    Widget? icon,
    BeuiToastAction? action,
    BeuiToastAction? cancel,
    Duration? duration,
    bool? dismissible,
    bool? closeButton,
    bool? richColors,
  }) {
    final index = _toasts.indexWhere((t) => t.id == id);
    if (index < 0) return;
    _replace(
      index,
      _toasts[index].copyWith(
        title: title,
        description: description,
        status: status,
        icon: icon,
        action: action,
        cancel: cancel,
        duration: duration,
        dismissible: dismissible,
        closeButton: closeButton,
        richColors: richColors,
      ),
      restart: duration != null,
    );
  }

  void _replace(int index, BeuiToast next, {required bool restart}) {
    final wasLoading = _toasts[index].status == BeuiToastStatus.loading;
    final isLoading = next.status == BeuiToastStatus.loading;
    _toasts[index] = next;
    if (restart || wasLoading != isLoading) _arm(next);
    notifyListeners();
  }

  /// Removes the toast with [id]. Safe to call for unknown ids.
  void dismiss(String id) {
    _cancel(id);
    final before = _toasts.length;
    _toasts.removeWhere((t) => t.id == id);
    if (_toasts.length != before) notifyListeners();
  }

  /// Removes every toast.
  void clear() {
    for (final id in _countdowns.keys.toList()) {
      _cancel(id);
    }
    if (_toasts.isNotEmpty) {
      _toasts.clear();
      notifyListeners();
    }
  }

  /// Holds every countdown where it is, such as while someone reads the stack.
  void pause() {
    if (_paused) return;
    _paused = true;
    for (final countdown in _countdowns.values) {
      final startedAt = countdown.startedAt;
      if (startedAt == null) continue;
      countdown.timer?.cancel();
      countdown.timer = null;
      final left = countdown.remaining - clock.now().difference(startedAt);
      countdown
        ..remaining = left < Duration.zero ? Duration.zero : left
        ..startedAt = null;
    }
  }

  /// Runs the countdowns again from where [pause] left them.
  void resume() {
    if (!_paused) return;
    _paused = false;
    if (_disposed) return;
    _countdowns.forEach(_run);
  }

  void _arm(BeuiToast toast) {
    _cancel(toast.id);
    if (toast.status == BeuiToastStatus.loading) return;
    final duration = toast.duration ?? defaultDuration;
    if (duration <= Duration.zero) return; // sticky
    final countdown = _countdowns[toast.id] = _Countdown(duration);
    if (!_paused) _run(toast.id, countdown);
  }

  void _run(String id, _Countdown countdown) {
    countdown
      ..startedAt = clock.now()
      ..timer = Timer(countdown.remaining, () {
        _countdowns.remove(id);
        // The toast as it is when time runs out, not as it was at the start.
        for (final toast in _toasts) {
          if (toast.id != id) continue;
          toast.onAutoClose?.call(toast);
          break;
        }
        if (!_disposed) dismiss(id);
      });
  }

  void _cancel(String id) => _countdowns.remove(id)?.timer?.cancel();

  @override
  void dispose() {
    _disposed = true;
    for (final countdown in _countdowns.values) {
      countdown.timer?.cancel();
    }
    _countdowns.clear();
    super.dispose();
  }
}

// Older toasts tuck behind the newest: each one 6px further back and 5% smaller.
const double _tuck = 6;
const double _shrink = 0.05;
// Back layers drawn behind the newest toast while the stack is closed.
const int _backLayers = 2;
// Toasts rise this far as they arrive and drop it again as they leave.
const double _rise = 8;
// Closing waits a beat, so crossing the gap between two toasts never folds the
// list.
const _collapseDelay = Duration(milliseconds: 120);
const _enter = CurvedMotion(Duration(milliseconds: 220), beuiEaseOut);
const _exit = CurvedMotion(Duration(milliseconds: 160), beuiEaseOut);
const _fade = CurvedMotion(Duration(milliseconds: 120), beuiEaseOut);
// Framer's default spring for a drag released past its constraints.
const _dragReturn = SpringMotion(
  SpringDescription(mass: 1, stiffness: 200, damping: 40),
);
// A swipe this far (px) or this fast (px/s) dismisses.
const double _swipeDistance = 48;
const double _swipeSpeed = 500;
const double _phone = 640;

/// A stack of toasts: compact pills that tuck behind the newest one and fan out
/// into a list while someone reads them — the Flutter port of beUI's
/// `AnimatedToastStack`.
///
/// Controlled: the consumer owns [toasts] (typically via [BeuiToastController])
/// and reacts to [onDismiss]. For app-wide toasts use [BeuiToaster], which wires
/// all of this up.
///
/// The stack opens while hovered or focused, or after a tap on a touch screen.
/// [onPause] and [onResume] report that, so countdowns can hold.
///
/// Reduced motion keeps the opacity fades and drops the movement around them;
/// a toast still follows the finger that swipes it.
class BeuiAnimatedToastStack extends StatefulWidget {
  /// Creates a toast stack.
  const BeuiAnimatedToastStack({
    required this.toasts,
    this.onDismiss,
    this.position = BeuiToastPosition.bottomCenter,
    this.maxVisible = 3,
    this.maxWidth = 360,
    this.expand = false,
    this.gap = 8,
    this.closeButton = false,
    this.richColors = false,
    this.swipeDirections,
    this.hotkey = const SingleActivator(LogicalKeyboardKey.keyT, alt: true),
    this.icons,
    this.toastBuilder,
    this.labels,
    this.sound = false,
    this.onPause,
    this.onResume,
    super.key,
  });

  /// The toasts, oldest first (source `toasts`).
  final List<BeuiToast> toasts;

  /// Called with a toast id when it is closed by hand: the close button, a
  /// swipe, the action or cancel. The consumer removes it from [toasts].
  /// Without this, toasts are not dismissible by the user.
  final ValueChanged<String>? onDismiss;

  /// The edge the stack anchors to; see [BeuiToastPosition].
  final BeuiToastPosition position;

  /// How many of the newest toasts the stack holds (source `maxVisible`).
  final int maxVisible;

  /// Stack width, the widest a toast gets (source `22.5rem` = 360). The stack
  /// keeps this width, so nothing re-centers as toasts come and go.
  final double maxWidth;

  /// Shows the toasts as an open list all the time.
  final bool expand;

  /// Space between toasts in the open list.
  final double gap;

  /// Shows a close button on every toast. A toast's own value wins.
  final bool closeButton;

  /// Tints each toast in its status color. A toast's own value wins.
  final bool richColors;

  /// Directions a toast can be swiped away in. Defaults to left, right and
  /// toward the stack's edge.
  final Set<BeuiToastSwipeDirection>? swipeDirections;

  /// Moves focus to the stack and opens it. Null turns it off.
  final ShortcutActivator? hotkey;

  /// Per-status icon overrides for the whole stack (source `icons`).
  final Map<BeuiToastStatus, Widget>? icons;

  /// Replaces a toast's whole body, surface included (source `renderToast`).
  /// The enter, exit and swipe motion still applies.
  final Widget Function(BuildContext context, BeuiToast toast)? toastBuilder;

  /// Overrides for the built-in strings: `dismiss` and `region`. Translate the
  /// whole app with a [BeuiLocaleProvider] under `animatedToastStack`.
  final Map<String, String>? labels;

  /// Plays a sound for each new toast or settled status, one per update with
  /// errors first.
  final bool sound;

  /// Called when someone starts reading the stack.
  final VoidCallback? onPause;

  /// Called when they stop.
  final VoidCallback? onResume;

  @override
  State<BeuiAnimatedToastStack> createState() => _BeuiAnimatedToastStackState();
}

@immutable
class _Pose {
  const _Pose({this.opacity = 1, this.offset = Offset.zero, this.scale = 1});

  static const rest = _Pose();

  final double opacity;
  final Offset offset;
  final double scale;

  _Pose shifted(Offset by) =>
      _Pose(opacity: opacity, offset: offset + by, scale: scale);

  static _Pose lerp(_Pose a, _Pose b, double t) => _Pose(
    opacity: a.opacity + (b.opacity - a.opacity) * t,
    offset: Offset.lerp(a.offset, b.offset, t)!,
    scale: a.scale + (b.scale - a.scale) * t,
  );
}

class _Entry {
  _Entry(this.toast, {this.initial});

  BeuiToast toast;

  /// Where it animates in from; null when it was there from the start.
  final _Pose? initial;

  /// Where it leaves to; null while it is shown.
  _Pose? leaving;
}

class _BeuiAnimatedToastStackState extends State<BeuiAnimatedToastStack>
    with BeuiInputModalityAware {
  /// Shown toasts oldest first, plus the ones still playing their exit.
  List<_Entry> _entries = [];
  Set<String> _known = {};
  final FocusNode _focus = FocusNode(debugLabel: 'BeuiAnimatedToastStack');
  Timer? _collapse;
  bool _hovered = false;
  bool _focused = false;
  bool _tapped = false;
  bool _reported = false;
  bool _focusVisible = false;

  bool get _reading =>
      (_hovered || _focused || _tapped) && widget.toasts.isNotEmpty;
  bool get _open => (widget.expand || _reading) && widget.toasts.isNotEmpty;
  // +1 when the stack grows up from the bottom edge, -1 when it hangs from the
  // top.
  double get _edge => widget.position.isBottom ? 1 : -1;

  List<BeuiToast> get _visible {
    final keep = math.max(1, widget.maxVisible);
    final toasts = widget.toasts;
    return toasts.length > keep ? toasts.sublist(toasts.length - keep) : toasts;
  }

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
    _sync(first: true);
  }

  @override
  void didUpdateWidget(BeuiAnimatedToastStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    _playSound(oldWidget.toasts);
    if (widget.toasts.isEmpty) {
      // With nothing left to read the stack closes, so the next toast arrives
      // into a closed stack and its countdown runs.
      _collapse?.cancel();
      _hovered = false;
      _tapped = false;
    }
    _sync();
    _report();
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _collapse?.cancel();
    _focus.dispose();
    super.dispose();
  }

  void _playSound(List<BeuiToast> before) {
    if (!widget.sound) return;
    final previous = {for (final toast in before) toast.id: toast.status};
    var loudest = -1;
    for (final toast in widget.toasts) {
      final old = previous[toast.id];
      if (old == toast.status) continue;
      // A status change only sounds once it settles on a result.
      if (old != null && toast.status == BeuiToastStatus.loading) continue;
      loudest = math.max(loudest, switch (toast.status) {
        BeuiToastStatus.loading => 0,
        BeuiToastStatus.neutral ||
        BeuiToastStatus.info ||
        BeuiToastStatus.warning => 1,
        BeuiToastStatus.success => 2,
        BeuiToastStatus.error => 3,
      });
    }
    switch (loudest) {
      case 3:
        beuiPlaySound(context, BeuiSounds.error);
      case 2:
        beuiPlaySound(context, BeuiSounds.success);
      case 1:
        beuiPlaySound(context, BeuiSounds.notify);
      case 0:
        beuiPlaySound(context, BeuiSounds.pop, volume: 0.6);
    }
  }

  /// Rebuilds [_entries] for the current toasts and open state, giving toasts
  /// that stop showing the exit that explains where they went.
  void _sync({bool first = false}) {
    final visible = _visible;
    final ids = {for (final toast in visible) toast.id};
    final shown = _open || visible.isEmpty ? visible : [visible.last];
    final shownIds = {for (final toast in shown) toast.id};
    final byId = {for (final entry in _entries) entry.toast.id: entry};
    final live = [
      for (final entry in _entries)
        if (entry.leaving == null) entry.toast.id,
    ];

    final leaving = <_Entry>[];
    for (final entry in _entries) {
      final id = entry.toast.id;
      if (shownIds.contains(id)) continue;
      entry.leaving ??= !ids.contains(id)
          // Dismissed or timed out: it drops back the way it came in.
          ? _Pose(opacity: 0, offset: Offset(0, _rise * _edge))
          : live.last == id
          // The front toast steps back for a newer one.
          ? _tucked
          // A row of the open list folds back behind the front.
          : _folded;
      leaving.add(entry);
    }
    _entries = [
      ...leaving,
      for (final (index, toast) in shown.indexed)
        if (byId[toast.id] case final entry?)
          entry
            ..toast = toast
            ..leaving = null
        else
          _Entry(
            toast,
            initial: first
                ? null
                : index < shown.length - 1
                ? _folded
                : _known.contains(toast.id)
                ? _tucked
                : _Pose(opacity: 0, offset: Offset(0, _rise * _edge)),
          ),
    ];
    _known = ids;
  }

  _Pose get _tucked =>
      _Pose(opacity: 0, offset: Offset(0, -_tuck * _edge), scale: 1 - _shrink);
  _Pose get _folded => _Pose(
    opacity: 0,
    offset: Offset(0, _rise * 1.5 * _edge),
    scale: 1 - _shrink,
  );

  void _change(VoidCallback change) {
    if (!mounted) return;
    setState(() {
      change();
      _sync();
    });
    _report();
  }

  void _report() {
    if (_reading == _reported) return;
    _reported = _reading;
    final callback = _reported ? widget.onPause : widget.onResume;
    if (callback == null) return;
    // Closing can come from a rebuild, where a consumer may not set state.
    WidgetsBinding.instance.addPostFrameCallback((_) => callback());
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent || widget.toasts.isEmpty) return false;
    final hotkey = widget.hotkey;
    if (hotkey == null || !hotkey.accepts(event, HardwareKeyboard.instance)) {
      return false;
    }
    _focus.requestFocus();
    return true;
  }

  void _onHover(bool over) {
    _collapse?.cancel();
    if (over) {
      if (!_hovered) _change(() => _hovered = true);
    } else {
      _collapse = Timer(_collapseDelay, () => _change(() => _hovered = false));
    }
  }

  void _escape() {
    _collapse?.cancel();
    FocusManager.instance.primaryFocus?.unfocus();
    _change(() {
      _hovered = false;
      _tapped = false;
    });
  }

  void _close(BeuiToast toast) {
    toast.onDismiss?.call(toast);
    widget.onDismiss?.call(toast.id);
  }

  @override
  Widget build(BuildContext context) {
    final t = BeuiTranslator.of(
      context,
      'animatedToastStack',
      beuiAnimatedToastStackMessages,
      widget.labels,
    );
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final visible = _visible;
    final newest = visible.lastOrNull;
    final hasToasts = newest != null;
    // Your own content has a shape the back layers can't match.
    final custom = widget.toastBuilder != null || newest?.content != null;
    final behind = _open || custom || !hasToasts
        ? 0
        : math.min(visible.length - 1, _backLayers);
    final shownIds = {
      for (final entry in _entries)
        if (entry.leaving == null) entry.toast.id,
    };
    final directions =
        widget.swipeDirections ??
        {
          BeuiToastSwipeDirection.left,
          BeuiToastSwipeDirection.right,
          widget.position.isBottom
              ? BeuiToastSwipeDirection.bottom
              : BeuiToastSwipeDirection.top,
        };

    final list = _ToastList(
      fromBottom: widget.position.isBottom,
      alignment: switch (widget.position) {
        BeuiToastPosition.topLeft || BeuiToastPosition.bottomLeft => 0,
        BeuiToastPosition.topCenter || BeuiToastPosition.bottomCenter => 0.5,
        BeuiToastPosition.topRight || BeuiToastPosition.bottomRight => 1,
      },
      gap: widget.gap,
      reduce: reduce,
      children: [
        for (final entry in _entries)
          _ToastSlot(
            key: ValueKey(entry.toast.id),
            leaving: entry.leaving != null,
            child: _ToastRow(
              entry: entry,
              leaving: entry.leaving,
              behind: entry == _entries.last ? behind : 0,
              edge: _edge,
              directions: directions,
              reduce: reduce,
              richColors: entry.toast.richColors ?? widget.richColors,
              onClose: widget.onDismiss == null || !entry.toast.dismissible
                  ? null
                  : () => _close(entry.toast),
              onHover: _onHover,
              onTouch: () => _change(() => _tapped = !_tapped),
              onExited: () => setState(() => _entries.remove(entry)),
              child: _ToastBody(
                toast: entry.toast,
                closeButton: entry.toast.closeButton ?? widget.closeButton,
                richColors: entry.toast.richColors ?? widget.richColors,
                dismissLabel: t('dismiss'),
                icon: widget.icons?[entry.toast.status],
                builder: widget.toastBuilder,
                onClose: widget.onDismiss == null || !entry.toast.dismissible
                    ? null
                    : () => _close(entry.toast),
              ),
            ),
          ),
      ],
    );

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: widget.maxWidth),
      child: CallbackShortcuts(
        bindings: {
          if (_reading)
            const SingleActivator(LogicalKeyboardKey.escape): _escape,
        },
        child: Focus(
          focusNode: _focus,
          // Reachable from the keyboard even when no toast has a button.
          canRequestFocus: hasToasts,
          skipTraversal: !hasToasts,
          // The region below says it. From here it would be a stop without a
          // name, around the whole app when a toaster wraps it.
          includeSemantics: false,
          onFocusChange: (focused) => _change(() {
            _focused = focused;
            _focusVisible = _focus.hasPrimaryFocus && focusFromKeyboard;
          }),
          child: Semantics(
            container: true,
            explicitChildNodes: true,
            label: hasToasts ? t('region') : null,
            focusable: hasToasts,
            focused: hasToasts ? _focus.hasPrimaryFocus : null,
            child: TapRegion(
              onTapOutside: _tapped
                  ? (_) => _change(() => _tapped = false)
                  : null,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  list,
                  // The closed stack shows one toast, so the ones behind it
                  // still need somewhere to announce their changes from.
                  for (final toast in visible)
                    if (!shownIds.contains(toast.id))
                      Positioned(
                        left: 0,
                        top: 0,
                        width: 1,
                        height: 1,
                        child: IgnorePointer(
                          child: Semantics(
                            key: ValueKey('announce-${toast.id}'),
                            container: true,
                            liveRegion: true,
                            label: [toast.title, ?toast.description].join('. '),
                          ),
                        ),
                      ),
                  Positioned.fill(
                    left: -4,
                    top: -4,
                    right: -4,
                    bottom: -4,
                    child: BeuiFocusRing(
                      focused: _focusVisible && _focused,
                      color: colors.foreground.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(22),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows the toasts of a [BeuiToastController] over [child] — the port of the
/// source's `Toaster`. Put one near the root of your app:
///
/// ```dart
/// MaterialApp(
///   builder: (context, child) => BeuiToaster(child: child!),
/// );
/// // anywhere
/// beuiToast.success('Changes saved');
/// ```
///
/// In `MaterialApp.builder` it sits above every route, so a toast fired from a
/// dialog still shows. A toast with its own [BeuiToast.position] gets its own
/// stack at that edge. Use one controller per toaster to run several.
class BeuiToaster extends StatefulWidget {
  /// Creates a toaster over [child].
  const BeuiToaster({
    required this.child,
    this.controller,
    this.position = BeuiToastPosition.bottomCenter,
    this.offset = const EdgeInsets.all(24),
    this.mobileOffset = const EdgeInsets.all(16),
    this.maxVisible = 3,
    this.expand = false,
    this.gap = 8,
    this.closeButton = false,
    this.richColors = false,
    this.swipeDirections,
    this.hotkey = const SingleActivator(LogicalKeyboardKey.keyT, alt: true),
    this.icons,
    this.toastBuilder,
    this.labels,
    this.sound = false,
    super.key,
  });

  /// The app the toasts show over.
  final Widget child;

  /// The toasts to show. Defaults to the global [beuiToast].
  final BeuiToastController? controller;

  /// Where toasts without their own position show.
  final BeuiToastPosition position;

  /// Space from the edges at 640px and wider, on top of any system inset.
  final EdgeInsets offset;

  /// Space from the edges below 640px, on top of any system inset.
  final EdgeInsets mobileOffset;

  /// See [BeuiAnimatedToastStack.maxVisible].
  final int maxVisible;

  /// See [BeuiAnimatedToastStack.expand].
  final bool expand;

  /// See [BeuiAnimatedToastStack.gap].
  final double gap;

  /// See [BeuiAnimatedToastStack.closeButton].
  final bool closeButton;

  /// See [BeuiAnimatedToastStack.richColors].
  final bool richColors;

  /// See [BeuiAnimatedToastStack.swipeDirections].
  final Set<BeuiToastSwipeDirection>? swipeDirections;

  /// See [BeuiAnimatedToastStack.hotkey]. Only the main stack answers it.
  final ShortcutActivator? hotkey;

  /// See [BeuiAnimatedToastStack.icons].
  final Map<BeuiToastStatus, Widget>? icons;

  /// See [BeuiAnimatedToastStack.toastBuilder].
  final Widget Function(BuildContext context, BeuiToast toast)? toastBuilder;

  /// See [BeuiAnimatedToastStack.labels].
  final Map<String, String>? labels;

  /// See [BeuiAnimatedToastStack.sound].
  final bool sound;

  @override
  State<BeuiToaster> createState() => _BeuiToasterState();
}

class _BeuiToasterState extends State<BeuiToaster> {
  // Every edge that has shown a toast keeps its stack, so the last toast there
  // still plays its exit.
  late final Set<BeuiToastPosition> _edges = {widget.position};
  final Set<BeuiToastPosition> _reading = {};
  late final AppLifecycleListener _lifecycle;
  bool _hidden = false;

  BeuiToastController get _controller => widget.controller ?? beuiToast;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onHide: () {
        _hidden = true;
        _hold();
      },
      onShow: () {
        _hidden = false;
        _hold();
      },
    );
  }

  @override
  void didUpdateWidget(BeuiToaster oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      (oldWidget.controller ?? beuiToast).resume();
      _hold();
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _controller.resume();
    super.dispose();
  }

  void _hold() {
    if (_hidden || _reading.isNotEmpty) {
      _controller.pause();
    } else {
      _controller.resume();
    }
  }

  Widget _stack(BuildContext context, BeuiToastPosition edge) {
    final media = MediaQuery.of(context);
    final offset = media.size.width < _phone
        ? widget.mobileOffset
        : widget.offset;
    return Positioned.fill(
      key: ValueKey(edge),
      child: Padding(
        padding:
            offset +
            EdgeInsets.only(
              left: media.viewPadding.left,
              top: media.viewPadding.top,
              right: media.viewPadding.right,
              bottom: math.max(
                media.viewPadding.bottom,
                media.viewInsets.bottom,
              ),
            ),
        child: Align(
          alignment: switch (edge) {
            BeuiToastPosition.topLeft => Alignment.topLeft,
            BeuiToastPosition.topCenter => Alignment.topCenter,
            BeuiToastPosition.topRight => Alignment.topRight,
            BeuiToastPosition.bottomLeft => Alignment.bottomLeft,
            BeuiToastPosition.bottomCenter => Alignment.bottomCenter,
            BeuiToastPosition.bottomRight => Alignment.bottomRight,
          },
          child: BeuiAnimatedToastStack(
            toasts: [
              for (final toast in _controller.toasts)
                if ((toast.position ?? widget.position) == edge) toast,
            ],
            onDismiss: _controller.dismiss,
            position: edge,
            maxVisible: widget.maxVisible,
            expand: widget.expand,
            gap: widget.gap,
            closeButton: widget.closeButton,
            richColors: widget.richColors,
            swipeDirections: widget.swipeDirections,
            hotkey: edge == widget.position ? widget.hotkey : null,
            icons: widget.icons,
            toastBuilder: widget.toastBuilder,
            labels: widget.labels,
            sound: widget.sound,
            onPause: () {
              if (!mounted) return;
              _reading.add(edge);
              _hold();
            },
            onResume: () {
              if (!mounted) return;
              _reading.remove(edge);
              _hold();
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.passthrough,
      children: [
        widget.child,
        Positioned.fill(
          // In `MaterialApp.builder` there is no Overlay for tooltips and no
          // text style above this point, so the layer brings its own.
          child: Overlay.wrap(
            clipBehavior: Clip.none,
            child: DefaultTextStyle(
              style:
                  Theme.of(context).textTheme.bodyMedium ?? const TextStyle(),
              child: ListenableBuilder(
                listenable: _controller,
                builder: (context, _) {
                  _edges
                    ..add(widget.position)
                    ..addAll([
                      for (final toast in _controller.toasts) ?toast.position,
                    ]);
                  return Stack(
                    children: [
                      for (final edge in _edges) _stack(context, edge),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// One toast, with the stack's back layers behind it when it is in front.
class _ToastRow extends StatefulWidget {
  const _ToastRow({
    required this.entry,
    required this.leaving,
    required this.behind,
    required this.edge,
    required this.directions,
    required this.reduce,
    required this.richColors,
    required this.onClose,
    required this.onHover,
    required this.onTouch,
    required this.onExited,
    required this.child,
  });

  final _Entry entry;
  final _Pose? leaving;
  final int behind;
  final double edge;
  final Set<BeuiToastSwipeDirection> directions;
  final bool reduce;
  final bool richColors;
  final VoidCallback? onClose;
  final ValueChanged<bool> onHover;
  final VoidCallback onTouch;
  final VoidCallback onExited;
  final Widget child;

  @override
  State<_ToastRow> createState() => _ToastRowState();
}

class _ToastRowState extends State<_ToastRow>
    with SingleTickerProviderStateMixin {
  late final SingleMotionController _progress;
  late _Pose _from = widget.entry.initial ?? _Pose.rest;
  _Pose _to = _Pose.rest;
  Offset _drag = Offset.zero;
  bool _dragging = false;
  Offset? _flung;

  _Pose get _pose => _Pose.lerp(_from, _to, _progress.value.clamp(0.0, 1.0));

  @override
  void initState() {
    super.initState();
    final enters = widget.entry.initial != null;
    _progress = SingleMotionController(
      motion: widget.reduce ? _fade : _enter,
      vsync: this,
      initialValue: enters ? 0 : 1,
    );
    if (enters) _progress.animateTo(1);
  }

  @override
  void didUpdateWidget(_ToastRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((widget.leaving == null) == (oldWidget.leaving == null)) return;
    final leaving = widget.leaving;
    if (leaving == null) {
      _flung = null;
      _retarget(_Pose.rest, _enter);
    } else {
      final flung = _flung;
      _retarget(
        flung == null ? leaving : _Pose(opacity: 0, offset: flung),
        _exit,
      );
    }
  }

  void _retarget(_Pose to, Motion motion) {
    _from = _pose;
    _to = to;
    _progress
      ..motion = widget.reduce ? _fade : motion
      ..value = 0;
    _progress.animateTo(1).then((_) {
      if (mounted && widget.leaving != null && _to == to) widget.onExited();
    });
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  // Pulls freely toward a direction that dismisses, barely against one that
  // doesn't.
  Offset get _pull {
    double along(
      double travel,
      BeuiToastSwipeDirection negative,
      BeuiToastSwipeDirection positive,
    ) {
      final towards = travel < 0 ? negative : positive;
      return travel * (widget.directions.contains(towards) ? 0.4 : 0.04);
    }

    return Offset(
      along(
        _drag.dx,
        BeuiToastSwipeDirection.left,
        BeuiToastSwipeDirection.right,
      ),
      along(
        _drag.dy,
        BeuiToastSwipeDirection.top,
        BeuiToastSwipeDirection.bottom,
      ),
    );
  }

  void _dragBy(DragUpdateDetails details) =>
      setState(() => _drag += details.delta);

  void _dragStart(DragStartDetails _) => setState(() {
    _dragging = true;
    _drag = Offset.zero;
  });

  void _dragCancel() {
    // A toast that times out under a resting finger drops its recognizers while
    // it builds, and they call this. There is no drag to undo then.
    if (!_dragging) return;
    setState(() {
      _dragging = false;
      _drag = Offset.zero;
    });
  }

  void _dragEnd(DragEndDetails details, {required bool horizontal}) {
    final travel = horizontal ? _drag.dx : _drag.dy;
    final velocity = details.primaryVelocity ?? 0;
    final sign = travel < 0 ? -1.0 : 1.0;
    final direction = horizontal
        ? (travel < 0
              ? BeuiToastSwipeDirection.left
              : BeuiToastSwipeDirection.right)
        : (travel < 0
              ? BeuiToastSwipeDirection.top
              : BeuiToastSwipeDirection.bottom);
    final dismisses =
        widget.directions.contains(direction) &&
        (travel.abs() >= _swipeDistance || velocity.abs() >= _swipeSpeed);
    if (!dismisses) return _dragCancel();
    // The exit carries on from under the finger.
    setState(() {
      _from = _to = _pose.shifted(_pull);
      _progress.value = 1;
      _drag = Offset.zero;
      _flung = horizontal ? Offset(sign * 120, 0) : Offset(0, sign * 48);
    });
    widget.onClose?.call();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _dragging = false);
      // The consumer kept it: come back.
      if (widget.leaving == null) {
        _flung = null;
        _retarget(_Pose.rest, _enter);
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) {
    final toast = widget.entry.toast;
    final colors = BeuiColors.resolve(context);
    final leaving = widget.leaving != null;
    final horizontal =
        widget.directions.contains(BeuiToastSwipeDirection.left) ||
        widget.directions.contains(BeuiToastSwipeDirection.right);
    final vertical =
        widget.directions.contains(BeuiToastSwipeDirection.top) ||
        widget.directions.contains(BeuiToastSwipeDirection.bottom);
    final swipes = widget.onClose != null && !leaving;
    final fromBottom = widget.edge == 1;

    Widget row = Stack(
      clipBehavior: Clip.none,
      children: [
        // Farthest first, so each layer paints behind the one nearer the front.
        for (var level = _backLayers; level > 0; level--)
          Positioned.fill(
            child: ExcludeSemantics(
              child: IgnorePointer(
                child: SingleMotionBuilder(
                  value: level <= widget.behind ? 1 : 0,
                  motion: widget.reduce
                      ? const CurvedMotion(Duration(milliseconds: 1))
                      : level <= widget.behind
                      ? _enter
                      : _exit,
                  builder: (context, value, child) {
                    final t = value.clamp(0.0, 1.0);
                    if (t == 0) return const SizedBox.shrink();
                    return Opacity(
                      opacity: t * (level == 1 ? 1 : 0.6),
                      child: Transform.translate(
                        offset: Offset(0, -_tuck * level * widget.edge * t),
                        // Scaled from the edge that peeks out, so each layer
                        // shows exactly 6px.
                        child: Transform.scale(
                          scale: 1 - _shrink * level * t,
                          alignment: fromBottom
                              ? Alignment.topCenter
                              : Alignment.bottomCenter,
                          child: child,
                        ),
                      ),
                    );
                  },
                  child: DecoratedBox(
                    decoration: _surface(
                      toast,
                      colors,
                      rich: widget.richColors,
                    ),
                  ),
                ),
              ),
            ),
          ),
        widget.child,
      ],
    );

    row = GestureDetector(
      behavior: HitTestBehavior.deferToChild,
      // Fanning out and swiping are pointer gestures; a screen reader gets the
      // dismiss action below instead.
      excludeFromSemantics: true,
      // `down` counts the slop, as the source's pointer offset does.
      dragStartBehavior: DragStartBehavior.down,
      onTapUp: leaving
          ? null
          : (details) {
              if (details.kind == PointerDeviceKind.touch ||
                  details.kind == PointerDeviceKind.stylus) {
                widget.onTouch();
              }
            },
      onHorizontalDragStart: swipes && horizontal ? _dragStart : null,
      onHorizontalDragUpdate: swipes && horizontal ? _dragBy : null,
      onHorizontalDragEnd: swipes && horizontal
          ? (details) => _dragEnd(details, horizontal: true)
          : null,
      onHorizontalDragCancel: swipes && horizontal ? _dragCancel : null,
      onVerticalDragStart: swipes && vertical ? _dragStart : null,
      onVerticalDragUpdate: swipes && vertical ? _dragBy : null,
      onVerticalDragEnd: swipes && vertical
          ? (details) => _dragEnd(details, horizontal: false)
          : null,
      onVerticalDragCancel: swipes && vertical ? _dragCancel : null,
      child: row,
    );

    row = MotionBuilder<Offset>(
      value: _dragging ? _pull : Offset.zero,
      motion: _dragReturn,
      active: !_dragging,
      converter: const OffsetMotionConverter(),
      builder: (context, pull, child) => AnimatedBuilder(
        animation: _progress,
        child: child,
        builder: (context, child) {
          final pose = _pose;
          final moves = !widget.reduce;
          return Transform.translate(
            offset: (moves ? pose.offset : Offset.zero) + pull,
            child: Transform.scale(
              scale: moves ? pose.scale : 1,
              alignment: fromBottom
                  ? Alignment.bottomCenter
                  : Alignment.topCenter,
              child: Opacity(
                opacity: pose.opacity.clamp(0.0, 1.0),
                child: child,
              ),
            ),
          );
        },
      ),
      child: row,
    );

    return IgnorePointer(
      ignoring: leaving,
      child: ExcludeFocus(
        excluding: leaving,
        child: ExcludeSemantics(
          excluding: leaving,
          child: Semantics(
            container: true,
            liveRegion: true,
            onDismiss: widget.onClose,
            child: MouseRegion(
              onEnter: (_) => widget.onHover(true),
              onExit: (_) => widget.onHover(false),
              child: row,
            ),
          ),
        ),
      ),
    );
  }
}

/// The surface every toast and the stack's back layers share: the page color,
/// not the gray card fill, with the border doing the separation.
BoxDecoration _surface(
  BeuiToast toast,
  BeuiColors colors, {
  required bool rich,
}) {
  final (tint, border, mix) = switch (toast.status) {
    _ when !rich => (null, 0.0, 0.0),
    BeuiToastStatus.success => (colors.success, 0.30, 0.12),
    BeuiToastStatus.info => (colors.primary, 0.30, 0.10),
    BeuiToastStatus.warning => (colors.warning, 0.35, 0.14),
    BeuiToastStatus.error => (colors.destructive, 0.30, 0.10),
    BeuiToastStatus.neutral || BeuiToastStatus.loading => (null, 0.0, 0.0),
  };
  return BoxDecoration(
    // Mixed into the page color, not layered on it, so the surface stays
    // opaque over the layers behind it.
    color: tint == null
        ? colors.background
        : Color.lerp(colors.background, tint, mix),
    border: Border.all(
      color: tint?.withValues(alpha: border) ?? colors.borderStrong,
    ),
    // One line is a 36px pill; a description makes it a small card.
    borderRadius: BorderRadius.circular(toast.description == null ? 18 : 16),
  );
}

/// One toast: a 36px pill, or a small card when it has a description.
class _ToastBody extends StatelessWidget {
  const _ToastBody({
    required this.toast,
    required this.closeButton,
    required this.richColors,
    required this.dismissLabel,
    required this.icon,
    required this.builder,
    required this.onClose,
  });

  final BeuiToast toast;
  final bool closeButton;
  final bool richColors;
  final String dismissLabel;
  final Widget? icon;
  final Widget Function(BuildContext context, BeuiToast toast)? builder;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    if (toast.content case final content?) return content;
    if (builder case final builder?) return builder(context, toast);

    final colors = BeuiColors.resolve(context);
    final override = icon ?? toast.icon;
    final hasIcon = toast.status != BeuiToastStatus.neutral || override != null;
    final description = toast.description;
    final card = description != null;
    final canClose = closeButton && onClose != null;
    final trailing = toast.action != null || toast.cancel != null || canClose;
    final titleStyle = TextStyle(
      fontSize: 13,
      height: 18 / 13,
      letterSpacing: 0,
      fontWeight: FontWeight.w500,
      color: colors.foreground,
    );

    final title = _Swap(
      id: '${toast.status.name}-${toast.title}',
      child: Text(
        toast.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: titleStyle,
      ),
    );

    final close = _ToastButton(
      semanticLabel: dismissLabel,
      onPressed: () => onClose?.call(),
      foreground: colors.mutedForeground,
      hoverForeground: colors.foreground,
      hoverBackground: colors.foreground.withValues(alpha: 0.06),
      ring: colors.foreground.withValues(alpha: 0.3),
      builder: (color) => SizedBox.square(
        dimension: 28,
        child: Icon(LucideIcons.x, size: 14, color: color),
      ),
    );

    Widget button(BeuiToastAction action, {required bool quiet}) {
      return _ToastButton(
        onPressed: () {
          action.onPressed(toast);
          if (quiet || !action.keepOpen) onClose?.call();
        },
        foreground: quiet ? colors.mutedForeground : colors.primary,
        hoverForeground: quiet ? colors.foreground : colors.primary,
        background: quiet ? null : colors.primary.withValues(alpha: 0.10),
        hoverBackground: quiet
            ? colors.foreground.withValues(alpha: 0.06)
            : colors.primary.withValues(alpha: 0.15),
        ring: quiet ? colors.foreground.withValues(alpha: 0.3) : colors.primary,
        builder: (color) => Container(
          constraints: const BoxConstraints(minHeight: 28),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              action.label,
              maxLines: 1,
              softWrap: false,
              style: titleStyle.copyWith(color: color),
            ),
          ),
        ),
      );
    }

    return Container(
      // Grows with large text; one line is 36px.
      constraints: card ? null : const BoxConstraints(minHeight: 36),
      padding: EdgeInsets.only(
        left: hasIcon ? (card ? 12 : 10) : 14,
        right: trailing ? (card ? 8 : 4) : 14,
        top: card ? 10 : 0,
        bottom: card ? 10 : 0,
      ),
      decoration: _surface(toast, colors, rich: richColors),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: card && !trailing
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.center,
        children: [
          Flexible(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: card
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.center,
              children: [
                if (hasIcon) ...[
                  Padding(
                    padding: EdgeInsets.only(top: card ? 1 : 0),
                    child: SizedBox.square(
                      dimension: 16,
                      child: _Swap(
                        id: toast.status.name,
                        child: IconTheme.merge(
                          data: IconThemeData(
                            size: 16,
                            color: colors.foreground,
                          ),
                          child: Center(
                            child: override ?? _StatusGlyph(toast.status),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: card
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            title,
                            const SizedBox(height: 2),
                            _Swap(
                              id: '${toast.status.name}-$description',
                              child: Text(
                                description,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: titleStyle.copyWith(
                                  fontWeight: FontWeight.w400,
                                  color: colors.mutedForeground,
                                ),
                              ),
                            ),
                          ],
                        )
                      : title,
                ),
              ],
            ),
          ),
          if (trailing) ...[
            SizedBox(width: card ? 8 : 10),
            if (toast.cancel case final cancel?) button(cancel, quiet: true),
            if (toast.cancel != null && toast.action != null)
              const SizedBox(width: 2),
            if (toast.action case final action?) button(action, quiet: false),
            if (canClose) ...[
              if (toast.cancel != null || toast.action != null)
                const SizedBox(width: 2),
              // A tooltip needs an Overlay; a stack placed above the app's own
              // still gets its button.
              if (Overlay.maybeOf(context) == null)
                close
              else
                BeuiTooltip(content: Text(dismissLabel), child: close),
            ],
          ],
        ],
      ),
    );
  }
}

/// A status change (loading to success) swaps the icon and text in place.
class _Swap extends StatelessWidget {
  const _Swap({required this.id, required this.child});

  final String id;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      transitionBuilder: (child, animation) => AnimatedBuilder(
        animation: animation,
        child: child,
        builder: (context, child) {
          final leaving = animation.status == AnimationStatus.reverse;
          // Both directions ease out from their own start.
          final eased = leaving
              ? 1 - beuiEaseOut.transform(1 - animation.value)
              : beuiEaseOut.transform(animation.value);
          final sigma = beuiBlurSigma(2) * (1 - eased);
          final faded = Opacity(opacity: eased.clamp(0.0, 1.0), child: child);
          if (reduce) return faded;
          return Transform.translate(
            offset: Offset(0, (leaving ? -4 : 4) * (1 - eased)),
            child: ImageFiltered(
              enabled: sigma > 0.05,
              imageFilter: ImageFilter.blur(
                sigmaX: sigma,
                sigmaY: sigma,
                tileMode: TileMode.decal,
              ),
              child: faded,
            ),
          );
        },
      ),
      layoutBuilder: (current, previous) => Stack(
        clipBehavior: Clip.none,
        children: [
          // Out of the flow at once, so the pill takes its new width.
          for (final old in previous)
            Positioned(
              key: old.key,
              left: 0,
              top: 0,
              child: ExcludeSemantics(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 280),
                  child: old,
                ),
              ),
            ),
          ?current,
        ],
      ),
      child: KeyedSubtree(key: ValueKey(id), child: child),
    );
  }
}

class _ToastButton extends StatefulWidget {
  const _ToastButton({
    required this.onPressed,
    required this.foreground,
    required this.hoverForeground,
    required this.hoverBackground,
    required this.ring,
    required this.builder,
    this.background,
    this.semanticLabel,
  });

  final VoidCallback onPressed;
  final Color foreground;
  final Color hoverForeground;
  final Color? background;
  final Color hoverBackground;
  final Color ring;
  final Widget Function(Color color) builder;
  final String? semanticLabel;

  @override
  State<_ToastButton> createState() => _ToastButtonState();
}

class _ToastButtonState extends State<_ToastButton> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      label: widget.semanticLabel,
      onTap: widget.onPressed,
      child: BeuiFocusableDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (value) => setState(() => _hovered = value),
        onShowFocusHighlight: (value) => setState(() => _focused = value),
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onPressed();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: widget.onPressed,
          child: BeuiFocusRing(
            focused: _focused,
            color: widget.ring,
            borderRadius: BorderRadius.circular(14),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              decoration: BoxDecoration(
                color: _hovered
                    ? widget.hoverBackground
                    : widget.background ??
                          widget.hoverBackground.withValues(alpha: 0),
                borderRadius: BorderRadius.circular(14),
              ),
              child: widget.builder(
                _hovered ? widget.hoverForeground : widget.foreground,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The 16px status glyph: filled with the status color, its mark cut out in the
/// toast's own surface color, so it reads the same in light and dark.
class _StatusGlyph extends StatefulWidget {
  const _StatusGlyph(this.status);

  final BeuiToastStatus status;

  @override
  State<_StatusGlyph> createState() => _StatusGlyphState();
}

class _StatusGlyphState extends State<_StatusGlyph>
    with SingleTickerProviderStateMixin {
  // A steady rotation, not a transition, so a plain repeating controller.
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final spins =
        widget.status == BeuiToastStatus.loading &&
        !MediaQuery.disableAnimationsOf(context);
    if (!spins) {
      _spin.stop();
    } else if (!_spin.isAnimating) {
      _spin.repeat();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    return RotationTransition(
      turns: _spin,
      child: CustomPaint(
        size: const Size.square(16),
        painter: _GlyphPainter(
          status: widget.status,
          color: switch (widget.status) {
            BeuiToastStatus.success => colors.success,
            BeuiToastStatus.error => colors.destructive,
            BeuiToastStatus.warning => colors.warning,
            BeuiToastStatus.info => colors.primary,
            BeuiToastStatus.loading ||
            BeuiToastStatus.neutral => colors.foreground,
          },
          mark: colors.background,
        ),
      ),
    );
  }
}

class _GlyphPainter extends CustomPainter {
  const _GlyphPainter({
    required this.status,
    required this.color,
    required this.mark,
  });

  final BeuiToastStatus status;
  final Color color;
  final Color mark;

  static const _center = Offset(8, 8);

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = color;
    final stroke = Paint()
      ..color = mark
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final dot = Paint()..color = mark;
    switch (status) {
      case BeuiToastStatus.neutral:
        break;
      case BeuiToastStatus.loading:
        final ring = Paint()
          ..color = color.withValues(alpha: color.a * 0.15)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8
          ..strokeCap = StrokeCap.round;
        canvas
          ..drawCircle(_center, 6.2, ring)
          ..drawArc(
            Rect.fromCircle(center: _center, radius: 6.2),
            -math.pi / 2,
            math.pi / 2,
            false,
            ring..color = color,
          );
      case BeuiToastStatus.success:
        canvas
          ..drawCircle(_center, 7, fill)
          ..drawPath(
            Path()
              ..moveTo(5, 8.2)
              ..relativeLineTo(2, 2)
              ..relativeLineTo(4, -4.2),
            stroke,
          );
      case BeuiToastStatus.error:
        canvas
          ..drawCircle(_center, 7, fill)
          ..drawLine(const Offset(8, 4.6), const Offset(8, 8.6), stroke)
          ..drawCircle(const Offset(8, 11.2), 0.9, dot);
      case BeuiToastStatus.info:
        canvas
          ..drawCircle(_center, 7, fill)
          ..drawLine(const Offset(8, 7.4), const Offset(8, 11.2), stroke)
          ..drawCircle(const Offset(8, 4.9), 0.9, dot);
      case BeuiToastStatus.warning:
        const corner = Radius.circular(1);
        canvas
          ..drawPath(
            Path()
              ..moveTo(7.13, 1.9)
              ..relativeArcToPoint(const Offset(1.74, 0), radius: corner)
              ..relativeLineTo(6.1, 10.6)
              ..relativeArcToPoint(const Offset(-0.87, 1.5), radius: corner)
              ..lineTo(1.9, 14)
              ..relativeArcToPoint(const Offset(-0.87, -1.5), radius: corner)
              ..close(),
            fill,
          )
          ..drawLine(const Offset(8, 5.6), const Offset(8, 9), stroke)
          ..drawCircle(const Offset(8, 11.3), 0.9, dot);
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter old) =>
      old.status != status || old.color != color || old.mark != mark;
}

// ---------------------------------------------------------------------------
// Layout: a flex column whose leaving rows are pinned out of the flow while the
// others glide to their new place (Framer's `popLayout` plus `layout`).
// ---------------------------------------------------------------------------

class _ToastSlotData extends ContainerBoxParentData<RenderBox> {
  bool leaving = false;

  /// Distance from the anchored edge: where a glide starts, and where it ends.
  double? from;
  double to = 0;
}

class _ToastSlot extends ParentDataWidget<_ToastSlotData> {
  const _ToastSlot({required this.leaving, required super.child, super.key});

  final bool leaving;

  @override
  void applyParentData(RenderObject renderObject) {
    final data = renderObject.parentData! as _ToastSlotData;
    if (data.leaving == leaving) return;
    data.leaving = leaving;
    renderObject.parent?.markNeedsLayout();
  }

  @override
  Type get debugTypicalAncestorWidgetClass => _ToastListLayout;
}

class _ToastList extends StatefulWidget {
  const _ToastList({
    required this.fromBottom,
    required this.alignment,
    required this.gap,
    required this.reduce,
    required this.children,
  });

  final bool fromBottom;
  final double alignment;
  final double gap;
  final bool reduce;
  final List<Widget> children;

  @override
  State<_ToastList> createState() => _ToastListState();
}

class _ToastListState extends State<_ToastList>
    with SingleTickerProviderStateMixin {
  late final SingleMotionController _glide;

  @override
  void initState() {
    super.initState();
    // Not lazily: reduced motion never reads it, and creating it in `dispose`
    // throws.
    _glide = SingleMotionController(
      motion: _enter,
      vsync: this,
      initialValue: 1,
    );
  }

  @override
  void dispose() {
    _glide.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _ToastListLayout(
    fromBottom: widget.fromBottom,
    alignment: widget.alignment,
    gap: widget.gap,
    glide: widget.reduce ? null : _glide,
    children: widget.children,
  );
}

class _ToastListLayout extends MultiChildRenderObjectWidget {
  const _ToastListLayout({
    required this.fromBottom,
    required this.alignment,
    required this.gap,
    required this.glide,
    required super.children,
  });

  final bool fromBottom;
  final double alignment;
  final double gap;
  final SingleMotionController? glide;

  @override
  _RenderToastList createRenderObject(BuildContext context) =>
      _RenderToastList(fromBottom, alignment, gap, glide);

  @override
  void updateRenderObject(BuildContext context, _RenderToastList renderObject) {
    renderObject
      ..fromBottom = fromBottom
      ..alignment = alignment
      ..gap = gap
      ..glide = glide;
  }
}

class _RenderToastList extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _ToastSlotData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _ToastSlotData> {
  _RenderToastList(this._fromBottom, this._alignment, this._gap, this._glide);

  bool _fromBottom;
  set fromBottom(bool value) {
    if (value == _fromBottom) return;
    _fromBottom = value;
    markNeedsLayout();
  }

  double _alignment;
  set alignment(double value) {
    if (value == _alignment) return;
    _alignment = value;
    markNeedsLayout();
  }

  double _gap;
  set gap(double value) {
    if (value == _gap) return;
    _gap = value;
    markNeedsLayout();
  }

  SingleMotionController? _glide;
  set glide(SingleMotionController? value) {
    if (value == _glide) return;
    if (attached) _glide?.removeListener(_place);
    _glide = value;
    if (attached) value?.addListener(_place);
    markNeedsLayout();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _glide?.addListener(_place);
  }

  @override
  void detach() {
    _glide?.removeListener(_place);
    super.detach();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _ToastSlotData) {
      child.parentData = _ToastSlotData();
    }
  }

  static double _drawn(_ToastSlotData data, double t) {
    final from = data.from ?? data.to;
    return from + (data.to - from) * t;
  }

  double _width(BoxConstraints constraints) =>
      constraints.hasBoundedWidth ? constraints.maxWidth : 360;

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final width = _width(constraints);
    final inner = BoxConstraints(maxWidth: width);
    var height = 0.0;
    var rows = 0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      if ((child.parentData! as _ToastSlotData).leaving) continue;
      height += child.getDryLayout(inner).height;
      rows++;
    }
    return constraints.constrain(
      Size(width, height + _gap * math.max(0, rows - 1)),
    );
  }

  @override
  double computeMinIntrinsicHeight(double width) =>
      computeDryLayout(BoxConstraints(maxWidth: width)).height;

  @override
  double computeMaxIntrinsicHeight(double width) =>
      computeMinIntrinsicHeight(width);

  @override
  void performLayout() {
    final width = _width(constraints);
    final inner = BoxConstraints(maxWidth: width);
    final glide = _glide;
    final t = glide?.value.clamp(0.0, 1.0) ?? 1.0;
    var distance = 0.0;
    var rows = 0;
    var moved = false;
    // The newest toast is the last child, and sits at the anchored edge.
    for (var child = lastChild; child != null; child = childBefore(child)) {
      child.layout(inner, parentUsesSize: true);
      final data = child.parentData! as _ToastSlotData;
      final isNew = data.from == null;
      final drawn = isNew ? distance : _drawn(data, t);
      // A leaving row stays where it is drawn.
      final to = data.leaving ? drawn : distance;
      if (!isNew && (to - drawn).abs() > 0.5) moved = true;
      data
        ..from = drawn
        ..to = to;
      if (data.leaving) continue;
      distance += child.size.height + _gap;
      rows++;
    }
    size = constraints.constrain(Size(width, rows == 0 ? 0 : distance - _gap));
    if (glide != null && (moved || glide.isAnimating)) {
      glide
        ..value = 0
        ..animateTo(1);
    }
    _place();
  }

  /// Moves every row to where the glide has it now.
  void _place() {
    if (!hasSize) return;
    final t = _glide?.value.clamp(0.0, 1.0) ?? 1.0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      if (!child.hasSize) continue;
      final data = child.parentData! as _ToastSlotData;
      final distance = _drawn(data, t);
      data.offset = Offset(
        (size.width - child.size.width) * _alignment,
        _fromBottom ? size.height - distance - child.size.height : distance,
      );
    }
    markNeedsPaint();
    markNeedsSemanticsUpdate();
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  // Rows can be drawn outside the list while they glide or drop away.
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      hitTestChildren(result, position: position);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
