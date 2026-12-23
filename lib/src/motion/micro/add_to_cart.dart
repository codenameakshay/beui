import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../locale/beui_locale.dart';
import '../../sound/sound_provider.dart';
import '../../sound/sounds.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/icons.dart';
import '../digit_swap.dart';
import '_micro_button.dart';

/// English strings for [BeuiAddToCart]. Override per instance with `labels`, or
/// app-wide with `BeuiLocaleProvider` under the `AddToCart` namespace.
const beuiAddToCartMessages = <String, String>{
  'add': 'Add to cart',
  'increase': 'Add one',
  'decrease': 'Remove one',
  'remove': 'Remove from cart',
  'quantity': '{count} in cart',
};

/// The controls start this far toward the centre, so the stepper unfolds out
/// of the spot the label left, and folds back into it.
const _spread = 10.0;

/// An add to cart button that morphs into a quantity stepper: the pill resizes,
/// the label folds away, and minus and plus open out from the centre around a
/// rolling count. Removing the last item folds it back.
///
/// Controlled with [quantity] and [onQuantityChange], or uncontrolled with
/// [defaultQuantity].
class BeuiAddToCart extends StatefulWidget {
  /// Creates an add to cart button.
  const BeuiAddToCart({
    this.quantity,
    this.defaultQuantity = 0,
    this.onQuantityChange,
    this.max = 99,
    this.disabled = false,
    this.labels,
    this.sound = false,
    this.morphWidth = true,
    super.key,
  });

  /// Items in the cart, for controlled use. 0 shows the add button.
  final int? quantity;

  /// The initial quantity when uncontrolled. Default: 0.
  final int defaultQuantity;

  /// Called with the new quantity when an item is added or removed.
  final ValueChanged<int>? onQuantityChange;

  /// Most items one cart line can hold. Default: 99.
  final int max;

  /// Blocks adding and stepping, and dims the button. Default: false.
  final bool disabled;

  /// Overrides for built-in strings, keyed as in `AddToCart`.
  final Map<String, String>? labels;

  /// Plays a drop on add, a tick per step and a crumple on remove. Off by default.
  final bool sound;

  /// Resizes the pill to fit each face. Turn it off and give it a width, for
  /// example `w-full`, to keep one size in both states.
  final bool morphWidth;

  @override
  State<BeuiAddToCart> createState() => _BeuiAddToCartState();
}

class _BeuiAddToCartState extends State<BeuiAddToCart> {
  late int _internal = widget.defaultQuantity;
  bool _up = true;
  bool _moveFocus = false;
  bool _hoverMinus = false;
  bool _hoverPlus = false;
  final FocusNode _addFocus = FocusNode();
  final FocusNode _increaseFocus = FocusNode();

  @override
  void dispose() {
    _addFocus.dispose();
    _increaseFocus.dispose();
    super.dispose();
  }

  int get _quantity => widget.quantity ?? _internal;

  void _change(int next) {
    final quantity = _quantity;
    final clamped = math.max(0, math.min(widget.max, next));
    if (clamped == quantity) return;
    if (quantity == 0) {
      beuiPlaySound(context, BeuiSounds.drop, enabled: widget.sound);
    } else if (clamped == 0) {
      beuiPlaySound(context, BeuiSounds.delete, enabled: widget.sound);
    } else {
      beuiPlaySound(
        context,
        BeuiSounds.tick,
        enabled: widget.sound,
        pitch: clamped > quantity ? 1.1 : 0.9,
      );
    }
    // Focus follows the face the user's own press swapped in.
    if ((clamped > 0) != (quantity > 0)) _moveFocus = true;
    setState(() {
      _up = clamped > quantity;
      if (widget.quantity == null) _internal = clamped;
    });
    widget.onQuantityChange?.call(clamped);
  }

  @override
  Widget build(BuildContext context) {
    final t = BeuiTranslator.of(
      context,
      'AddToCart',
      beuiAddToCartMessages,
      widget.labels,
    );
    final reduce = MediaQuery.disableAnimationsOf(context);
    final colors = BeuiColors.resolve(context);
    final quantity = _quantity;
    final inCart = quantity > 0;
    final disabled = widget.disabled;
    final ink = colors.primaryForeground;
    final inherited = DefaultTextStyle.of(context).style;

    if (_moveFocus) {
      _moveFocus = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        (inCart ? _increaseFocus : _addFocus).requestFocus();
      });
    }

    // Every element of a face reads that face's one progress, from 0 to 1.
    Widget blurred(double p, Widget child) => ImageFiltered(
      imageFilter: microBlur(reduce ? 0 : 3 * (1 - p)),
      child: child,
    );

    Widget addFace(double progress) {
      final p = progress.clamp(0.0, 1.0);
      return Opacity(
        opacity: p,
        child: Transform.scale(
          scale: reduce ? 1 : 0.92 + 0.08 * p,
          child: blurred(
            p,
            SizedBox(
              height: 40,
              child: MicroPressable(
                label: t('add'),
                enabled: !disabled,
                dim: false,
                focusNode: _addFocus,
                pressScale: 1,
                borderRadius: BorderRadius.circular(999),
                onActivate: () => _change(1),
                // Centred on both axes, at the width of the label alone. The
                // pill is 40px tall, so an uncentred row would sit at the top.
                child: Center(
                  widthFactor: 1,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(LucideIcons.shopping_bag, size: 16, color: ink),
                        const SizedBox(width: 8),
                        Text(t('add')),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    // Minus and plus slide in from their own side while the stepper opens.
    Widget stepButton({
      required double progress,
      required String label,
      required bool enabled,
      required bool hovered,
      required ValueChanged<bool> onHover,
      required VoidCallback onActivate,
      required FocusNode? focusNode,
      required double offset,
      required Widget icon,
    }) {
      final p = progress.clamp(0.0, 1.0);
      return Opacity(
        opacity: p,
        child: Transform.translate(
          offset: Offset(reduce ? 0 : offset * (1 - p), 0),
          child: blurred(
            p,
            SizedBox.square(
              dimension: 32,
              child: MicroPressable(
                label: label,
                enabled: enabled,
                focusNode: focusNode,
                pressScale: 1,
                borderRadius: BorderRadius.circular(999),
                onHoverChanged: onHover,
                onActivate: onActivate,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: hovered
                        ? ink.withValues(alpha: 0.15)
                        : const Color(0x00000000),
                  ),
                  child: Center(child: icon),
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget stepperFace(double progress) {
      final p = progress.clamp(0.0, 1.0);
      return SizedBox(
        height: 40,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              stepButton(
                progress: p,
                label: quantity == 1 ? t('remove') : t('decrease'),
                enabled: !disabled,
                hovered: _hoverMinus,
                onHover: (value) => setState(() => _hoverMinus = value),
                onActivate: () => _change(quantity - 1),
                focusNode: null,
                offset: _spread,
                icon: MicroSwitch(
                  id: quantity == 1 ? 'trash' : 'minus',
                  // The new glyph rises into place from below. The old one leaves
                  // upward: source `initial: { y: 6 }`, `exit: { y: -6 }`.
                  face: (glyph) =>
                      _glyphStep(glyph, reduce ? 0 : 6, ink, quantity),
                  leave: (glyph) =>
                      _glyphStep(glyph, reduce ? 0 : -6, ink, quantity),
                ),
              ),
              Opacity(
                opacity: p,
                child: Semantics(
                  liveRegion: true,
                  label: t('quantity', {'count': quantity}),
                  excludeSemantics: true,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 32),
                    child: Center(
                      widthFactor: 1,
                      child: BeuiDigitSwap(
                        value: quantity,
                        direction: _up
                            ? BeuiDigitSwapDirection.up
                            : BeuiDigitSwapDirection.down,
                      ),
                    ),
                  ),
                ),
              ),
              stepButton(
                progress: p,
                label: t('increase'),
                enabled: !disabled && quantity < widget.max,
                hovered: _hoverPlus,
                onHover: (value) => setState(() => _hoverPlus = value),
                onActivate: () => _change(quantity + 1),
                focusNode: _increaseFocus,
                offset: -_spread,
                icon: Icon(LucideIcons.plus, size: 16, color: ink),
              ),
            ],
          ),
        ),
      );
    }

    final face = MicroSwitch(
      id: inCart ? 'stepper' : 'add',
      face: (progress) => inCart ? stepperFace(progress) : addFace(progress),
    );

    final pill = Opacity(
      opacity: disabled ? 0.5 : 1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.primary,
          borderRadius: BorderRadius.circular(999),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: SizedBox(
            height: 40,
            child: widget.morphWidth
                ? MicroMorphWidth(reduce: reduce, child: face)
                : face,
          ),
        ),
      ),
    );

    return DefaultTextStyle(
      style: inherited.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: ink,
      ),
      child: pill,
    );
  }
}

/// The minus or trash glyph at [progress]. [dy] is the offset at progress 0:
/// positive enters from below, negative leaves upward.
Widget _glyphStep(double progress, double dy, Color ink, int quantity) {
  final g = progress.clamp(0.0, 1.0);
  return Opacity(
    opacity: g,
    child: Transform.translate(
      offset: Offset(0, dy * (1 - g)),
      child: Icon(
        quantity == 1 ? LucideIcons.trash : LucideIcons.minus,
        size: 16,
        color: ink,
      ),
    ),
  );
}
