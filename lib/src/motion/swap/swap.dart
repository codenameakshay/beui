import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../locale/beui_locale.dart';
import '../../overlay/beui_overlay.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/icons.dart';
import '../../tokens/motion.dart';
import '../_engine.dart';
import '../_format.dart';
import '../_press_target.dart';
import '../_spinner.dart';
import '../tooltip.dart';
import '_swap_text.dart';
import 'data.dart';
import 'models.dart';
import 'token_picker.dart';

export 'data.dart';
export 'models.dart';

/// Flip-arrow spring (source `SPRING_LAYOUT`, 360 · 32 · 0.6).
const _flipSpring = beuiSpringLayout;

String _sanitizeAmount(String v) {
  final cleaned = v.replaceAll(RegExp(r'[^0-9.]'), '');
  final parts = cleaned.split('.');
  if (parts.length <= 1) return cleaned;
  return '${parts.first}.${parts.sublist(1).join()}';
}

/// The raw, ungrouped numeric string for [n] — mirrors JS `String(number)`:
/// whole numbers drop the trailing `.0` (`4521.0` → "4521"), fractions keep
/// their digits (`1.245` → "1.245"). Unlike [formatAmount] it never inserts
/// thousands separators, so the result stays parseable by [double.tryParse].
/// Used by the MAX affordance the same way source `field.tsx` uses
/// `String(token.balance)`.
String _rawAmount(double n) {
  if (!n.isFinite) return '0';
  if (n == n.roundToDouble() && n.abs() < 1e18) return n.toInt().toString();
  final text = n.toString();
  // A very small or large balance prints as 1e-7. The field takes digits and a
  // point only, so that would be read as 17.
  if (!text.contains('e')) return text;
  return n
      .toStringAsFixed(18)
      .replaceFirst(RegExp(r'0+$'), '')
      .replaceFirst(RegExp(r'\.$'), '');
}

String formatAmount(double n, [int max = 6]) {
  if (!n.isFinite || n == 0) return '0';
  String trim(String s) => s.contains('.')
      ? s.replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '')
      : s;
  if (n >= 1000) {
    final fixed = trim(n.toStringAsFixed(2));
    final parts = fixed.split('.');
    final grouped = beuiGroupThousands(parts.first);
    return parts.length > 1 ? '$grouped.${parts[1]}' : grouped;
  }
  return trim(n.toStringAsFixed(max));
}

bool _isValidAddress(String v) {
  if (RegExp(r'^0x[0-9a-fA-F]{40}$').hasMatch(v)) return true;
  if (RegExp(r'\.(eth|sol|bnb)$').hasMatch(v) && v.length > 5) return true;
  return false;
}

/// A cross-chain swap widget: chain/token selectors, live quoting shimmer,
/// flip, destination address, and an in-card token-picker sheet — the Flutter
/// port of beUI's `MultiChainSwap` block.
///
/// Demo-grade like the source: the "quote" is `usd(from)/usd(to)` behind a
/// 450ms shimmer, and the action button doesn't submit anywhere.
class BeuiMultiChainSwap extends StatefulWidget {
  /// Creates a swap card.
  const BeuiMultiChainSwap({
    this.chains = beuiDefaultSwapChains,
    this.tokens = beuiDefaultSwapTokens,
    this.defaultFromId = 'eth-eth',
    this.defaultToId = 'sol-sol',
    this.networkFee = '\$0.42',
    this.slippage = '0.50%',
    this.eta = '≈ 24s',
    this.labels,
    super.key,
  });

  /// Selectable chains.
  final List<BeuiChain> chains;

  /// Selectable tokens.
  final List<BeuiToken> tokens;

  /// Initial pay-side token id.
  final String defaultFromId;

  /// Initial receive-side token id.
  final String defaultToId;

  /// Demo network-fee figure shown in the quote row. Demo-grade like the rest
  /// of this widget: a display string, not a live estimate.
  final String networkFee;

  /// Demo slippage figure shown in the quote row.
  final String slippage;

  /// Demo ETA figure shown in the quote row.
  final String eta;

  /// Overrides for the built-in strings. Keys are in the library's English
  /// defaults (see `swap/_swap_text.dart`).
  final BeuiMessages? labels;

  @override
  State<BeuiMultiChainSwap> createState() => _BeuiMultiChainSwapState();
}

class _BeuiMultiChainSwapState extends State<BeuiMultiChainSwap> {
  late String _fromId = widget.defaultFromId;
  late String _toId = widget.defaultToId;
  final TextEditingController _amount = TextEditingController(text: '1');
  double _flipRot = 0;
  bool _quoting = false;
  Timer? _quoteTimer;
  BeuiTokenSide? _picking;
  bool _showDest = false;
  final TextEditingController _dest = TextEditingController();
  final FocusNode _destFocus = FocusNode();

  /// The two token buttons: the picker gives focus back to the one it came from.
  final Map<BeuiTokenSide, FocusNode> _tokenFocus = {
    for (final side in BeuiTokenSide.values) side: FocusNode(),
  };

  BeuiToken _token(String id) => widget.tokens.firstWhere((t) => t.id == id);
  BeuiChain _chain(String id) => widget.chains.firstWhere((c) => c.id == id);

  double get _numericAmount => double.tryParse(_amount.text) ?? 0;

  @override
  void dispose() {
    _quoteTimer?.cancel();
    _amount.dispose();
    _dest.dispose();
    _destFocus.dispose();
    for (final node in _tokenFocus.values) {
      node.dispose();
    }
    super.dispose();
  }

  void _closePicker() {
    final side = _picking;
    if (side == null) return;
    setState(() => _picking = null);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _tokenFocus[side]!.requestFocus();
    });
  }

  void _toggleDest() {
    setState(() {
      if (_showDest) _dest.clear();
      _showDest = !_showDest;
    });
    if (!_showDest) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _showDest) _destFocus.requestFocus();
    });
  }

  /// 450ms shimmer while the demo "quote" refreshes (source effect).
  void _requote() {
    _quoteTimer?.cancel();
    if (_numericAmount == 0) {
      // Nothing to quote: an earlier shimmer must not run on over the zero.
      if (_quoting) setState(() => _quoting = false);
      return;
    }
    setState(() => _quoting = true);
    _quoteTimer = Timer(const Duration(milliseconds: 450), () {
      if (mounted) setState(() => _quoting = false);
    });
  }

  void _flip() {
    setState(() {
      _flipRot += 180;
      final from = _fromId;
      _fromId = _toId;
      _toId = from;
    });
    _requote();
  }

  void _pickToken(String id) {
    final picking = _picking;
    if (picking == null) return;
    setState(() {
      if (picking == BeuiTokenSide.from) {
        if (id == _toId) _toId = _fromId;
        _fromId = id;
      } else {
        if (id == _fromId) _fromId = _toId;
        _toId = id;
      }
    });
    _closePicker();
    _requote();
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final tr = BeuiTranslator.of(
      context,
      'swap',
      beuiSwapMessages,
      widget.labels,
    );
    final from = _token(_fromId);
    final to = _token(_toId);
    final rate = (from.usd != null && to.usd != null && to.usd! > 0)
        ? from.usd! / to.usd!
        : 1.0;
    final toAmount = _numericAmount * rate;

    final body = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Header: h-12, border-b, px-3.
        Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: colors.border.withValues(alpha: colors.border.a * 0.5),
              ),
            ),
          ),
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  tr('title'),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    letterSpacing: -0.2,
                    color: colors.foreground,
                  ),
                ),
              ),
              const Spacer(),
              BeuiPressTarget(
                label: tr('settings'),
                pressScale: 0.97,
                ringRadius: 16,
                onActivate: (_) {},
                builder: (context, state) => _HoverCircle(
                  hovered: state.hovered,
                  size: 32,
                  colors: colors,
                  child: Icon(
                    LucideIcons.settings,
                    size: 16,
                    color: state.hovered
                        ? colors.foreground
                        : colors.mutedForeground,
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16), // p-4
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Fields with the flip button floating on their seam.
              Stack(
                alignment: Alignment.center,
                children: [
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    // gap-1.5 (6) + the flip wrapper's own `-my-4` box
                    // (h-9 36px less 32px of negative margin = 4) + gap-1.5.
                    spacing: 16,
                    children: [
                      _Field(
                        side: BeuiTokenSide.from,
                        token: from,
                        chain: _chain(from.chainId),
                        amountController: _amount,
                        value: _numericAmount,
                        quoting: false,
                        reduce: reduce,
                        colors: colors,
                        onAmountChanged: (_) {
                          setState(() {});
                          _requote();
                        },
                        pickerFocus: _tokenFocus[BeuiTokenSide.from]!,
                        onOpenPicker: () =>
                            setState(() => _picking = BeuiTokenSide.from),
                      ),
                      _Field(
                        side: BeuiTokenSide.to,
                        token: to,
                        chain: _chain(to.chainId),
                        amountText: toAmount > 0 ? formatAmount(toAmount) : '',
                        value: toAmount,
                        quoting: _quoting,
                        reduce: reduce,
                        colors: colors,
                        pickerFocus: _tokenFocus[BeuiTokenSide.to]!,
                        onOpenPicker: () =>
                            setState(() => _picking = BeuiTokenSide.to),
                      ),
                    ],
                  ),
                  _FlipButton(
                    rotation: _flipRot,
                    reduce: reduce,
                    colors: colors,
                    onPressed: _flip,
                  ),
                ],
              ),
              const SizedBox(height: 18), // gap-1.5 + mt-3
              _QuoteRow(
                from: from,
                to: to,
                rate: rate,
                quoting: _quoting,
                colors: colors,
                networkFee: widget.networkFee,
                slippage: widget.slippage,
                eta: widget.eta,
              ),
              const SizedBox(height: 10), // gap-1.5 + mt-1
              _DestinationRow(
                show: _showDest,
                controller: _dest,
                reduce: reduce,
                colors: colors,
                focusNode: _destFocus,
                onToggle: _toggleDest,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 18), // gap-1.5 + mt-3
              _ActionButton(
                from: from,
                to: to,
                amount: _numericAmount,
                destAddress: _dest.text,
                reduce: reduce,
                colors: colors,
              ),
            ],
          ),
        ),
      ],
    );

    // The picker is card-local (the source's absolute sheet), so the whole
    // card is a Stack the sheet slides within.
    return BeuiSwapText(
      t: tr,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: colors.card,
            border: Border.all(
              color: colors.border.withValues(alpha: colors.border.a * 0.2),
            ),
            borderRadius: BorderRadius.circular(24), // rounded-3xl
          ),
          // Escape goes through the overlay's shared stack, so inside a dialog
          // it closes the sheet and not the dialog.
          child: BeuiOverlay(
            open: _picking != null,
            barrier: false,
            trapFocus: false,
            onDismiss: _closePicker,
            overlayBuilder: (_, _, _) => const SizedBox.shrink(),
            child: Stack(
              children: [
                // A modal sheet: nothing behind it takes focus or is read out.
                ExcludeFocus(
                  excluding: _picking != null,
                  child: ExcludeSemantics(
                    excluding: _picking != null,
                    child: body,
                  ),
                ),
                BeuiTokenPicker(
                  open: _picking != null,
                  side: _picking,
                  chains: widget.chains,
                  tokens: widget.tokens,
                  selectedId: _picking == BeuiTokenSide.from ? _fromId : _toId,
                  onPick: _pickToken,
                  onClose: _closePicker,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.side,
    required this.token,
    required this.chain,
    required this.quoting,
    required this.reduce,
    required this.colors,
    required this.onOpenPicker,
    required this.pickerFocus,
    required this.value,
    this.amountController,
    this.amountText,
    this.onAmountChanged,
  });

  final BeuiTokenSide side;
  final BeuiToken token;
  final BeuiChain chain;
  final TextEditingController? amountController;
  final String? amountText;

  /// The amount as a number. The text is grouped, and "3,120" does not parse.
  final double value;
  final bool quoting;
  final bool reduce;
  final BeuiColors colors;
  final ValueChanged<String>? onAmountChanged;
  final VoidCallback onOpenPicker;
  final FocusNode pickerFocus;

  bool get _editable => amountController != null;

  @override
  Widget build(BuildContext context) {
    final amount = _editable ? amountController!.text : (amountText ?? '');
    final usdValue = value * (token.usd ?? 0);
    final t = BeuiSwapText.of(context);
    final name = t(side == BeuiTokenSide.from ? 'youPay' : 'youGet');
    final amountStyle = TextStyle(
      fontSize: 24, // text-2xl font-medium tracking-tight
      height: 32 / 24,
      fontWeight: FontWeight.w500,
      letterSpacing: -0.6,
      fontFeatures: const [FontFeature.tabularFigures()],
      color: colors.foreground,
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14), // p-3.5
      decoration: BoxDecoration(
        color: colors.background.withValues(alpha: 0.4),
        border: Border.all(
          color: colors.border.withValues(alpha: colors.border.a * 0.5),
        ),
        borderRadius: BorderRadius.circular(16), // rounded-2xl
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // The amount carries this name.
          ExcludeSemantics(
            child: Text(
              name.toUpperCase(),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.55, // tracking-wider
                color: colors.mutedForeground,
              ),
            ),
          ),
          const SizedBox(height: 8), // mb-2
          Row(
            spacing: 12, // gap-3
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_editable)
                      Semantics(
                        label: name,
                        child: TextField(
                          controller: amountController,
                          onChanged: (v) {
                            final sanitized = _sanitizeAmount(v);
                            if (sanitized != v) {
                              amountController!.value = TextEditingValue(
                                text: sanitized,
                                selection: TextSelection.collapsed(
                                  offset: sanitized.length,
                                ),
                              );
                            }
                            onAmountChanged?.call(sanitized);
                          },
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          style: amountStyle,
                          cursorColor: colors.foreground,
                          decoration: InputDecoration(
                            isCollapsed: true,
                            border: InputBorder.none,
                            hintText: '0',
                            hintStyle: amountStyle.copyWith(
                              color: colors.mutedForeground.withValues(
                                alpha: 0.6,
                              ),
                            ),
                          ),
                        ),
                      )
                    else
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 36), // h-9
                        child: Row(
                          spacing: 8,
                          children: [
                            // Quote shimmer: dim + 2px blur while refreshing.
                            Flexible(
                              child: _QuoteShimmer(
                                quoting: quoting,
                                reduce: reduce,
                                child: Semantics(
                                  label: name,
                                  child: Text(
                                    amount.isEmpty ? '0' : amount,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: amountStyle,
                                  ),
                                ),
                              ),
                            ),
                            AnimatedSwitcher(
                              duration: const Duration(milliseconds: 140),
                              switchInCurve: beuiEaseOut,
                              switchOutCurve: beuiEaseOut,
                              transitionBuilder: (child, animation) =>
                                  FadeTransition(
                                    opacity: animation,
                                    child: reduce
                                        ? child
                                        : ScaleTransition(
                                            scale: Tween<double>(
                                              begin: 0.85,
                                              end: 1,
                                            ).animate(animation),
                                            child: child,
                                          ),
                                  ),
                              child: quoting
                                  ? BeuiSpinner(
                                      size: 16,
                                      color: colors.mutedForeground,
                                    )
                                  : const SizedBox.shrink(),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 4),
                    Text(
                      '≈ \$${formatAmount(usdValue, 2)}',
                      style: TextStyle(
                        fontSize: 11,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: colors.mutedForeground,
                      ),
                    ),
                  ],
                ),
              ),
              _TokenButton(
                token: token,
                chain: chain,
                colors: colors,
                focusNode: pickerFocus,
                onPressed: onOpenPicker,
              ),
            ],
          ),
          const SizedBox(height: 8), // mt-2
          Row(
            children: [
              Icon(LucideIcons.wallet, size: 12, color: colors.mutedForeground),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  '${(token.balance ?? 0) > 0 ? formatAmount(token.balance!) : '0.00'}'
                  ' · ${chain.name}',
                  style: TextStyle(
                    fontSize: 11,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: colors.mutedForeground,
                  ),
                ),
              ),
              if (side == BeuiTokenSide.from && (token.balance ?? 0) > 0)
                BeuiPressTarget(
                  label: t('max'),
                  ringRadius: 999,
                  onActivate: (_) {
                    // Source sets `String(token.balance)`: the raw number, as
                    // a grouped "4,521" would not parse again.
                    final text = _sanitizeAmount(_rawAmount(token.balance!));
                    amountController?.text = text;
                    onAmountChanged?.call(text);
                  },
                  builder: (context, state) => Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: state.hovered
                          ? colors.muted.withValues(alpha: colors.muted.a * 0.6)
                          : null,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      t('max').toUpperCase(),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.55,
                        color: state.hovered
                            ? colors.foreground
                            : colors.mutedForeground,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Dim + blur while the quote refreshes (source: opacity 0.55, blur 2px,
/// 180ms EASE_OUT). Reduced motion keeps the dim only.
class _QuoteShimmer extends StatelessWidget {
  const _QuoteShimmer({
    required this.quoting,
    required this.reduce,
    required this.child,
  });

  final bool quoting;
  final bool reduce;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: quoting ? 1 : 0),
      duration: const Duration(milliseconds: 180),
      curve: beuiEaseOut,
      child: child,
      builder: (context, v, child) {
        final sigma = reduce ? 0.0 : beuiBlurSigma(2) * v;
        return Opacity(
          opacity: 1 - 0.45 * v,
          child: ImageFiltered(
            enabled: sigma > 0.05,
            imageFilter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
            child: child,
          ),
        );
      },
    );
  }
}

/// A round button face with the header's hover tint (`hover:bg-muted/60`).
class _HoverCircle extends StatelessWidget {
  const _HoverCircle({
    required this.hovered,
    required this.size,
    required this.colors,
    required this.child,
  });

  final bool hovered;
  final double size;
  final BeuiColors colors;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: hovered
          ? colors.muted.withValues(alpha: colors.muted.a * 0.6)
          : null,
    ),
    child: child,
  );
}

class _TokenButton extends StatelessWidget {
  const _TokenButton({
    required this.token,
    required this.chain,
    required this.colors,
    required this.focusNode,
    required this.onPressed,
  });

  final BeuiToken token;
  final BeuiChain chain;
  final BeuiColors colors;
  final FocusNode focusNode;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return BeuiPressTarget(
      label: token.symbol,
      pressScale: 0.97,
      ringRadius: 20,
      focusNode: focusNode,
      onActivate: (_) => onPressed(),
      builder: (context, _) => Container(
        constraints: const BoxConstraints(minHeight: 40), // h-10
        padding: const EdgeInsets.only(left: 4, right: 10),
        decoration: BoxDecoration(
          color: colors.card,
          border: Border.all(color: colors.border),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 8, // gap-2
          children: [
            SwapTokenDot(token: token, chain: chain, colors: colors),
            Text(
              token.symbol,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: colors.foreground,
              ),
            ),
            Icon(
              LucideIcons.chevron_down,
              size: 14,
              color: colors.mutedForeground,
            ),
          ],
        ),
      ),
    );
  }
}

class _FlipButton extends StatelessWidget {
  const _FlipButton({
    required this.rotation,
    required this.reduce,
    required this.colors,
    required this.onPressed,
  });

  final double rotation;
  final bool reduce;
  final BeuiColors colors;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final reverse = BeuiSwapText.of(context)('reverse');
    final flipMotion = motionFor(context, _flipSpring, isMovement: true);
    return BeuiTooltip(
      content: Text(reverse),
      side: BeuiTooltipSide.right,
      child: BeuiPressTarget(
        label: reverse,
        pressScale: 0.9,
        ringRadius: 18,
        onActivate: (_) => onPressed(),
        builder: (context, _) => SingleMotionBuilder(
          value: reduce ? 0.0 : rotation,
          motion: flipMotion,
          // Inactive under reduced motion so the controller snaps straight to 0
          // instead of NoMotion's freeze-in-place.
          active: flipMotion is! NoMotion,
          builder: (context, deg, child) =>
              Transform.rotate(angle: deg * math.pi / 180, child: child),
          child: Container(
            width: 36, // h-9 w-9
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              // `bg-muted`, over the card so the seam does not show through.
              color: Color.alphaBlend(colors.muted, colors.card),
              border: Border.all(color: colors.card, width: 3),
              shape: BoxShape.circle,
            ),
            child: Icon(
              LucideIcons.arrow_down_up,
              size: 14,
              color: colors.foreground,
            ),
          ),
        ),
      ),
    );
  }
}

class _QuoteRow extends StatelessWidget {
  const _QuoteRow({
    required this.from,
    required this.to,
    required this.rate,
    required this.quoting,
    required this.colors,
    required this.networkFee,
    required this.slippage,
    required this.eta,
  });

  final BeuiToken from;
  final BeuiToken to;
  final double rate;
  final bool quoting;
  final BeuiColors colors;
  final String networkFee;
  final String slippage;
  final String eta;

  @override
  Widget build(BuildContext context) {
    final t = BeuiSwapText.of(context);
    final label = TextStyle(fontSize: 11, color: colors.mutedForeground);
    final value = TextStyle(
      fontSize: 11,
      fontFeatures: const [FontFeature.tabularFigures()],
      color: colors.foreground,
    );

    Widget row(String name, Widget trailing) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(name, style: label)),
          const SizedBox(width: 16),
          Flexible(
            flex: 2,
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              heightFactor: 1,
              child: trailing,
            ),
          ),
        ],
      ),
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        color: colors.background.withValues(alpha: 0.4),
        border: Border.all(
          color: colors.border.withValues(alpha: colors.border.a * 0.5),
        ),
        borderRadius: BorderRadius.circular(16), // rounded-2xl
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          row(
            t('rate'),
            quoting
                ? BeuiSpinner(size: 12, color: colors.mutedForeground)
                : Text(
                    '1 ${from.symbol} ≈ ${formatAmount(rate)} ${to.symbol}',
                    style: value,
                  ),
          ),
          row(t('networkFee'), Text(networkFee, style: value)),
          row(t('slippage'), Text(slippage, style: value)),
          row(t('eta'), Text(eta, style: value)),
        ],
      ),
    );
  }
}

class _DestinationRow extends StatelessWidget {
  const _DestinationRow({
    required this.show,
    required this.controller,
    required this.reduce,
    required this.colors,
    required this.focusNode,
    required this.onToggle,
    required this.onChanged,
  });

  final bool show;
  final TextEditingController controller;
  final bool reduce;
  final BeuiColors colors;
  final FocusNode focusNode;
  final VoidCallback onToggle;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = BeuiSwapText.of(context);
    final address = controller.text;
    final hasAddress = address.isNotEmpty;
    final valid = _isValidAddress(address);
    final caption = show && hasAddress && valid
        ? t('sendTo', {'address': beuiTruncateAddress(address)})
        : t('sendToOther');
    final heightMotion = motionFor(
      context,
      const CurvedMotion(Duration(milliseconds: 220), beuiEaseOut),
      isMovement: true,
    );

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colors.background.withValues(alpha: 0.4),
        border: Border.all(
          color: colors.border.withValues(alpha: colors.border.a * 0.5),
        ),
        borderRadius: BorderRadius.circular(16), // rounded-2xl
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          BeuiPressTarget(
            label: caption,
            expanded: show,
            ringRadius: 15,
            onActivate: (_) => onToggle(),
            builder: (context, state) {
              final ink = state.hovered
                  ? colors.foreground
                  : colors.mutedForeground;
              return Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Icon(LucideIcons.send, size: 14, color: ink),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        caption,
                        style: TextStyle(fontSize: 12, color: ink),
                      ),
                    ),
                    AnimatedRotation(
                      turns: !reduce && show ? 0.5 : 0,
                      duration: const Duration(milliseconds: 200),
                      curve: beuiEaseOut,
                      child: Icon(
                        LucideIcons.chevron_down,
                        size: 14,
                        color: ink,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          // Height auto expand, 220ms EASE_OUT (fade-only under reduce).
          SingleMotionBuilder(
            value: show ? 1.0 : 0.0,
            motion: heightMotion,
            // Inactive under reduced motion so the controller snaps straight
            // to target instead of NoMotion's freeze-in-place — the opacity
            // read below (`Opacity(opacity: t, …)`) is not itself gated on
            // `reduce`, so it needs `t` to stay in sync.
            active: heightMotion is! NoMotion,
            builder: (context, raw, child) {
              final t = raw.clamp(0.0, 1.0);
              if (t <= 0.001) return const SizedBox.shrink();
              return ClipRect(
                child: Align(
                  alignment: Alignment.topCenter,
                  heightFactor: reduce ? 1 : t,
                  child: Opacity(opacity: t, child: child),
                ),
              );
            },
            child: Container(
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: colors.border.withValues(
                      alpha: colors.border.a * 0.5,
                    ),
                  ),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12, // px-3 py-2
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  border: Border.all(
                    color: hasAddress && !valid
                        ? colors.destructive.withValues(alpha: 0.4)
                        : colors.border,
                  ),
                  // Source `rounded-full`.
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  spacing: 8,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: controller,
                        focusNode: focusNode,
                        autocorrect: false,
                        enableSuggestions: false,
                        onChanged: (v) => onChanged(v.trim()),
                        style: TextStyle(
                          fontSize: 12,
                          fontFamily: 'monospace',
                          color: colors.foreground,
                        ),
                        cursorColor: colors.foreground,
                        decoration: InputDecoration(
                          isCollapsed: true,
                          border: InputBorder.none,
                          hintText: t('addressPlaceholder'),
                          hintStyle: TextStyle(
                            fontSize: 12,
                            fontFamily: 'monospace',
                            color: colors.mutedForeground.withValues(
                              alpha: 0.6,
                            ),
                          ),
                        ),
                      ),
                    ),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 140),
                      switchInCurve: beuiEaseOut,
                      switchOutCurve: beuiEaseOut,
                      transitionBuilder: (child, animation) => FadeTransition(
                        opacity: animation,
                        child: reduce
                            ? child
                            : ScaleTransition(
                                scale: Tween<double>(
                                  begin: 0.7,
                                  end: 1,
                                ).animate(animation),
                                child: child,
                              ),
                      ),
                      child: !hasAddress
                          ? const SizedBox.shrink()
                          : valid
                          ? Icon(
                              LucideIcons.check,
                              key: const ValueKey('check'),
                              size: 14,
                              color: colors.primary,
                            )
                          : BeuiPressTarget(
                              key: const ValueKey('clear'),
                              label: t('clearAddress'),
                              ringRadius: 7,
                              onActivate: (_) {
                                controller.clear();
                                onChanged('');
                                focusNode.requestFocus();
                              },
                              builder: (context, state) => Icon(
                                LucideIcons.x,
                                size: 14,
                                color: state.hovered
                                    ? colors.foreground
                                    : colors.mutedForeground,
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.from,
    required this.to,
    required this.amount,
    required this.destAddress,
    required this.reduce,
    required this.colors,
  });

  final BeuiToken from;
  final BeuiToken to;
  final double amount;
  final String destAddress;
  final bool reduce;
  final BeuiColors colors;

  @override
  Widget build(BuildContext context) {
    final t = BeuiSwapText.of(context);
    final noAmount = amount <= 0;
    final overBalance = from.balance != null && amount > from.balance!;
    final validDest = destAddress.isNotEmpty && _isValidAddress(destAddress);
    final label = switch ((noAmount, overBalance, validDest)) {
      (true, _, _) => t('enterAmount'),
      (false, true, _) => t('insufficient', {'symbol': from.symbol}),
      (false, false, true) => t('swapAndSend', {
        'address': beuiTruncateAddress(destAddress),
      }),
      (false, false, false) => t('swapTokens', {
        'from': from.symbol,
        'to': to.symbol,
      }),
    };
    final disabled = noAmount || overBalance;

    return BeuiPressTarget(
      label: label,
      available: !disabled,
      pressScale: 0.97,
      ringRadius: 24,
      onActivate: (_) {},
      builder: (context, state) => Container(
        constraints: const BoxConstraints(minHeight: 48), // h-12
        padding: const EdgeInsets.symmetric(horizontal: 16),
        width: double.infinity,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: disabled
              ? colors.muted
              : state.hovered
              ? colors.primary.withValues(alpha: 0.9)
              : colors.primary,
          // Source `rounded-full`.
          borderRadius: BorderRadius.circular(999),
        ),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 140), // label cross-fade
          switchInCurve: beuiEaseOut,
          switchOutCurve: beuiEaseOut,
          layoutBuilder: (current, previous) => Stack(
            alignment: Alignment.center,
            children: [...previous, ?current],
          ),
          child: Text(
            label,
            key: ValueKey(label),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: disabled
                  ? colors.mutedForeground
                  : colors.primaryForeground,
            ),
          ),
        ),
      ),
    );
  }
}

/// Token circle with the chain mini-badge on its corner (source `TokenDot`).
class SwapTokenDot extends StatelessWidget {
  /// Creates a token dot.
  const SwapTokenDot({
    required this.token,
    required this.chain,
    required this.colors,
    this.size = 28,
    super.key,
  });

  /// The token.
  final BeuiToken token;

  /// Its chain.
  final BeuiChain chain;

  /// Theme palette.
  final BeuiColors colors;

  /// Diameter.
  final double size;

  @override
  Widget build(BuildContext context) {
    final tone = chain.tone.resolve(colors);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.background,
              border: Border.all(color: colors.border),
              shape: BoxShape.circle,
            ),
            child: Text(
              token.symbol.length > 2
                  ? token.symbol.substring(0, 2)
                  : token.symbol,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: colors.foreground,
              ),
            ),
          ),
          Positioned(
            right: -2,
            bottom: -2,
            child: Container(
              width: size * 0.42,
              height: size * 0.42,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: tone.background,
                border: Border.all(color: colors.card, width: 2),
                shape: BoxShape.circle,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
