import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../locale/beui_locale.dart';
import '../overlay/beui_overlay.dart';
import '../theme/beui_colors.dart';
import '../tokens/motion.dart';
import '_dashed_border.dart';
import '_focus_ring.dart';
import '_input_modality.dart';
import '_press_target.dart';
import '_shake.dart';
import '_engine.dart';

/// The text fields' look: `rounded-full border-border`, and on focus a 40%
/// foreground border inside a soft 2px ring.
InputDecoration _pillField(
  BuildContext context, {
  required double horizontal,
  String? prefix,
}) {
  final colors = BeuiColors.resolve(context);
  InputBorder border(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(999),
    borderSide: BorderSide(color: color),
  );
  final rest = border(colors.border);
  return InputDecoration(
    prefixText: prefix,
    prefixStyle: TextStyle(color: colors.mutedForeground),
    counterText: '',
    isDense: true,
    filled: true,
    fillColor: colors.background,
    hoverColor: const Color(0x00000000),
    contentPadding: EdgeInsets.symmetric(horizontal: horizontal, vertical: 8),
    border: rest,
    enabledBorder: rest,
    disabledBorder: rest,
    focusedBorder: border(colors.foreground.withValues(alpha: 0.4)),
  );
}

/// The soft ring around a focused field (source `ring-2 ring-ring/30`).
class _FieldRing extends StatelessWidget {
  const _FieldRing({required this.focus, required this.child});
  final FocusNode focus;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final ring = BeuiColors.resolve(context).ring;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          left: -2,
          top: -2,
          right: -2,
          bottom: -2,
          child: IgnorePointer(
            child: ListenableBuilder(
              listenable: focus,
              builder: (context, _) => AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    width: 2,
                    color: ring.withValues(
                      alpha: focus.hasFocus ? ring.a * 0.3 : 0,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The checkerboard that shows through a translucent color.
class _Checker extends CustomPainter {
  const _Checker();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xfffafafa),
    );
    final gray = Paint()..color = const Color(0xffd4d4d8);
    const cell = 4.0;
    for (var y = 0; y * cell < size.height; y++) {
      for (var x = y.isEven ? 0 : 1; x * cell < size.width; x += 2) {
        canvas.drawRect(Rect.fromLTWH(x * cell, y * cell, cell, cell), gray);
      }
    }
  }

  @override
  bool shouldRepaint(_Checker oldDelegate) => false;
}

/// A round sample of [color]: checkerboard, color, and a 1px inner edge.
class _Dot extends StatelessWidget {
  const _Dot({required this.color, required this.size});
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: ClipOval(
      child: CustomPaint(
        painter: color.a < 1 ? const _Checker() : null,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color,
            border: Border.all(color: const Color(0x1A000000)),
          ),
        ),
      ),
    ),
  );
}

/// English strings for [BeuiColorPicker]. Override per instance with `labels`,
/// or app-wide with `BeuiLocaleProvider`.
///
/// Namespace `colorPicker`, the same keys as the source's `colorPickerMessages`.
/// `{saturation}` and `{brightness}` fill the area's value, `{value}` the hue
/// in degrees and the opacity percentage.
const Map<String, String> beuiColorPickerMessages = {
  'dialog': 'Color picker',
  'area': 'Saturation and brightness',
  'areaRole': '2D slider',
  'areaValue': 'Saturation {saturation}%, brightness {brightness}%',
  'hue': 'Hue',
  'hueValue': '{value} degrees',
  'opacity': 'Opacity',
  'opacityValue': '{value}%',
  'hex': 'Hex color',
  'saturation': 'Saturation',
  'lightness': 'Lightness',
  'red': 'Red',
  'green': 'Green',
  'blue': 'Blue',
  'opacityPercent': 'Opacity percent',
  'eyeDropper': 'Pick a color from the screen',
};

/// HSVA color value: hue in 0–360, saturation/value in 0–100, alpha in 0–1.
@immutable
class BeuiHsva {
  /// Creates an HSVA value.
  const BeuiHsva(this.h, this.s, this.v, [this.a = 1]);
  final double h, s, v, a;
}

/// Parses short or long CSS hex colors (with optional alpha).
Color? beuiColorFromHex(String input) {
  var hex = input.trim().replaceFirst('#', '');
  if (!RegExp(
    r'^(?:[0-9a-fA-F]{3,4}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$',
  ).hasMatch(hex)) {
    return null;
  }
  if (hex.length <= 4) hex = hex.split('').map((c) => '$c$c').join();
  if (hex.length == 8) {
    hex = '${hex.substring(6, 8)}${hex.substring(0, 6)}';
  } else {
    hex = 'ff$hex';
  }
  return Color(int.parse(hex, radix: 16));
}

/// Formats [color] as lowercase #rrggbb or #rrggbbaa.
String beuiColorToHex(Color color, {bool includeAlpha = true}) {
  String pair(int n) => n.toRadixString(16).padLeft(2, '0');
  final alpha = color.a * 255;
  return '#${pair((color.r * 255).round())}${pair((color.g * 255).round())}'
      '${pair((color.b * 255).round())}'
      '${includeAlpha && alpha.round() != 255 ? pair(alpha.round()) : ''}';
}

/// One named color swatch for [BeuiColorPickerPresets].
@immutable
class BeuiColorPickerPresetItem {
  /// Creates a preset from a hex color and optional accessible name.
  const BeuiColorPickerPresetItem(this.value, {this.label});
  final String value;
  final String? label;
}

/// Composable color picker with optional anchored trigger and floating panel.
///
/// Pass [value] and [onChanged] for controlled use, or [defaultValue] for
/// internal state. [child] is the inline picker body; when [trigger] is set it
/// is shown in a [BeuiOverlay] dialog instead. Eye-dropper sampling is not
/// available on Flutter platforms, so [BeuiColorPickerEyeDropper] is a safe
/// no-op placeholder.
class BeuiColorPicker extends StatefulWidget {
  /// Creates a color picker.
  const BeuiColorPicker({
    required this.child,
    this.trigger,
    this.value,
    this.defaultValue = '#3478f6',
    this.onChanged,
    this.onCommit,
    this.alpha = true,
    this.open,
    this.defaultOpen = false,
    this.onOpenChanged,
    this.enabled = true,
    this.label,
    this.labels,
    super.key,
  });

  /// Picker body, usually composed of the other `BeuiColorPicker*` parts.
  final Widget child;

  /// Optional trigger; when supplied, [child] appears in a floating dialog.
  final Widget? trigger;

  /// Controlled color, in CSS hex form.
  final String? value;

  /// Initial color in uncontrolled mode.
  final String defaultValue;

  /// Called whenever the color changes.
  final ValueChanged<String>? onChanged;

  /// Called when an interaction settles.
  final ValueChanged<String>? onCommit;

  /// Whether alpha is editable.
  final bool alpha;

  /// Controlled dialog visibility.
  final bool? open;

  /// Initial dialog visibility in uncontrolled mode.
  final bool defaultOpen;

  /// Called when dialog visibility changes.
  final ValueChanged<bool>? onOpenChanged;

  /// Disables all picker controls.
  final bool enabled;

  /// Accessible dialog name. Null uses the translated default.
  final String? label;

  /// Overrides any built-in English string, by key of [beuiColorPickerMessages].
  final BeuiMessages? labels;

  @override
  State<BeuiColorPicker> createState() => _BeuiColorPickerState();
}

class _BeuiColorPickerState extends State<BeuiColorPicker> {
  final _chipKey = GlobalKey();
  final _triggerKey = GlobalKey();
  final _triggerFocus = FocusNode(debugLabel: 'Color picker trigger');
  final _panelFocus = FocusScopeNode(debugLabel: 'Color picker panel');
  final _panelKey = GlobalKey();

  /// Where the panel sits, from the trigger's bottom left corner.
  Offset _panelOffset = const Offset(0, 8);
  late bool _internalOpen = widget.defaultOpen;

  /// The color as the thumbs hold it. A hex cannot carry the hue of a gray or
  /// the saturation of black, and rounds a small step on a dark color away, so
  /// it is not read back from one while the picker itself is the source.
  late HSVColor _hsv;

  /// The hex [_hsv] stands for: the last value read, or the last one emitted.
  String? _source;

  bool get _open => widget.open ?? _internalOpen;

  Color get _color => _hsv.toColor();

  /// Takes a controlled value the picker did not emit itself. Runs in build, so
  /// a value the parent refused snaps back in the same frame.
  void _readValue() {
    final value = widget.value;
    if (value != null && value != _source) {
      _source = value;
      final color = beuiColorFromHex(value);
      if (color != null) _hsv = _hsvOf(color, _hsv);
    }
    if (!widget.alpha && _hsv.alpha != 1) _hsv = _hsv.withAlpha(1);
  }

  void _setHsv(HSVColor value, {bool commit = false}) {
    if (!widget.enabled || (widget.trigger != null && !_open)) return;
    final hex = beuiColorToHex(
      (widget.alpha ? value : value.withAlpha(1)).toColor(),
    );
    setState(() {
      _hsv = widget.alpha ? value : value.withAlpha(1);
      _source = hex;
    });
    widget.onChanged?.call(hex);
    if (commit) widget.onCommit?.call(hex);
  }

  void _setColor(Color value, {bool commit = false}) =>
      _setHsv(_hsvOf(value, _hsv), commit: commit);

  void _setOpen(bool value) {
    if (value == _open) return;
    if (widget.open == null) {
      setState(() => _internalOpen = value);
      _transferFocus(value);
    }
    widget.onOpenChanged?.call(value);
  }

  @override
  void didUpdateWidget(BeuiColorPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.open ?? _internalOpen) != _open) _transferFocus(_open);
  }

  void _transferFocus(bool open, [int attempt = 0]) {
    if (!open && !_panelFocus.hasFocus) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _open != open) return;
      if (!open) {
        _triggerFocus.requestFocus();
      } else if (_panelFocus.context != null) {
        ReadingOrderTraversalPolicy()
            .findFirstFocus(_panelFocus)
            ?.requestFocus();
      } else if (attempt < 3) {
        _transferFocus(open, attempt + 1);
      }
    });
  }

  void _measurePanel() {
    if (!_open) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_open) return;
      final trigger =
          _triggerKey.currentContext?.findRenderObject() as RenderBox?;
      if (trigger == null || !trigger.hasSize) return;
      final viewport =
          Overlay.of(context, rootOverlay: true).context.findRenderObject()
              as RenderBox;
      final panel = _panelKey.currentContext?.findRenderObject() as RenderBox?;
      final origin = viewport.globalToLocal(trigger.localToGlobal(Offset.zero));
      final screen = viewport.size;
      final left = origin.dx.clamp(
        8.0,
        (screen.width - 288 - 8).clamp(8.0, double.infinity),
      );
      // Below the trigger, or above it where only that fits. With no room on
      // either side it lies over the trigger, whole.
      final below = origin.dy + trigger.size.height + 8;
      final height = panel != null && panel.hasSize ? panel.size.height : 0.0;
      final lowest = screen.height - 8 - height;
      final above = origin.dy - 8 - height;
      final top = below <= lowest
          ? below
          : above >= 8
          ? above
          : lowest.clamp(8.0, double.infinity);
      final offset = Offset(
        left - origin.dx,
        top - origin.dy - trigger.size.height,
      );
      if (offset != _panelOffset) setState(() => _panelOffset = offset);
    });
  }

  @override
  void initState() {
    super.initState();
    BeuiInputModality.attach();
    _hsv = HSVColor.fromColor(
      beuiColorFromHex(widget.value ?? widget.defaultValue) ??
          beuiColorFromHex(widget.defaultValue) ??
          const Color(0xff3478f6),
    );
    _source = widget.value;
  }

  @override
  void dispose() {
    BeuiInputModality.detach();
    _triggerFocus.dispose();
    _panelFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    _readValue();
    _measurePanel();
    final scope = _ColorPickerScope(
      t: BeuiTranslator.of(
        context,
        'colorPicker',
        beuiColorPickerMessages,
        widget.labels,
      ),
      color: _color,
      hsv: _hsv,
      alpha: widget.alpha,
      enabled: widget.enabled && (widget.trigger == null || _open),
      reduce: MediaQuery.disableAnimationsOf(context),
      onColor: _setColor,
      onHsv: _setHsv,
      panelOffset: _panelOffset,
      chipKey: widget.trigger == null ? null : _chipKey,
      open: _open,
    );
    if (widget.trigger == null) {
      return _ColorPickerInherited(scope: scope, child: widget.child);
    }
    final panel = Stack(
      key: _panelKey,
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: _PickerReveal(
            open: _open,
            delay: const Duration(milliseconds: 100),
            movement: false,
            child: DecoratedBox(
              key: const ValueKey('color-picker-panel-surface'),
              decoration: BoxDecoration(
                color: colors.background,
                border: Border.all(color: colors.border),
                borderRadius: BorderRadius.circular(16),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x40000000),
                    blurRadius: 26.84,
                    spreadRadius: -8,
                    offset: Offset(0, 12),
                  ),
                ],
              ),
            ),
          ),
        ),
        Semantics(
          scopesRoute: true,
          namesRoute: true,
          explicitChildNodes: true,
          label: widget.label ?? scope.t('dialog'),
          child: Align(
            alignment: Alignment.topLeft,
            widthFactor: 1,
            heightFactor: 1,
            child: SizedBox(width: 288, child: widget.child),
          ),
        ),
      ],
    );
    return _ColorPickerInherited(
      scope: scope,
      child: BeuiOverlay(
        open: _open,
        onDismiss: () => _setOpen(false),
        barrier: true,
        barrierColor: const Color(0x00000000),
        barrierDismissible: true,
        trapFocus: false,
        enterDuration: const Duration(milliseconds: 600),
        exitDuration: Duration(milliseconds: scope.reduce ? 120 : 600),
        overlayBuilder: (context, animation, link) =>
            CompositedTransformFollower(
              link: link,
              targetAnchor: Alignment.bottomLeft,
              followerAnchor: Alignment.topLeft,
              offset: _panelOffset,
              child: IgnorePointer(
                ignoring: !_open,
                child: ExcludeFocus(
                  excluding: !_open,
                  child: ExcludeSemantics(
                    excluding: !_open,
                    child: FocusScope(node: _panelFocus, child: panel),
                  ),
                ),
              ),
            ),
        child: MergeSemantics(
          child: Semantics(
            button: true,
            enabled: widget.enabled,
            expanded: _open,
            child: InkWell(
              key: _triggerKey,
              focusNode: _triggerFocus,
              onTap: widget.enabled ? () => _setOpen(!_open) : null,
              // The trigger draws its own states; ink would show as a square
              // behind the pill.
              splashFactory: NoSplash.splashFactory,
              overlayColor: const WidgetStatePropertyAll(Color(0x00000000)),
              child: ListenableBuilder(
                listenable: Listenable.merge([
                  _triggerFocus,
                  BeuiInputModality.keyboard,
                ]),
                child: widget.trigger,
                builder: (context, child) => BeuiFocusRing(
                  focused:
                      _triggerFocus.hasFocus &&
                      BeuiInputModality.keyboard.value,
                  borderRadius: BorderRadius.circular(999),
                  child: child!,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// [color] in HSV. A gray keeps the hue of [previous] and black its saturation
/// too, which RGB cannot carry (source `rgbaToHsva`).
HSVColor _hsvOf(Color color, HSVColor previous) {
  final hsv = HSVColor.fromColor(color);
  if (previous.toColor().toARGB32() == color.toARGB32()) return previous;
  return HSVColor.fromAHSV(
    hsv.alpha,
    hsv.saturation == 0 ? previous.hue : hsv.hue,
    hsv.value == 0 ? previous.saturation : hsv.saturation,
    hsv.value,
  );
}

/// [hsv] in HSL, with its hue kept (source `hsvToHsl`).
HSLColor _hslOf(HSVColor hsv) {
  final l = hsv.value * (1 - hsv.saturation / 2);
  final room = l < 0.5 ? l : 1 - l;
  return HSLColor.fromAHSL(
    hsv.alpha,
    hsv.hue,
    room <= 0 ? 0 : ((hsv.value - l) / room).clamp(0.0, 1.0),
    l.clamp(0.0, 1.0),
  );
}

/// HSL back to HSV. Black keeps the saturation of [previous] (source
/// `hslToHsv`).
HSVColor _hsvOfHsl(HSLColor hsl, HSVColor previous) {
  final l = hsl.lightness;
  final v = l + hsl.saturation * (l < 0.5 ? l : 1 - l);
  return HSVColor.fromAHSV(
    hsl.alpha,
    hsl.hue,
    v == 0 ? previous.saturation : (2 * (1 - l / v)).clamp(0.0, 1.0),
    v.clamp(0.0, 1.0),
  );
}

@immutable
class _ColorPickerScope {
  const _ColorPickerScope({
    required this.t,
    required this.color,
    required this.hsv,
    required this.alpha,
    required this.enabled,
    required this.reduce,
    required this.onColor,
    required this.onHsv,
    required this.panelOffset,
    this.chipKey,
    this.open = false,
  });
  final BeuiTranslator t;
  final Color color;
  final HSVColor hsv;
  final bool alpha, enabled, reduce;
  final void Function(Color, {bool commit}) onColor;
  final void Function(HSVColor, {bool commit}) onHsv;

  /// Where the panel sits. The area morphs out of the chip from there.
  final Offset panelOffset;
  final GlobalKey? chipKey;
  final bool open;
}

class _ColorPickerInherited extends InheritedWidget {
  const _ColorPickerInherited({required this.scope, required super.child});
  final _ColorPickerScope scope;
  static _ColorPickerScope of(BuildContext context) {
    final inherited = context
        .dependOnInheritedWidgetOfExactType<_ColorPickerInherited>();
    assert(
      inherited != null,
      'Color picker parts must be inside BeuiColorPicker',
    );
    return inherited!.scope;
  }

  @override
  bool updateShouldNotify(_ColorPickerInherited old) =>
      scope.hsv != old.scope.hsv ||
      scope.alpha != old.scope.alpha ||
      scope.panelOffset != old.scope.panelOffset ||
      !mapEquals(scope.t.labels, old.scope.t.labels) ||
      scope.enabled != old.scope.enabled ||
      scope.open != old.scope.open ||
      scope.reduce != old.scope.reduce;
}

/// Saturation/value 2D control with arrow-key operation.
class BeuiColorPickerArea extends StatefulWidget {
  /// Creates the picker area.
  const BeuiColorPickerArea({this.label, super.key});

  /// Accessible name. Null uses the translated default.
  final String? label;

  @override
  State<BeuiColorPickerArea> createState() => _BeuiColorPickerAreaState();
}

class _BeuiColorPickerAreaState extends State<BeuiColorPickerArea> {
  Offset? _loupePosition;
  Color? _loupeColor;
  bool _focused = false;

  /// The color the running drag last asked for. It is what the drag commits,
  /// whether or not the parent took it.
  HSVColor? _gesture;

  void _showLoupe(Offset position, Size size, HSVColor hsv, double alpha) {
    final color = HSVColor.fromAHSV(
      alpha,
      hsv.hue,
      (position.dx / size.width).clamp(0.0, 1.0),
      (1 - position.dy / size.height).clamp(0.0, 1.0),
    ).toColor();
    setState(() {
      _loupePosition = position;
      _loupeColor = color;
    });
  }

  void _hideLoupe() {
    if (_loupePosition == null) return;
    setState(() {
      _loupePosition = null;
      _loupeColor = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scope = _ColorPickerInherited.of(context);
    final hsv = scope.hsv;
    final colors = BeuiColors.resolve(context);
    final thumbMotion = motionFor(context, beuiSpringLayout, isMovement: true);
    final thumbSurface = Container(
      width: 16,
      height: 16,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: scope.color,
        border: Border.all(color: colors.background, width: 2),
        boxShadow: [
          BoxShadow(
            color: colors.foreground.withValues(alpha: .22),
            blurRadius: 4,
          ),
        ],
      ),
    );
    final ringed = _focused && BeuiInputModality.keyboard.value
        ? BeuiFocusRing(
            focused: true,
            borderRadius: BorderRadius.circular(8),
            offset: 2,
            color: colors.foreground,
            child: thumbSurface,
          )
        : thumbSurface;
    final thumb = scope.chipKey == null
        ? ringed
        : _PickerReveal(
            open: scope.open,
            delay: const Duration(milliseconds: 220),
            duration: const Duration(milliseconds: 200),
            movement: false,
            child: ringed,
          );
    void update(Offset p, Size size) {
      scope.onHsv(
        _gesture = hsv
            .withSaturation((p.dx / size.width).clamp(0.0, 1.0))
            .withValue((1 - p.dy / size.height).clamp(0.0, 1.0)),
      );
    }

    void settle() {
      final color = _gesture;
      _gesture = null;
      if (color != null) scope.onHsv(color, commit: true);
    }

    return LayoutBuilder(
      builder: (context, box) {
        final size = Size(box.maxWidth, 160);
        String describe(double saturation) => scope.t('areaValue', {
          'saturation': (saturation * 100).round(),
          'brightness': (hsv.value * 100).round(),
        });
        void adjust(double delta) => scope.onHsv(
          hsv.withSaturation((hsv.saturation + delta).clamp(0.0, 1.0)),
          commit: true,
        );
        return Semantics(
          label: widget.label ?? scope.t('area'),
          value: describe(hsv.saturation),
          slider: true,
          enabled: scope.enabled,
          increasedValue: describe((hsv.saturation + .01).clamp(0.0, 1.0)),
          decreasedValue: describe((hsv.saturation - .01).clamp(0.0, 1.0)),
          onIncrease: scope.enabled ? () => adjust(.01) : null,
          onDecrease: scope.enabled ? () => adjust(-.01) : null,
          child: Focus(
            canRequestFocus: scope.enabled,
            onFocusChange: (focused) => setState(() => _focused = focused),
            onKeyEvent: (node, event) {
              if (!scope.enabled || event is KeyUpEvent) {
                return KeyEventResult.ignored;
              }
              final step = HardwareKeyboard.instance.isShiftPressed ? .1 : .01;
              var saturation = hsv.saturation;
              var brightness = hsv.value;
              switch (event.logicalKey) {
                case LogicalKeyboardKey.arrowLeft:
                  saturation -= step;
                case LogicalKeyboardKey.arrowRight:
                  saturation += step;
                case LogicalKeyboardKey.arrowDown:
                  brightness -= step;
                case LogicalKeyboardKey.arrowUp:
                  brightness += step;
                case LogicalKeyboardKey.home:
                  saturation = 0;
                case LogicalKeyboardKey.end:
                  saturation = 1;
                case LogicalKeyboardKey.pageDown:
                  brightness -= .1;
                case LogicalKeyboardKey.pageUp:
                  brightness += .1;
                default:
                  return KeyEventResult.ignored;
              }
              scope.onHsv(
                hsv
                    .withSaturation(saturation.clamp(0.0, 1.0))
                    .withValue(brightness.clamp(0.0, 1.0)),
                commit: true,
              );
              return KeyEventResult.handled;
            },
            child: MouseRegion(
              onExit: (_) => _hideLoupe(),
              child: Listener(
                onPointerDown: (event) =>
                    _showLoupe(event.localPosition, size, hsv, scope.color.a),
                onPointerMove: (event) =>
                    _showLoupe(event.localPosition, size, hsv, scope.color.a),
                onPointerUp: (_) => _hideLoupe(),
                onPointerCancel: (_) => _hideLoupe(),
                child: GestureDetector(
                  onPanDown: scope.enabled
                      ? (e) => update(e.localPosition, size)
                      : null,
                  onPanUpdate: scope.enabled
                      ? (e) => update(e.localPosition, size)
                      : null,
                  onPanEnd: scope.enabled ? (_) => settle() : null,
                  // A tap, or a drag that a scroll view took over: the color
                  // has already moved.
                  onPanCancel: scope.enabled ? settle : null,
                  excludeFromSemantics: true,
                  child: _PickerAreaMorph(
                    builder: (radius) => Stack(
                      clipBehavior: Clip.none,
                      children: [
                        ClipRRect(
                          borderRadius: radius,
                          child: SizedBox(
                            width: size.width,
                            height: size.height,
                            child: DecoratedBox(
                              key: const ValueKey('color-picker-spectrum'),
                              decoration: BoxDecoration(
                                borderRadius: radius,
                                color: HSVColor.fromAHSV(
                                  1,
                                  hsv.hue,
                                  1,
                                  1,
                                ).toColor(),
                              ),
                              child: Stack(
                                children: [
                                  const Positioned.fill(
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: [
                                            Colors.white,
                                            Color(0x00ffffff),
                                          ],
                                          begin: Alignment.centerLeft,
                                          end: Alignment.centerRight,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const Positioned.fill(
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: [
                                            Color(0x00000000),
                                            Colors.black,
                                          ],
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (thumbMotion is NoMotion)
                                    Positioned(
                                      left:
                                          (hsv.saturation * size.width).clamp(
                                            0,
                                            size.width,
                                          ) -
                                          8,
                                      top:
                                          ((1 - hsv.value) * size.height).clamp(
                                            0,
                                            size.height,
                                          ) -
                                          8,
                                      child: thumb,
                                    )
                                  else
                                    SingleMotionBuilder(
                                      value: hsv.saturation,
                                      motion: thumbMotion,
                                      builder: (context, saturation, child) =>
                                          SingleMotionBuilder(
                                            value: hsv.value,
                                            motion: thumbMotion,
                                            builder: (context, value, child) =>
                                                Positioned(
                                                  left:
                                                      (saturation * size.width)
                                                          .clamp(
                                                            0,
                                                            size.width,
                                                          ) -
                                                      8,
                                                  top:
                                                      ((1 - value) *
                                                              size.height)
                                                          .clamp(
                                                            0,
                                                            size.height,
                                                          ) -
                                                      8,
                                                  child: child!,
                                                ),
                                            child: child!,
                                          ),
                                      child: thumb,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (_loupePosition != null && !scope.reduce)
                          Positioned(
                            key: const ValueKey('color-picker-loupe'),
                            left: _loupePosition!.dx + 10,
                            top: _loupePosition!.dy - 50,
                            child: Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: _loupeColor,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 3,
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x55000000),
                                    blurRadius: 5,
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Hue slider.
class BeuiColorPickerHue extends StatelessWidget {
  /// Creates a hue slider.
  const BeuiColorPickerHue({this.label, super.key});

  /// Accessible name. Null uses the translated default.
  final String? label;
  @override
  Widget build(BuildContext context) =>
      _ColorSlider(label: label, alpha: false);
}

/// Alpha slider, hidden when alpha is disabled on the root.
class BeuiColorPickerAlpha extends StatelessWidget {
  /// Creates an alpha slider.
  const BeuiColorPickerAlpha({this.label, super.key});

  /// Accessible name. Null uses the translated default.
  final String? label;
  @override
  Widget build(BuildContext context) => _ColorSlider(label: label, alpha: true);
}

class _ColorSlider extends StatefulWidget {
  const _ColorSlider({required this.label, required this.alpha});
  final String? label;
  final bool alpha;

  @override
  State<_ColorSlider> createState() => _ColorSliderState();
}

class _ColorSliderState extends State<_ColorSlider> {
  bool _focused = false;

  /// The color the running drag last asked for, which it commits.
  HSVColor? _gesture;

  @override
  Widget build(BuildContext context) {
    final alpha = widget.alpha;
    final scope = _ColorPickerInherited.of(context);
    if (alpha && !scope.alpha) return const SizedBox.shrink();
    final hsv = scope.hsv;
    final value = alpha ? hsv.alpha : hsv.hue / 360;
    final colors = BeuiColors.resolve(context);
    HSVColor at(double t) => alpha ? hsv.withAlpha(t) : hsv.withHue(t * 360);
    void set(double dx, double width) =>
        scope.onHsv(_gesture = at((dx / width).clamp(0.0, 1.0)));
    void settle() {
      final color = _gesture;
      _gesture = null;
      if (color != null) scope.onHsv(color, commit: true);
    }

    final maximum = alpha ? 100.0 : 360.0;
    final step = 1 / maximum;
    final t = scope.t;
    String describe(double value) => alpha
        ? t('opacityValue', {'value': (value * 100).round()})
        : t('hueValue', {'value': (value * 360).round()});
    void adjust(double delta) {
      final t = ((value * maximum).round() / maximum + delta).clamp(0.0, 1.0);
      scope.onHsv(at(t), commit: true);
    }

    final thumb = BeuiFocusRing(
      focused: _focused && BeuiInputModality.keyboard.value,
      borderRadius: BorderRadius.circular(9),
      offset: 2,
      color: colors.foreground,
      child: _ColorSliderThumb(colors: colors),
    );
    return LayoutBuilder(
      builder: (context, box) => Semantics(
        label: widget.label ?? t(alpha ? 'opacity' : 'hue'),
        slider: true,
        enabled: scope.enabled,
        value: describe(value),
        increasedValue: describe((value + step).clamp(0.0, 1.0)),
        decreasedValue: describe((value - step).clamp(0.0, 1.0)),
        onIncrease: scope.enabled ? () => adjust(step) : null,
        onDecrease: scope.enabled ? () => adjust(-step) : null,
        child: Focus(
          canRequestFocus: scope.enabled,
          onFocusChange: (focused) => setState(() => _focused = focused),
          onKeyEvent: (node, event) {
            if (!scope.enabled || event is KeyUpEvent) {
              return KeyEventResult.ignored;
            }
            final step =
                (HardwareKeyboard.instance.isShiftPressed ? 10 : 1) / maximum;
            var next = (value * maximum).round() / maximum;
            switch (event.logicalKey) {
              case LogicalKeyboardKey.arrowLeft:
              case LogicalKeyboardKey.arrowDown:
                next -= step;
              case LogicalKeyboardKey.arrowRight:
              case LogicalKeyboardKey.arrowUp:
                next += step;
              case LogicalKeyboardKey.home:
                next = 0;
              case LogicalKeyboardKey.end:
                next = 1;
              case LogicalKeyboardKey.pageDown:
                next -= 10 / maximum;
              case LogicalKeyboardKey.pageUp:
                next += 10 / maximum;
              default:
                return KeyEventResult.ignored;
            }
            final t = next.clamp(0.0, 1.0);
            scope.onHsv(at(t), commit: true);
            return KeyEventResult.handled;
          },
          child: GestureDetector(
            onPanDown: scope.enabled
                ? (e) => set(e.localPosition.dx, box.maxWidth)
                : null,
            onPanUpdate: scope.enabled
                ? (e) => set(e.localPosition.dx, box.maxWidth)
                : null,
            onPanEnd: scope.enabled ? (_) => settle() : null,
            onPanCancel: scope.enabled ? settle : null,
            excludeFromSemantics: true,
            child: SizedBox(
              height: 14,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  Container(
                    height: 14,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      gradient: alpha
                          ? LinearGradient(
                              colors: [
                                scope.color.withValues(alpha: 0),
                                scope.color,
                              ],
                            )
                          : const LinearGradient(
                              colors: [
                                Color(0xffff0000),
                                Color(0xffffff00),
                                Color(0xff00ff00),
                                Color(0xff00ffff),
                                Color(0xff0000ff),
                                Color(0xffff00ff),
                                Color(0xffff0000),
                              ],
                            ),
                    ),
                  ),
                  if (scope.reduce)
                    Align(
                      alignment: Alignment((value * 2 - 1).clamp(-1.0, 1.0), 0),
                      child: thumb,
                    )
                  else
                    SingleMotionBuilder(
                      value: value,
                      motion: motionFor(
                        context,
                        beuiSpringLayout,
                        isMovement: true,
                      ),
                      builder: (context, position, child) => Align(
                        alignment: Alignment(
                          (position * 2 - 1).clamp(-1.0, 1.0),
                          0,
                        ),
                        child: child,
                      ),
                      child: thumb,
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

class _ColorSliderThumb extends StatelessWidget {
  const _ColorSliderThumb({required this.colors});
  final BeuiColors colors;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 18,
    height: 14,
    child: OverflowBox(
      minWidth: 18,
      maxWidth: 18,
      minHeight: 18,
      maxHeight: 18,
      child: Container(
        width: 18,
        height: 18,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: colors.background,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: [
            BoxShadow(
              color: colors.foreground.withValues(alpha: .2),
              blurRadius: 3,
            ),
          ],
        ),
      ),
    ),
  );
}

/// `h-9`, and taller when large text needs it.
double _fieldHeight(BuildContext context) =>
    math.max(36, MediaQuery.textScalerOf(context).scale(20) + 16);

/// Editable CSS hex text field; commits valid colors on Enter or focus loss.
class BeuiColorPickerHex extends StatefulWidget {
  /// Creates the hex input.
  const BeuiColorPickerHex({super.key});
  @override
  State<BeuiColorPickerHex> createState() => _BeuiColorPickerHexState();
}

class _BeuiColorPickerHexState extends State<BeuiColorPickerHex> {
  late final TextEditingController _controller;
  final _focus = FocusNode();
  bool _draft = false;
  int _rejects = 0;
  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
    _focus.addListener(() {
      if (!_focus.hasFocus && _draft) _settle();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scope = _ColorPickerInherited.of(context);
    final hex = beuiColorToHex(scope.color).substring(1).toUpperCase();
    if (!_draft && _controller.text != hex) _controller.text = hex;

    final field = SizedBox(
      height: _fieldHeight(context),
      child: CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): _revert},
        child: Semantics(
          label: scope.t('hex'),
          child: _FieldRing(
            focus: _focus,
            child: TextField(
              controller: _controller,
              focusNode: _focus,
              enabled: scope.enabled,
              maxLength: 9,
              onChanged: (text) {
                _draft = true;
                final raw = text.replaceFirst('#', '');
                final color = beuiColorFromHex(raw);
                // Live once six or eight digits are typed, as the source does.
                if ((raw.length == 6 || raw.length == 8) && color != null) {
                  scope.onColor(color);
                }
              },
              onSubmitted: (_) => _settle(),
              autocorrect: false,
              enableSuggestions: false,
              inputFormatters: const [_UpperCase()],
              decoration: _pillField(context, horizontal: 12, prefix: '#'),
              style: const TextStyle(
                fontFamily: 'Geist Mono',
                fontSize: 14,
                height: 20 / 14,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
      ),
    );
    return _RejectShake(serial: _rejects, child: field);
  }

  /// Escape drops a half-typed value and shows the color that is set.
  void _revert() {
    _draft = false;
    _controller.text = beuiColorToHex(
      _ColorPickerInherited.of(context).color,
    ).substring(1).toUpperCase();
    setState(() {});
  }

  void _settle() {
    if (!_draft) return;
    final scope = _ColorPickerInherited.of(context);
    final color = beuiColorFromHex(_controller.text);
    if (color != null) {
      scope.onColor(color, commit: true);
    } else {
      setState(() => _rejects++);
    }
    _draft = false;
    _controller.text = beuiColorToHex(
      color ?? scope.color,
    ).substring(1).toUpperCase();
  }
}

/// Shakes [child] sideways each time [serial] changes. Reduced motion holds it.
class _RejectShake extends StatefulWidget {
  const _RejectShake({required this.serial, required this.child});
  final int serial;
  final Widget child;
  @override
  State<_RejectShake> createState() => _RejectShakeState();
}

class _RejectShakeState extends State<_RejectShake>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shake;

  @override
  void initState() {
    super.initState();
    _shake = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
      value: 1,
    );
  }

  @override
  void didUpdateWidget(_RejectShake old) {
    super.didUpdateWidget(old);
    if (old.serial != widget.serial &&
        !MediaQuery.disableAnimationsOf(context)) {
      _shake.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _shake,
    child: widget.child,
    builder: (context, child) => Transform.translate(
      offset: Offset(
        beuiShakeOffset(_shake.value, const [
          0,
          -5,
          5,
          -3,
          3,
          0,
        ], Curves.easeInOut),
        0,
      ),
      child: child,
    ),
  );
}

/// Shows typed hex digits in capitals (source `uppercase`).
class _UpperCase extends TextInputFormatter {
  const _UpperCase();
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => newValue.copyWith(text: newValue.text.toUpperCase());
}

/// RGB or HSL channel editors.
class BeuiColorPickerChannels extends StatelessWidget {
  /// Creates channel inputs.
  const BeuiColorPickerChannels({this.format = BeuiColorFormat.rgb, super.key});

  /// Channel representation.
  final BeuiColorFormat format;
  @override
  Widget build(BuildContext context) {
    final scope = _ColorPickerInherited.of(context);
    final color = scope.color;
    final hsl = _hslOf(scope.hsv);
    final values = format == BeuiColorFormat.rgb
        ? [
            (color.r * 255.0).round().clamp(0, 255),
            (color.g * 255.0).round().clamp(0, 255),
            (color.b * 255.0).round().clamp(0, 255),
          ]
        : [
            (hsl.hue.round()),
            (hsl.saturation * 100).round(),
            (hsl.lightness * 100).round(),
          ];
    final t = scope.t;
    final labels = format == BeuiColorFormat.rgb
        ? [t('red'), t('green'), t('blue')]
        : [t('hue'), t('saturation'), t('lightness')];
    if (scope.alpha) {
      values.add((color.a * 100).round());
      labels.add(t('opacityPercent'));
    }
    return Row(
      children: [
        for (var i = 0; i < values.length; i++)
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(right: i < values.length - 1 ? 6 : 0),
              child: _ColorChannelInput(
                key: ValueKey('$format-$i'),
                enabled: scope.enabled,
                label: labels[i],
                // The letters are the same in every language.
                short: i == 3
                    ? 'A'
                    : (format == BeuiColorFormat.rgb ? 'RGB' : 'HSL')[i],
                value: values[i],
                max: i == 3
                    ? 100
                    : format == BeuiColorFormat.rgb
                    ? 255
                    : (i == 0 ? 360 : 100),
                onChanged: (n, commit) {
                  if (i == 3) {
                    scope.onHsv(scope.hsv.withAlpha(n / 100), commit: commit);
                  } else if (format == BeuiColorFormat.hsl) {
                    final next = switch (i) {
                      0 => hsl.withHue(n.toDouble()),
                      1 => hsl.withSaturation(n / 100),
                      _ => hsl.withLightness(n / 100),
                    };
                    scope.onHsv(_hsvOfHsl(next, scope.hsv), commit: commit);
                  } else {
                    scope.onColor(
                      Color.fromARGB(
                        (color.a * 255.0).round().clamp(0, 255),
                        i == 0 ? n : values[0],
                        i == 1 ? n : values[1],
                        i == 2 ? n : values[2],
                      ),
                      commit: commit,
                    );
                  }
                },
              ),
            ),
          ),
      ],
    );
  }
}

class _ColorChannelInput extends StatefulWidget {
  const _ColorChannelInput({
    required this.enabled,
    required this.label,
    required this.short,
    required this.value,
    required this.max,
    required this.onChanged,
    super.key,
  });
  final bool enabled;
  final String label, short;
  final int value, max;
  final void Function(int, bool) onChanged;
  @override
  State<_ColorChannelInput> createState() => _ColorChannelInputState();
}

class _ColorChannelInputState extends State<_ColorChannelInput> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  bool _draft = false;
  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus && _draft) _settle();
    });
  }

  void _settle() {
    if (!_draft) return;
    final value = (int.tryParse(_controller.text) ?? widget.value).clamp(
      0,
      widget.max,
    );
    widget.onChanged(value, true);
    setState(() => _draft = false);
  }

  void _nudge(int delta) {
    final value = (widget.value + delta).clamp(0, widget.max);
    _draft = false;
    _controller.text = '$value';
    widget.onChanged(value, true);
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_draft && _controller.text != '${widget.value}') {
      _controller.text = '${widget.value}';
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.arrowUp): () => _nudge(1),
            const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
                _nudge(-1),
            const SingleActivator(
              LogicalKeyboardKey.arrowUp,
              shift: true,
            ): () =>
                _nudge(10),
            const SingleActivator(
              LogicalKeyboardKey.arrowDown,
              shift: true,
            ): () =>
                _nudge(-10),
          },
          child: SizedBox(
            height: _fieldHeight(context),
            child: Semantics(
              label: widget.label,
              child: _FieldRing(
                focus: _focus,
                child: TextField(
                  enabled: widget.enabled,
                  focusNode: _focus,
                  controller: _controller,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(3),
                  ],
                  style: const TextStyle(
                    fontSize: 14,
                    height: 20 / 14,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                  decoration: _pillField(context, horizontal: 4),
                  onChanged: (text) {
                    _draft = true;
                    if (text.isNotEmpty) {
                      widget.onChanged(
                        int.parse(text).clamp(0, widget.max),
                        false,
                      );
                    }
                  },
                  onSubmitted: (_) => _settle(),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        ExcludeSemantics(
          child: Text(
            widget.short,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: BeuiColors.resolve(context).mutedForeground,
            ),
          ),
        ),
      ],
    );
  }
}

/// Selects between RGB and HSL channel display.
enum BeuiColorFormat { rgb, hsl }

/// Eye-dropper action. Draws nothing, as the source does where there is no
/// screen sampling: Flutter has no such API on any platform.
class BeuiColorPickerEyeDropper extends StatelessWidget {
  /// Creates the eye-dropper action.
  const BeuiColorPickerEyeDropper({this.label, super.key});

  /// Accessible label. Unused while no platform can sample the screen.
  final String? label;
  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// Preset swatch row.
class BeuiColorPickerPresets extends StatelessWidget {
  /// Creates preset swatches.
  const BeuiColorPickerPresets({required this.items, super.key});

  /// Preset colors.
  final List<BeuiColorPickerPresetItem> items;
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 10,
    runSpacing: 10,
    children: [for (final item in items) BeuiColorPickerPreset(item: item)],
  );
}

/// Applies one preset color.
class BeuiColorPickerPreset extends StatelessWidget {
  /// Creates a preset swatch.
  const BeuiColorPickerPreset({required this.item, super.key});

  /// Preset configuration.
  final BeuiColorPickerPresetItem item;
  @override
  Widget build(BuildContext context) {
    final scope = _ColorPickerInherited.of(context);
    final color = beuiColorFromHex(item.value);
    final selected =
        color != null && color.toARGB32() == scope.color.toARGB32();
    final colors = BeuiColors.resolve(context);
    // `-inset-[3px] border-2`: the ring sits outside the 24px dot.
    Widget ring(Color color, double inset) => Positioned(
      left: -inset,
      top: -inset,
      right: -inset,
      bottom: -inset,
      child: IgnorePointer(
        child: AnimatedContainer(
          duration: Duration(milliseconds: scope.reduce ? 0 : 180),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: color, width: 2),
          ),
        ),
      ),
    );
    return BeuiPressTarget(
      label: item.label ?? item.value,
      toggled: selected,
      available: scope.enabled && color != null,
      pressScale: 0.88,
      onActivate: (_) {
        if (color != null) scope.onColor(color, commit: true);
      },
      builder: (context, state) => Stack(
        clipBehavior: Clip.none,
        children: [
          _Dot(color: color ?? colors.mutedForeground, size: 24),
          ring(colors.foreground.withValues(alpha: selected ? 0.7 : 0), 3),
          if (state.focusVisible) ring(colors.foreground, 5),
        ],
      ),
    );
  }
}

/// Default trigger swatch that toggles the anchored dialog.
class BeuiColorPickerTrigger extends StatelessWidget {
  /// Creates a trigger. Pass [child] to replace the hexadecimal label.
  const BeuiColorPickerTrigger({this.child, super.key});

  /// Optional replacement label.
  final Widget? child;
  @override
  Widget build(BuildContext context) {
    final scope = _ColorPickerInherited.of(context);
    final colors = BeuiColors.resolve(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 40),
      padding: const EdgeInsets.only(left: 8, right: 16),
      decoration: BoxDecoration(
        color: colors.background,
        border: Border.all(color: colors.border),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              if (scope.open)
                SizedBox(
                  width: 24,
                  height: 24,
                  child: CustomPaint(
                    painter: BeuiDashedFramePainter(
                      color: colors.foreground.withValues(alpha: 0.2),
                      radius: 12,
                    ),
                  ),
                ),
              SizedBox.square(
                key: scope.chipKey,
                dimension: 24,
                child: scope.open && !scope.reduce
                    ? null
                    : _Dot(color: scope.color, size: 24),
              ),
            ],
          ),
          const SizedBox(width: 10),
          child ?? _TriggerHex(color: scope.color),
        ],
      ),
    );
  }
}

/// The hex beside the chip. The trigger glides wider when an opacity pair
/// joins it, and back when it goes.
class _TriggerHex extends StatefulWidget {
  const _TriggerHex({required this.color});
  final Color color;
  @override
  State<_TriggerHex> createState() => _TriggerHexState();
}

class _TriggerHexState extends State<_TriggerHex> {
  // The pair stays readable while it leaves.
  String _alpha = '';

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final hex = beuiColorToHex(widget.color).toUpperCase();
    final alpha = hex.substring(7);
    if (alpha.isNotEmpty) _alpha = alpha;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final style = TextStyle(
      fontFamily: 'Geist Mono',
      fontSize: 14,
      height: 20 / 14,
      color: colors.foreground,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Semantics(
      label: hex,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(hex.substring(0, 7), style: style),
          SingleMotionBuilder(
            value: alpha.isEmpty ? 0.0 : 1.0,
            motion: motionFor(context, beuiSpringLayout, isMovement: true),
            child: Text(
              _alpha,
              style: style.copyWith(color: colors.mutedForeground),
            ),
            builder: (context, v, child) {
              if (v <= 0.004) return const SizedBox.shrink();
              final p = v.clamp(0.0, 1.0);
              return ClipRect(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  widthFactor: p,
                  child: p >= 0.996
                      ? child
                      : Opacity(
                          opacity: p,
                          child: Transform.translate(
                            offset: Offset(reduce ? 0 : -4 * (1 - p), 0),
                            child: _blurred(reduce ? 0 : 3 * (1 - p), child!),
                          ),
                        ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Container marker for composing the picker body. In Flutter, provide its
/// child as [BeuiColorPicker.child].
class BeuiColorPickerContent extends StatelessWidget {
  /// Creates a content group.
  const BeuiColorPickerContent({required this.child, super.key});

  /// Content widgets.
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final scope = _ColorPickerInherited.of(context);
    final body = child;
    var row = 0;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: scope.chipKey == null || body is! Column
          ? body
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: body.crossAxisAlignment,
              children: [
                for (final item in body.children)
                  if (item is BeuiColorPickerArea || item is SizedBox)
                    item
                  else
                    _PickerReveal(
                      open: scope.open,
                      delay: Duration(milliseconds: 100 + 35 * ++row),
                      child: item,
                    ),
              ],
            ),
    );
  }
}

/// [child] under a CSS `blur([px])`.
Widget _blurred(double px, Widget child) {
  final sigma = beuiBlurSigma(math.max(0, px));
  return ImageFiltered(
    enabled: sigma > 0.05,
    imageFilter: ImageFilter.blur(
      sigmaX: sigma,
      sigmaY: sigma,
      tileMode: TileMode.decal,
    ),
    child: child,
  );
}

class _PickerReveal extends StatefulWidget {
  const _PickerReveal({
    required this.open,
    required this.delay,
    required this.child,
    this.movement = true,
    this.invert = false,
    this.duration = const Duration(milliseconds: 160),
  });
  final bool open;
  final Duration delay;
  final Widget child;
  final bool movement;
  final bool invert;
  final Duration duration;
  @override
  State<_PickerReveal> createState() => _PickerRevealState();
}

class _PickerRevealState extends State<_PickerReveal> {
  Timer? _timer;
  bool _visible = false;

  /// How far the child is from its place, 1 to 0. It holds still while the
  /// child leaves: the source only fades it out.
  double _away = 1;
  @override
  void initState() {
    super.initState();
    _retarget();
  }

  @override
  void didUpdateWidget(_PickerReveal old) {
    super.didUpdateWidget(old);
    if (old.open != widget.open) _retarget();
  }

  void _retarget() {
    _timer?.cancel();
    if (!widget.open) {
      _visible = false;
      return;
    }
    _timer = Timer(widget.delay, () {
      if (mounted) setState(() => _visible = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleMotionBuilder(
    value: _visible ? 1 : 0,
    from: 0,
    motion: CurvedMotion(
      widget.open ? widget.duration : const Duration(milliseconds: 100),
      beuiEaseOut,
    ),
    child: widget.child,
    builder: (context, p, child) {
      if (_visible || p <= 0) _away = 1 - p;
      return Opacity(
        opacity: (widget.invert ? 1 - p : p).clamp(0, 1),
        child: widget.movement && !MediaQuery.disableAnimationsOf(context)
            ? Transform.translate(
                offset: Offset(0, -6 * _away),
                child: _blurred(4 * _away, child!),
              )
            : child,
      );
    },
  );
}

class _PickerAreaMorph extends StatefulWidget {
  const _PickerAreaMorph({required this.builder});
  final Widget Function(BorderRadius) builder;
  @override
  State<_PickerAreaMorph> createState() => _PickerAreaMorphState();
}

class _PickerAreaMorphState extends State<_PickerAreaMorph> {
  final _areaKey = GlobalKey();
  Rect? _chip;
  @override
  Widget build(BuildContext context) {
    final scope = _ColorPickerInherited.of(context);
    if (scope.chipKey == null || scope.reduce) {
      return widget.builder(BorderRadius.circular(12));
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final area = _areaKey.currentContext?.findRenderObject() as RenderBox?;
      final chip =
          scope.chipKey?.currentContext?.findRenderObject() as RenderBox?;
      if (area != null && chip != null && area.hasSize && chip.hasSize) {
        final rect =
            area.globalToLocal(chip.localToGlobal(Offset.zero)) & chip.size;
        if (_chip != rect) setState(() => _chip = rect);
      }
    });
    return SizedBox(
      key: _areaKey,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final target = Offset.zero & Size(constraints.maxWidth, 160);
          if (_chip == null) {
            return Opacity(
              opacity: scope.chipKey?.currentContext == null ? 1 : 0,
              child: widget.builder(BorderRadius.circular(12)),
            );
          }
          return SingleMotionBuilder(
            value: scope.open ? 1 : 0,
            from: 0,
            motion: SpringMotion(
              SpringDescription.withDurationAndBounce(
                duration: const Duration(milliseconds: 500),
                bounce: .2,
              ),
            ),
            builder: (context, p, _) {
              final rect = Rect.lerp(_chip ?? target, target, p)!;
              final scaleX = rect.width / target.width;
              final scaleY = rect.height / target.height;
              const corner = 12.0;
              final radius = BorderRadius.all(
                Radius.elliptical(corner / scaleX, corner / scaleY),
              );
              return Transform(
                alignment: Alignment.topLeft,
                transform: Matrix4.identity()
                  ..translateByDouble(rect.left, rect.top, 0, 1)
                  ..scaleByDouble(scaleX, scaleY, 1, 1),
                child: Stack(
                  children: [
                    widget.builder(radius),
                    Positioned.fill(
                      child: IgnorePointer(
                        child: _PickerReveal(
                          open: scope.open,
                          invert: true,
                          delay: const Duration(milliseconds: 60),
                          duration: const Duration(milliseconds: 400),
                          movement: false,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: scope.color,
                              borderRadius: radius,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// Live color swatch displaying the current selection.
class BeuiColorPickerSwatch extends StatelessWidget {
  /// Creates a color swatch.
  const BeuiColorPickerSwatch({this.size = 36, super.key});

  /// Swatch edge length.
  final double size;
  @override
  Widget build(BuildContext context) {
    final scope = _ColorPickerInherited.of(context);
    return ExcludeSemantics(
      child: _Dot(color: scope.color, size: size),
    );
  }
}
