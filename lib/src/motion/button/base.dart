import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../sound/sound_provider.dart';
import '../../sound/sounds.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/motion.dart';
import '../_engine.dart';
import '../_input_modality.dart';

/// Visual style of a [BeuiButton].
enum BeuiButtonVariant {
  /// Filled, high-contrast call to action.
  primary,

  /// Bordered card surface.
  secondary,

  /// Text-only; tints on hover.
  ghost,

  /// Bordered, transparent fill.
  outline,
}

/// Size of a [BeuiButton].
enum BeuiButtonSize {
  /// Small — 32px tall.
  sm,

  /// Medium — 40px tall (default).
  md,

  /// Large — 48px tall.
  lg,

  /// Square 32px icon button.
  icon,
}

/// A spring-pressed button — the Flutter port of beUI's base `Button`.
///
/// Presses scale down (SPRING_PRESS) to 0.97. Hover changes colour only: a hover
/// scale blurs the label, and buttons are hovered far too often for movement to
/// earn its place. With [ripple] on, a Material-style ripple spawns from the
/// press point. With [sound] on, a soft press sound plays under the nearest
/// `BeuiSoundProvider`. Four [BeuiButtonVariant]s × four [BeuiButtonSize]s.
///
/// `onPressed: null` disables the button (dimmed, no input) — the Flutter idiom.
/// Reduced motion drops the press scale and suppresses the ripple.
class BeuiButton extends StatefulWidget {
  /// Creates a button.
  const BeuiButton({
    required this.child,
    this.onPressed,
    this.variant = BeuiButtonVariant.primary,
    this.size = BeuiButtonSize.md,
    this.pressScale = 0.97,
    this.enableHoverScale = false,
    this.ripple = false,
    this.sound = false,
    this.focusNode,
    this.borderRadius,
    this.width,
    super.key,
  });

  /// Button content (usually a [Text], or an [Icon] for [BeuiButtonSize.icon]).
  final Widget child;

  /// Tap/activation callback. Null disables the button.
  final VoidCallback? onPressed;

  /// Visual style.
  final BeuiButtonVariant variant;

  /// Size.
  final BeuiButtonSize size;

  /// Scale applied while pressed. Default 0.97.
  final double pressScale;

  /// Lift to 1.02 while hovered. Default false.
  ///
  /// Kept for callers that opt in. The source dropped its hover lift (the
  /// `whileHover` scale), so the default is no movement on hover.
  final bool enableHoverScale;

  /// Spawn a Material-style ripple from the press point. Off by default.
  final bool ripple;

  /// Play a soft press sound on a press or keyboard activation. Off by default;
  /// a `BeuiSoundProvider` can mute it app-wide.
  final bool sound;

  /// Optional external focus node.
  final FocusNode? focusNode;

  /// Corner radius override — the port of passing `rounded-*` in `className`.
  ///
  /// Defaults to `rounded-full` for every size, including the
  /// [BeuiButtonSize.icon] square. Callers that mirror a source usage
  /// overriding the class (e.g. approval-card's circular nav buttons) pass their
  /// own here.
  final BorderRadius? borderRadius;

  /// A fixed width with no side padding, for an icon in a labelled button's
  /// height (the source's `w-10 px-0`). Null hugs the content.
  final double? width;

  @override
  State<BeuiButton> createState() => _BeuiButtonState();
}

class _BeuiButtonState extends State<BeuiButton> {
  bool _pressed = false;
  bool _hovered = false;
  bool _focused = false;
  final List<_RippleData> _ripples = [];
  int _rippleId = 0;

  bool get _enabled => widget.onPressed != null;

  /// Focus ring only for keyboard focus, read through [BeuiInputModality].
  bool get _focusVisible => _focused && BeuiInputModality.keyboard.value;

  @override
  void initState() {
    super.initState();
    BeuiInputModality.attach();
    BeuiInputModality.keyboard.addListener(_onModality);
  }

  @override
  void dispose() {
    BeuiInputModality.keyboard.removeListener(_onModality);
    BeuiInputModality.detach();
    super.dispose();
  }

  void _onModality() {
    if (_focused && mounted) setState(() {});
  }

  /// Keyboard activation. A pointer press plays its sound on pointer down, so
  /// only this path sounds here.
  void _activateFromKeyboard() {
    if (!_enabled) return;
    beuiPlaySound(context, BeuiSounds.press, enabled: widget.sound);
    widget.onPressed?.call();
  }

  void _spawnRipple(Offset position, Size size) {
    final diameter = (size.width > size.height ? size.width : size.height) * 2;
    setState(() => _ripples.add(_RippleData(_rippleId++, position, diameter)));
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final spec = _SizeSpec.of(widget.size);
    final isIcon = widget.size == BeuiButtonSize.icon;

    final palette = buttonPalette(widget.variant, colors, _hovered && _enabled);

    final scaleTarget = !_enabled || reduce
        ? 1.0
        : _pressed
        ? widget.pressScale
        : _hovered && widget.enableHoverScale
        ? 1.02
        : 1.0;

    final radius =
        widget.borderRadius ??
        BorderRadius.circular(spec.height / 2); // rounded-full, icon too

    // Inherit the ambient family so the label renders in the app's typeface —
    // a plain `TextStyle` here would reset `fontFamily` to the platform default
    // (Roboto), because AnimatedDefaultTextStyle *replaces* the ambient style
    // rather than merging with it.
    final inherited = DefaultTextStyle.of(context).style;

    Widget content = AnimatedDefaultTextStyle(
      duration: const Duration(milliseconds: 150),
      style: TextStyle(
        fontFamily: inherited.fontFamily,
        fontFamilyFallback: inherited.fontFamilyFallback,
        fontSize: spec.textSize,
        fontWeight: FontWeight.w500,
        color: palette.text,
      ),
      child: IconTheme.merge(
        data: IconThemeData(color: palette.text, size: 16),
        child: widget.child,
      ),
    );

    // Size is static; only the surface colour transitions. Animating
    // width/height on AnimatedContainer would assert when the size prop changes
    // (lerp between a finite and an unbounded constraint).
    final width = widget.width ?? (isIcon ? spec.height : null);
    Widget box = ConstrainedBox(
      // The height is a minimum: large text makes the button taller.
      constraints: BoxConstraints(
        minHeight: spec.height,
        minWidth: width ?? 0,
        maxWidth: width ?? double.infinity,
      ),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        curve: Curves.ease,
        padding: isIcon || widget.width != null
            ? null
            : EdgeInsets.symmetric(horizontal: spec.padX),
        decoration: BoxDecoration(
          color: palette.background,
          border: palette.border == null
              ? null
              : Border.all(color: palette.border!),
          borderRadius: radius,
        ),
        // widthFactor: 1 hugs the content width (no `alignment` — that would
        // make the button greedily fill its parent's width); the content is
        // still centred vertically within the fixed height.
        child: Center(widthFactor: 1, heightFactor: 1, child: content),
      ),
    );

    if (widget.ripple) {
      box = ClipRRect(
        borderRadius: radius,
        child: Stack(
          children: [
            box,
            for (final r in _ripples)
              _Ripple(
                key: ValueKey(r.id),
                data: r,
                color: palette.text,
                onDone: () =>
                    setState(() => _ripples.removeWhere((x) => x.id == r.id)),
              ),
          ],
        ),
      );
    }

    // Focus ring (keyboard only) — an a11y addition over the source's plain
    // button. Always rendered (shadow toggled, not the widget) so toggling
    // focus never restructures the tree and resets descendant State.
    box = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: _focusVisible
            ? [
                BoxShadow(color: colors.focusRing, spreadRadius: 3),
                BoxShadow(color: colors.background, spreadRadius: 1),
              ]
            : null,
      ),
      child: box,
    );

    Widget scaled = SingleMotionBuilder(
      value: scaleTarget,
      motion: beuiSpringPress,
      builder: (context, scale, child) =>
          Transform.scale(scale: scale, child: child),
      child: Listener(
        onPointerDown: _enabled
            ? (event) {
                beuiPlaySound(context, BeuiSounds.press, enabled: widget.sound);
                setState(() => _pressed = true);
                if (widget.ripple && !reduce) {
                  final renderBox = context.findRenderObject() as RenderBox?;
                  if (renderBox != null) {
                    _spawnRipple(event.localPosition, renderBox.size);
                  }
                }
              }
            : null,
        onPointerUp: (_) {
          if (_pressed) setState(() => _pressed = false);
        },
        onPointerCancel: (_) {
          if (_pressed) setState(() => _pressed = false);
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onPressed,
          child: box,
        ),
      ),
    );

    // Always present (AnimatedOpacity, not a conditional Opacity wrapper) so
    // enabling/disabling never restructures the tree — a conditional wrapper
    // would reset the State of descendants (AnimatedSize / AnimatedSwitcher in
    // StatefulButton), making width/icon/text swaps jump instead of animate.
    scaled = AnimatedOpacity(
      opacity: _enabled ? 1.0 : 0.5,
      duration: const Duration(milliseconds: 150),
      child: scaled,
    );

    return Semantics(
      button: true,
      enabled: _enabled,
      child: FocusableActionDetector(
        enabled: _enabled,
        focusNode: widget.focusNode,
        mouseCursor: _enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _activateFromKeyboard();
              return null;
            },
          ),
        },
        onFocusChange: (v) => setState(() => _focused = v),
        // Hover is a MouseRegion, not onShowHoverHighlight: Flutter silences
        // that one after any touch, so a hovered button would stop answering.
        child: MouseRegion(
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: scaled,
        ),
      ),
    );
  }
}

/// Variant colours for a [BeuiButton]-family surface — the port of the
/// source's `VARIANT_CLASS`. Package-internal (not exported from
/// `lib/beui.dart`); shared by [BeuiButton] and `BeuiActionSwapButton`.
class ButtonPalette {
  /// Creates a palette.
  const ButtonPalette({
    required this.background,
    required this.text,
    this.border,
  });

  /// Surface fill colour.
  final Color background;

  /// Label/icon colour.
  final Color text;

  /// Border colour, or null for no border.
  final Color? border;
}

/// Resolves the [ButtonPalette] for [variant] at the ambient [c], tinted for
/// [hovered].
ButtonPalette buttonPalette(
  BeuiButtonVariant variant,
  BeuiColors c,
  bool hovered,
) {
  switch (variant) {
    case BeuiButtonVariant.primary:
      return ButtonPalette(
        background: hovered ? c.primary.withValues(alpha: 0.9) : c.primary,
        text: c.primaryForeground,
      );
    case BeuiButtonVariant.secondary:
      return ButtonPalette(
        background: c.card,
        text: c.foreground,
        border: c.border,
      );
    case BeuiButtonVariant.ghost:
      return ButtonPalette(
        background: hovered
            ? c.primary.withValues(alpha: 0.05)
            : Colors.transparent,
        text: hovered ? c.foreground : c.mutedForeground,
      );
    case BeuiButtonVariant.outline:
      return ButtonPalette(
        background: hovered
            ? c.primary.withValues(alpha: 0.05)
            : Colors.transparent,
        text: c.foreground,
        border: c.border,
      );
  }
}

class _SizeSpec {
  const _SizeSpec(this.height, this.padX, this.textSize);
  final double height;
  final double padX;
  final double textSize;

  static _SizeSpec of(BeuiButtonSize size) => switch (size) {
    BeuiButtonSize.sm => const _SizeSpec(32, 12, 12),
    BeuiButtonSize.md => const _SizeSpec(40, 20, 14),
    BeuiButtonSize.lg => const _SizeSpec(48, 24, 16),
    BeuiButtonSize.icon => const _SizeSpec(32, 0, 14),
  };
}

class _RippleData {
  const _RippleData(this.id, this.center, this.diameter);
  final int id;
  final Offset center;
  final double diameter;
}

/// A single press ripple: scales 0→1 while fading 0.3→0 over 0.8s (EASE_OUT).
class _Ripple extends StatefulWidget {
  const _Ripple({
    required this.data,
    required this.color,
    required this.onDone,
    super.key,
  });

  final _RippleData data;
  final Color color;
  final VoidCallback onDone;

  @override
  State<_Ripple> createState() => _RippleState();
}

class _RippleState extends State<_Ripple> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  )..forward();
  late final Animation<double> _t = CurvedAnimation(
    parent: _controller,
    curve: beuiEaseOut,
  );

  @override
  void initState() {
    super.initState();
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) widget.onDone();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    return AnimatedBuilder(
      animation: _t,
      builder: (context, _) => Positioned(
        left: d.center.dx - d.diameter / 2,
        top: d.center.dy - d.diameter / 2,
        width: d.diameter,
        height: d.diameter,
        child: IgnorePointer(
          child: Opacity(
            opacity: 0.3 * (1 - _t.value),
            child: Transform.scale(
              scale: _t.value,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: widget.color,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
