/// A radial menu that opens from a pill button, with a second ring of actions.
///
/// Port of `components/motion/volvelle.tsx`. Drag straight from the button to
/// a destination, or keep moving past it to reveal its outer-ring actions.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../locale/beui_locale.dart';
import '../theme/beui_colors.dart';
import '_input_modality.dart';
import '_volvelle_icons.dart';
import '_volvelle_wheel.dart';

export '_volvelle_icons.dart'
    show
        BeuiVolvelleIcon,
        BeuiVolvelleIcons,
        BeuiVolvelleLayer,
        BeuiVolvelleLayerKind;

/// English defaults for [BeuiVolvelle]. Override per widget with `labels` or
/// app-wide with a [BeuiLocaleProvider].
const beuiVolvelleMessages = <String, String>{
  'trigger': '{name}. Open the wheel',
  'question': 'Where to?',
  'space': 'Space',
  'menu': 'Choose a destination',
  'instructions':
      'Left and right select items. Down and up browse actions. Enter chooses. Escape cancels.',
};

/// One outer-ring command belonging to a [BeuiVolvelleItem].
@immutable
class BeuiVolvelleAction {
  /// Creates an action shown on the wheel's outer ring.
  const BeuiVolvelleAction({
    required this.name,
    required this.value,
    required this.note,
  });

  /// Short label around the outer ring.
  final String name;

  /// Main text in the center, such as a count.
  final String value;

  /// Short caption below the value.
  final String note;
}

/// One destination wedge on a [BeuiVolvelle].
@immutable
class BeuiVolvelleItem {
  /// Creates a destination item.
  const BeuiVolvelleItem({
    required this.id,
    required this.name,
    required this.key,
    required this.icon,
    required this.value,
    required this.note,
    this.actions = const [],
  });

  /// Unique destination identifier.
  final String id;

  /// Short label on the wheel and closed button.
  final String name;

  /// Single keyboard shortcut while the wheel is open.
  final String key;

  /// Animated layers on a 24-unit grid. Use a preset from [BeuiVolvelleIcons]
  /// or return a fixed list of layers for progress `0` to `1`.
  final BeuiVolvelleIcon icon;

  /// Main text in the center when this item is highlighted.
  final String value;

  /// Short caption below the value.
  final String note;

  /// Outer-ring commands. Pass an empty list for a destination without commands.
  final List<BeuiVolvelleAction> actions;
}

/// A radial menu that opens from a button. Drag to a destination or move past
/// it to reveal its actions.
///
/// Controlled when [value] is not null, and uncontrolled otherwise. An
/// uncontrolled wheel keeps the selected destination itself, starting from
/// [defaultValue] (or the first item).
class BeuiVolvelle extends StatefulWidget {
  /// Creates a radial menu with [items] arranged clockwise from the top.
  const BeuiVolvelle({
    required this.items,
    this.value,
    this.defaultValue,
    this.onChoose,
    this.labels,
    this.size = 520,
    super.key,
  });

  /// Destinations in clockwise order. Use short names and two to eight items.
  final List<BeuiVolvelleItem> items;

  /// Controlled destination ID.
  final String? value;

  /// Initial destination ID when uncontrolled. Defaults to the first item.
  final String? defaultValue;

  /// Called with the chosen destination and its action, or null for a direct
  /// selection.
  final void Function(BeuiVolvelleItem item, BeuiVolvelleAction? action)?
  onChoose;

  /// Translations for the trigger, center prompt, shortcut, and menu.
  final Map<String, String>? labels;

  /// Maximum square side length in logical pixels (source `--v-size`).
  final double size;

  @override
  State<BeuiVolvelle> createState() => _BeuiVolvelleState();
}

class _BeuiVolvelleState extends State<BeuiVolvelle>
    with
        TickerProviderStateMixin,
        WidgetsBindingObserver,
        BeuiInputModalityAware<BeuiVolvelle> {
  final FocusNode _buttonFocusNode = FocusNode(
    debugLabel: 'BeuiVolvelleButton',
  );
  // Skipped by Tab, so leaving the wheel goes on from the button.
  final FocusNode _menuFocusNode = FocusNode(
    debugLabel: 'BeuiVolvelleMenu',
    skipTraversal: true,
  );
  final GlobalKey _boxKey = GlobalKey();

  VolvelleWheel? _wheel;
  String? _selectedId;
  bool _sawMouse = false;
  Size _lastSize = Size.zero;

  int get _resolvedIndex {
    final target = widget.value ?? _selectedId;
    if (target == null) return 0;
    final i = widget.items.indexWhere((item) => item.id == target);
    return i < 0 ? 0 : i;
  }

  bool _isHoverCapable(BuildContext context) {
    final p = defaultTargetPlatform;
    return _sawMouse ||
        p == TargetPlatform.macOS ||
        p == TargetPlatform.windows ||
        p == TargetPlatform.linux;
  }

  VolvelleWheelConfig _makeConfig(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final t = BeuiTranslator.of(
      context,
      'volvelle',
      beuiVolvelleMessages,
      widget.labels,
    );
    return VolvelleWheelConfig(
      items: widget.items,
      value: _resolvedIndex,
      controlled: widget.value != null,
      reduced: MediaQuery.disableAnimationsOf(context),
      hover: _isHoverCapable(context),
      palette: VolvellePalette.fromColors(colors),
      textStyle: DefaultTextStyle.of(context).style,
      // The wheel does not grow with its text, so larger text stops fitting.
      textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
      textDirection: Directionality.of(context),
      t: t.call,
    );
  }

  @override
  void initState() {
    super.initState();
    _selectedId = widget.defaultValue;
    WidgetsBinding.instance.addObserver(this);
    PaintingBinding.instance.systemFonts.addListener(_onFontsChanged);
    _buttonFocusNode.addListener(_onButtonFocusChanged);
    _menuFocusNode.addListener(_onMenuFocusChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncWheel();
  }

  @override
  void didUpdateWidget(BeuiVolvelle oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncWheel();
  }

  void _syncWheel() {
    if (widget.items.isEmpty) {
      if (_wheel != null) {
        _wheel!.dispose();
        _wheel = null;
      }
      return;
    }
    final config = _makeConfig(context);
    final existing = _wheel;
    if (existing == null) {
      _wheel = VolvelleWheel(
        vsync: this,
        config: config,
        onOpenChanged: (_) {
          if (mounted) setState(() {});
        },
        onChoose: (item, action) {
          if (widget.value == null && mounted) {
            setState(() => _selectedId = item.id);
          }
          widget.onChoose?.call(item, action);
        },
        onSemanticsChanged: () {
          if (mounted) setState(() {});
        },
        onFocusChanged: (toMenu) {
          if (!mounted) return;
          if (toMenu) {
            _menuFocusNode.requestFocus();
          } else if (_menuFocusNode.hasPrimaryFocus) {
            _buttonFocusNode.requestFocus();
          }
        },
      );
      if (_lastSize.width > 0) {
        _wheel!.setContainerWidth(_lastSize.width, duringBuild: true);
      }
    } else {
      existing.update(config, duringBuild: true);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final wheel = _wheel;
    if (wheel == null) return;
    if (state != AppLifecycleState.resumed && wheel.heldBy == 'Space') {
      wheel.hide(null);
      wheel.heldBy = '';
    }
  }

  /// Letters are placed by measured widths, and a font can arrive late.
  void _onFontsChanged() {
    if (mounted) _wheel?.remeasure();
  }

  void _onButtonFocusChanged() {
    final wheel = _wheel;
    if (wheel == null) return;
    if (_buttonFocusNode.hasFocus) {
      wheel.setFocusRing(focusFromKeyboard);
    } else {
      wheel.setFocusRing(false);
    }
  }

  void _onMenuFocusChanged() {
    if (_menuFocusNode.hasFocus) return;
    final wheel = _wheel;
    if (wheel == null || !wheel.open) return;
    // Defer one microtask so focus moving back to the trigger inside hide()
    // doesn't double-fire.
    scheduleMicrotask(() {
      if (!mounted) return;
      final current = _wheel;
      if (current != null &&
          current.open &&
          !_menuFocusNode.hasFocus &&
          !_buttonFocusNode.hasFocus) {
        current.hide(null, returnFocus: false);
      }
    });
  }

  @override
  void onModalityChanged() {
    final wheel = _wheel;
    if (wheel == null) return;
    if (_buttonFocusNode.hasFocus) {
      wheel.setFocusRing(focusFromKeyboard);
    }
  }

  String? _aimLabel(VolvelleWheel wheel) {
    final VolvelleChoice(:item, :action) = wheel.aim;
    if (item < 0 || item >= widget.items.length) return null;
    final it = widget.items[item];
    if (action < 0) return '${it.name}. ${it.value} ${it.note}';
    final a = it.actions[action];
    return '${a.name}. ${a.value} ${a.note}';
  }

  Offset _toLocal(Offset globalPosition) {
    final box = _boxKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return globalPosition;
    return box.globalToLocal(globalPosition);
  }

  void _onPointerDown(PointerDownEvent e) {
    final wheel = _wheel;
    if (wheel == null || e.buttons != kPrimaryButton) return;
    final local = _toLocal(e.position);
    if (e.kind == PointerDeviceKind.mouse && !_sawMouse) {
      _sawMouse = true;
      wheel.update(_makeConfig(context));
    }
    wheel.setFocusRing(false);
    if (!wheel.open) {
      if (!wheel.hitsPill(local, _lastSize)) return;
      wheel
        ..heldBy = 'pointer'
        ..heldMoved = false
        ..heldStart = local
        ..pulsePressDown()
        ..show();
      return;
    }
    final (:r, a: _) = wheel.locate(local, _lastSize);
    if (r > volvelleReach) {
      wheel.hide(null);
      return;
    }
    wheel
      ..pointAt(local, _lastSize)
      ..heldBy = 'pointer'
      ..heldMoved = true
      ..heldStart = local
      ..setPressDown();
  }

  void _onPointerMove(PointerMoveEvent e) {
    final wheel = _wheel;
    if (wheel == null || !wheel.open) return;
    final local = _toLocal(e.position);
    if (wheel.heldBy == 'pointer' &&
        !wheel.heldMoved &&
        (local - wheel.heldStart).distance < volvelleSlop) {
      return;
    }
    if (wheel.pointAt(local, _lastSize) > volvelleHub * 0.72) {
      wheel.heldMoved = true;
    }
  }

  void _onPointerUp(PointerUpEvent e) {
    final wheel = _wheel;
    if (wheel == null || wheel.heldBy != 'pointer') return;
    wheel.heldBy = '';
    if (wheel.open && wheel.heldMoved) {
      wheel.commit();
    }
  }

  void _onPointerCancel(PointerCancelEvent e) {
    final wheel = _wheel;
    if (wheel == null) return;
    if (wheel.heldBy == 'pointer') {
      wheel.hide(null);
    }
    wheel.heldBy = '';
  }

  void _onPointerHover(PointerHoverEvent e) {
    final wheel = _wheel;
    if (wheel == null || e.kind != PointerDeviceKind.mouse) return;
    if (!_sawMouse) {
      _sawMouse = true;
      wheel.update(_makeConfig(context));
    }
    if (wheel.open) {
      // Counts as a move for Space too: held, it chooses what the mouse aims at.
      if (wheel.pointAt(e.localPosition, _lastSize) > volvelleHub * 0.72) {
        wheel.heldMoved = true;
      }
    } else {
      wheel.setHover(wheel.hitsPill(e.localPosition, _lastSize));
    }
  }

  void _onPointerExit(PointerExitEvent e) {
    final wheel = _wheel;
    if (wheel == null || wheel.open) return;
    wheel.setHover(false);
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    final wheel = _wheel;
    if (wheel == null) return KeyEventResult.ignored;

    final kb = HardwareKeyboard.instance;
    if (event is KeyUpEvent) {
      if (event.logicalKey == LogicalKeyboardKey.space &&
          wheel.heldBy == 'Space') {
        wheel.heldBy = '';
        if (wheel.open && wheel.heldMoved) {
          wheel.commit();
        }
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    if (kb.isMetaPressed || kb.isControlPressed || kb.isAltPressed) {
      return KeyEventResult.ignored;
    }
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final isRepeat = event is KeyRepeatEvent;
    final key = event.logicalKey;

    if (!wheel.open) {
      final isSpace = key == LogicalKeyboardKey.space;
      final isEnter =
          key == LogicalKeyboardKey.enter ||
          key == LogicalKeyboardKey.numpadEnter;
      if (isSpace || isEnter) {
        if (isRepeat) return KeyEventResult.handled;
        wheel
          ..heldBy = isSpace ? 'Space' : ''
          ..heldMoved = false
          ..show(keyboard: true);
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    if (key == LogicalKeyboardKey.tab) {
      wheel.hide(null);
      // Tab moves on from the button once focus is really there.
      FocusManager.instance.applyFocusChangesIfNeeded();
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.escape) {
      wheel.hide(null);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.space) {
      if (!isRepeat) wheel.commit();
      return KeyEventResult.handled;
    }

    final item = wheel.aim.item;
    final action = wheel.aim.action;
    final last = item < 0 ? -1 : widget.items[item].actions.length - 1;
    void go(VolvelleChoice c) {
      wheel.heldMoved = true;
      wheel.point(c, null);
    }

    if (key == LogicalKeyboardKey.arrowRight) {
      go(VolvelleChoice(item < 0 ? wheel.value : (item + 1) % wheel.n, -1));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      go(
        VolvelleChoice(
          item < 0 ? wheel.value : (item + wheel.n - 1) % wheel.n,
          -1,
        ),
      );
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      go(
        item < 0
            ? VolvelleChoice(wheel.value, -1)
            : VolvelleChoice(item, math.min(last, action + 1)),
      );
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      go(
        item < 0
            ? VolvelleChoice(wheel.value, -1)
            : VolvelleChoice(item, math.max(-1, action - 1)),
      );
      return KeyEventResult.handled;
    }

    final char = event.character?.toLowerCase();
    final keyLabel = key.keyLabel.toLowerCase();
    final match = widget.items.indexWhere((x) {
      final k = x.key.toLowerCase();
      return k.isNotEmpty && (k == char || k == keyLabel);
    });
    if (match >= 0) {
      wheel.hide(VolvelleChoice(match, -1));
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  bool _shouldClaimPointer(PointerDownEvent e) {
    final wheel = _wheel;
    if (wheel == null || e.buttons != kPrimaryButton) return false;
    // Open, a press in a corner counts too: it closes the wheel.
    return wheel.open || wheel.hitsPill(_toLocal(e.position), _lastSize);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    PaintingBinding.instance.systemFonts.removeListener(_onFontsChanged);
    _buttonFocusNode
      ..removeListener(_onButtonFocusChanged)
      ..dispose();
    _menuFocusNode
      ..removeListener(_onMenuFocusChanged)
      ..dispose();
    _wheel?.dispose();
    _wheel = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wheel = _wheel;
    if (widget.items.isEmpty || wheel == null) {
      return const SizedBox.shrink();
    }

    final t = BeuiTranslator.of(
      context,
      'volvelle',
      beuiVolvelleMessages,
      widget.labels,
    );
    final current = widget.items[wheel.value.clamp(0, widget.items.length - 1)];

    return TapRegion(
      onTapOutside: (_) {
        if (wheel.open) wheel.hide(null);
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxW = constraints.hasBoundedWidth
              ? constraints.maxWidth
              : widget.size;
          final maxH = constraints.hasBoundedHeight
              ? constraints.maxHeight
              : widget.size;
          final side = math.max(
            0.0,
            math.min(widget.size, math.min(maxW, maxH)),
          );
          final boxSize = Size(side, side);
          _lastSize = boxSize;
          if (side > 0) {
            wheel.setContainerWidth(side, duringBuild: true);
          }

          final scale = side / (volvelleReach * 2);
          final pillW = math.max(1.0, wheel.pillW * 2 * scale);
          final pillH = math.max(1.0, wheel.currentPillHalfH * 2 * scale);

          // Centered, so a parent that stretches it does not stretch the wheel.
          return Center(
            widthFactor: 1,
            heightFactor: 1,
            child: SizedBox(
              key: _boxKey,
              width: side,
              height: side,
              child: Focus(
                canRequestFocus: false,
                onKeyEvent: _onKeyEvent,
                child: MouseRegion(
                  cursor: wheel.open
                      ? SystemMouseCursors.click
                      : MouseCursor.defer,
                  onHover: _onPointerHover,
                  onExit: _onPointerExit,
                  child: RawGestureDetector(
                    behavior: HitTestBehavior.translucent,
                    gestures: {
                      _WheelGestureRecognizer:
                          GestureRecognizerFactoryWithHandlers<
                            _WheelGestureRecognizer
                          >(
                            () => _WheelGestureRecognizer(
                              shouldClaim: _shouldClaimPointer,
                              onDown: _onPointerDown,
                              onMove: _onPointerMove,
                              onUp: _onPointerUp,
                              onCancel: _onPointerCancel,
                            ),
                            (instance) {
                              instance
                                ..shouldClaim = _shouldClaimPointer
                                ..onDown = _onPointerDown
                                ..onMove = _onPointerMove
                                ..onUp = _onPointerUp
                                ..onCancel = _onPointerCancel;
                            },
                          ),
                    },
                    child: Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.center,
                      children: [
                        ExcludeSemantics(
                          child: CustomPaint(
                            size: boxSize,
                            painter: VolvellePainter(wheel),
                          ),
                        ),
                        // Trigger button positioned directly on the closed pill.
                        SizedBox(
                          width: pillW,
                          height: pillH,
                          child: Semantics(
                            container: true,
                            button: true,
                            expanded: wheel.open,
                            label: t('trigger', {'name': current.name}),
                            onTap: () {
                              if (!wheel.open) {
                                _buttonFocusNode.requestFocus();
                                wheel.show(keyboard: true);
                              }
                            },
                            child: Focus(
                              focusNode: _buttonFocusNode,
                              child: MouseRegion(
                                cursor: SystemMouseCursors.click,
                                child: const SizedBox.expand(),
                              ),
                            ),
                          ),
                        ),
                        // Screen-reader menu and focus target when open.
                        if (wheel.open)
                          Positioned(
                            left: 0,
                            top: 0,
                            width: 1,
                            height: 1,
                            child: Focus(
                              focusNode: _menuFocusNode,
                              // The menu says itself that it has the focus:
                              // Focus would say so on a node without a name.
                              includeSemantics: false,
                              child: ListenableBuilder(
                                listenable: _menuFocusNode,
                                builder: (context, child) => Semantics(
                                  container: true,
                                  explicitChildNodes: true,
                                  focusable: true,
                                  focused: _menuFocusNode.hasPrimaryFocus,
                                  label: t('menu'),
                                  // Read out as the arrow keys move through it.
                                  value: _aimLabel(wheel),
                                  hint: t('instructions'),
                                  child: child,
                                ),
                                child: OverflowBox(
                                  alignment: Alignment.topLeft,
                                  minWidth: 0,
                                  maxWidth: 1,
                                  minHeight: 0,
                                  maxHeight: double.infinity,
                                  child: _MenuSemantics(
                                    items: widget.items,
                                    aim: wheel.aim,
                                    onSelect: (choice) => wheel.hide(choice),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _MenuSemantics extends StatelessWidget {
  const _MenuSemantics({
    required this.items,
    required this.aim,
    required this.onSelect,
  });

  final List<BeuiVolvelleItem> items;
  final VolvelleChoice aim;
  final ValueChanged<VolvelleChoice> onSelect;

  @override
  Widget build(BuildContext context) {
    // Do not wrap in IgnorePointer: Flutter disables SemanticsAction.tap under it.
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < items.length; i++) ...[
          Semantics(
            container: true,
            button: true,
            selected: aim.item == i && aim.action == -1,
            label: '${items[i].name}. ${items[i].value} ${items[i].note}',
            onTap: () => onSelect(VolvelleChoice(i, -1)),
            child: const SizedBox(width: 1, height: 1),
          ),
          if (items[i].actions.isNotEmpty)
            Semantics(
              container: true,
              explicitChildNodes: true,
              label: items[i].name,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var j = 0; j < items[i].actions.length; j++)
                    Semantics(
                      container: true,
                      button: true,
                      selected: aim.item == i && aim.action == j,
                      label:
                          '${items[i].actions[j].name}. ${items[i].actions[j].value} ${items[i].actions[j].note}',
                      onTap: () => onSelect(VolvelleChoice(i, j)),
                      child: const SizedBox(width: 1, height: 1),
                    ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

/// Immediately claims the primary pointer when inside the closed pill or open
/// wheel, winning the gesture arena against a surrounding [ScrollView].
class _WheelGestureRecognizer extends OneSequenceGestureRecognizer {
  _WheelGestureRecognizer({
    required this.shouldClaim,
    required this.onDown,
    required this.onMove,
    required this.onUp,
    required this.onCancel,
  });

  bool Function(PointerDownEvent) shouldClaim;
  void Function(PointerDownEvent) onDown;
  void Function(PointerMoveEvent) onMove;
  void Function(PointerUpEvent) onUp;
  void Function(PointerCancelEvent) onCancel;

  int? _pointer;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    if (_pointer != null) return;
    if (!shouldClaim(event)) return;
    _pointer = event.pointer;
    startTrackingPointer(event.pointer, event.transform);
    resolve(GestureDisposition.accepted);
    onDown(event);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event.pointer != _pointer) return;
    if (event is PointerMoveEvent) {
      onMove(event);
    } else if (event is PointerUpEvent) {
      _pointer = null;
      stopTrackingPointer(event.pointer);
      onUp(event);
    } else if (event is PointerCancelEvent) {
      _pointer = null;
      stopTrackingPointer(event.pointer);
      onCancel(event);
    }
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    if (_pointer == pointer) _pointer = null;
  }

  @override
  String get debugDescription => 'volvelle wheel';
}
