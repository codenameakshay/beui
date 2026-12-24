import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../theme/beui_colors.dart';
import '../../tokens/icons.dart';
import '../../tokens/motion.dart';
import '../_engine.dart';
import '../_press_target.dart';
import '../_title_hint.dart';
import '_swap_text.dart';
import 'swap.dart';

/// The card-local token sheet of a [BeuiMultiChainSwap] (source
/// `TokenPicker`): slides up from the card's bottom edge on `SPRING_PANEL`
/// over a blurred backdrop, with search, chain-chip filters, a popular row
/// and the token list.
class BeuiTokenPicker extends StatefulWidget {
  /// Creates a token picker.
  const BeuiTokenPicker({
    required this.open,
    required this.side,
    required this.chains,
    required this.tokens,
    required this.selectedId,
    required this.onPick,
    required this.onClose,
    super.key,
  });

  /// Whether the sheet is up.
  final bool open;

  /// Which side is being picked for (labels the dialog).
  final BeuiTokenSide? side;

  /// Filterable chains.
  final List<BeuiChain> chains;

  /// Pickable tokens.
  final List<BeuiToken> tokens;

  /// Currently selected token id (highlighted row).
  final String selectedId;

  /// Fires with the picked token id.
  final ValueChanged<String> onPick;

  /// Fires on backdrop tap / close button.
  final VoidCallback onClose;

  @override
  State<BeuiTokenPicker> createState() => _BeuiTokenPickerState();
}

class _BeuiTokenPickerState extends State<BeuiTokenPicker> {
  bool _sheetVisible = false;
  Timer? _unmountTimer;
  final TextEditingController _query = TextEditingController();
  String _chainFilter = 'all';

  @override
  void initState() {
    super.initState();
    _sheetVisible = widget.open;
  }

  @override
  void didUpdateWidget(BeuiTokenPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.open && !oldWidget.open) {
      _unmountTimer?.cancel();
      _query.clear(); // source resets the query on open
      setState(() => _sheetVisible = true);
    } else if (!widget.open && oldWidget.open) {
      _unmountTimer?.cancel();
      _unmountTimer = Timer(const Duration(milliseconds: 300), () {
        if (mounted) setState(() => _sheetVisible = false);
      });
    }
  }

  @override
  void dispose() {
    _unmountTimer?.cancel();
    _query.dispose();
    super.dispose();
  }

  List<BeuiToken> get _filtered {
    final needle = _query.text.trim().toLowerCase();
    final list = widget.tokens.where((t) {
      if (_chainFilter != 'all' && t.chainId != _chainFilter) return false;
      if (needle.isEmpty) return true;
      final chain = widget.chains.where((c) => c.id == t.chainId).firstOrNull;
      bool hit(String? h) => h?.toLowerCase().contains(needle) ?? false;
      return hit(t.symbol) || hit(t.name) || hit(chain?.name) || hit(t.address);
    }).toList();
    // The unfiltered list is headed "Trending": those tokens lead, the rest keep
    // their given order (a stable partition, as Dart's sort is not stable).
    if (needle.isNotEmpty || _chainFilter != 'all') return list;
    return [
      ...list.where((t) => t.trending == true),
      ...list.where((t) => t.trending != true),
    ];
  }

  @override
  Widget build(BuildContext context) {
    if (!_sheetVisible) return const SizedBox.shrink();
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final open = widget.open;
    final sheetMotion = motionFor(context, beuiSpringPanel, isMovement: true);

    return Positioned.fill(
      child: Stack(
        children: [
          // Backdrop: bg-background/40 + blur-sm, 200ms fade.
          Positioned.fill(
            child: IgnorePointer(
              ignoring: !open,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                curve: beuiEaseOut,
                opacity: open ? 1 : 0,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  // The sheet has a Close button to say; this has no name.
                  excludeFromSemantics: true,
                  onTap: widget.onClose,
                  child: ClipRect(
                    child: BackdropFilter(
                      filter: ImageFilter.blur(
                        sigmaX: beuiBlurSigma(8),
                        sigmaY: beuiBlurSigma(8),
                      ),
                      child: ColoredBox(
                        color: colors.background.withValues(alpha: 0.4),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          // Sheet: y 100% → 0 on SPRING_PANEL (fade-only under reduce).
          Positioned.fill(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: LayoutBuilder(
                builder: (context, constraints) => ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: constraints.maxHeight * 0.92,
                  ),
                  child: SingleMotionBuilder(
                    value: open ? 0.0 : 1.0,
                    from: 1.0,
                    // Source drives both the enter and the exit on SPRING_PANEL
                    // (the AnimatePresence `transition`), so the sheet retracts
                    // on the same spring it arrives on.
                    motion: sheetMotion,
                    // Inactive under reduced motion so the controller snaps
                    // straight to target instead of NoMotion's freeze-in-place
                    // (the builder ignores `t` under reduce anyway, but keeps
                    // the controller's internal value in sync for consistency).
                    active: sheetMotion is! NoMotion,
                    builder: (context, t, child) {
                      if (reduce) {
                        return AnimatedOpacity(
                          duration: const Duration(milliseconds: 180),
                          opacity: open ? 1 : 0,
                          child: child,
                        );
                      }
                      return FractionalTranslation(
                        translation: Offset(0, t.clamp(0.0, 1.0)),
                        child: Opacity(
                          opacity: (1 - t).clamp(0.0, 1.0),
                          child: child,
                        ),
                      );
                    },
                    child: _sheet(colors),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sheet(BeuiColors colors) {
    final tr = BeuiSwapText.of(context);
    final filtered = _filtered;
    final popular = widget.tokens.where((t) => t.popular).take(6).toList();
    final showPopular = _query.text.isEmpty && _chainFilter == 'all';
    final sectionLabel = switch ((_query.text.isNotEmpty, _chainFilter)) {
      (true, _) => tr('results'),
      (false, 'all') => tr('trending'),
      (false, _) => tr('tokens'),
    };

    BeuiChain? chainOf(BeuiToken t) =>
        widget.chains.where((c) => c.id == t.chainId).firstOrNull;

    Widget sectionTitle(String text, {double below = 6}) => Padding(
      padding: EdgeInsets.fromLTRB(4, 0, 4, below),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Text(
          text.toUpperCase(),
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.55,
            color: colors.mutedForeground,
          ),
        ),
      ),
    );

    // Tab stays inside the sheet.
    return FocusScope(
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        scopesRoute: true,
        namesRoute: true,
        label: widget.side == BeuiTokenSide.from
            ? tr('selectFromToken')
            : tr('selectToToken'),
        child: Container(
          width: double.infinity,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: colors.card,
            border: Border(top: BorderSide(color: colors.border)),
            // Source `rounded-t-2xl`.
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x40000000),
                blurRadius: 50,
                offset: Offset(0, 25),
                spreadRadius: -12,
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Grab handle.
              Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 4),
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.muted,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              // Search row.
              Container(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: colors.border)),
                ),
                child: Row(
                  spacing: 8,
                  children: [
                    Icon(
                      LucideIcons.search,
                      size: 16,
                      color: colors.mutedForeground,
                    ),
                    Expanded(
                      child: TextField(
                        controller: _query,
                        autofocus: true,
                        onChanged: (_) => setState(() {}),
                        style: TextStyle(
                          fontSize: 14,
                          color: colors.foreground,
                        ),
                        cursorColor: colors.foreground,
                        decoration: InputDecoration(
                          isCollapsed: true,
                          border: InputBorder.none,
                          hintText: tr('searchPlaceholder'),
                          hintStyle: TextStyle(
                            fontSize: 14,
                            color: colors.mutedForeground.withValues(
                              alpha: 0.7,
                            ),
                          ),
                        ),
                      ),
                    ),
                    BeuiPressTarget(
                      label: tr('close'),
                      ringRadius: 14,
                      onActivate: (_) => widget.onClose(),
                      builder: (context, state) => Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: state.hovered
                              ? colors.muted.withValues(
                                  alpha: colors.muted.a * 0.6,
                                )
                              : null,
                        ),
                        child: Icon(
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
              // Chain chips.
              Container(
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: colors.border)),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 20,
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    spacing: 6,
                    children: [
                      _ChainChip(
                        active: _chainFilter == 'all',
                        label: tr('allChains'),
                        colors: colors,
                        onTap: () => setState(() => _chainFilter = 'all'),
                      ),
                      for (final chain in widget.chains)
                        _ChainChip(
                          active: _chainFilter == chain.id,
                          chain: chain,
                          colors: colors,
                          onTap: () => setState(() => _chainFilter = chain.id),
                        ),
                    ],
                  ),
                ),
              ),
              // Body.
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (showPopular && popular.isNotEmpty) ...[
                        sectionTitle(tr('popular'), below: 8),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Row(
                            spacing: 6,
                            children: [
                              for (final t in popular)
                                if (chainOf(t) != null)
                                  _PopularPill(
                                    token: t,
                                    chain: chainOf(t)!,
                                    colors: colors,
                                    onTap: () => widget.onPick(t.id),
                                  ),
                            ],
                          ),
                        ),
                      ],
                      sectionTitle(sectionLabel),
                      if (filtered.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 32),
                          child: Center(
                            child: Text(
                              tr('empty'),
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.mutedForeground,
                              ),
                            ),
                          ),
                        ),
                      for (final t in filtered)
                        if (chainOf(t) != null)
                          _TokenRow(
                            token: t,
                            chain: chainOf(t)!,
                            active: t.id == widget.selectedId,
                            colors: colors,
                            onTap: () => widget.onPick(t.id),
                          ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChainChip extends StatelessWidget {
  const _ChainChip({
    required this.active,
    required this.colors,
    required this.onTap,
    this.chain,
    this.label,
  }) : assert(
         (chain == null) != (label == null),
         'exactly one of chain or label must be set',
       );

  final bool active;
  final BeuiChain? chain;
  final String? label;
  final BeuiColors colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tone = chain?.tone.resolve(colors);
    final name = chain?.name ?? label!;
    final chip = BeuiPressTarget(
      label: name,
      toggled: active,
      pressScale: 0.97,
      ringRadius: 18,
      onActivate: (_) => onTap(),
      builder: (context, state) => Container(
        constraints: BoxConstraints(
          minHeight: 36, // h-9
          minWidth: chain != null ? 36 : 0,
        ),
        padding: chain != null
            ? null
            : const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: active
              ? colors.muted.withValues(alpha: colors.muted.a * 0.6)
              : colors.background.withValues(alpha: 0.4),
          border: Border.all(
            color: active
                ? colors.primary.withValues(alpha: 0.2)
                : colors.border.withValues(
                    alpha: colors.border.a * (state.hovered ? 1 : 0.6),
                  ),
          ),
          // Source `rounded-full`.
          borderRadius: BorderRadius.circular(999),
        ),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: chain != null
              ? Container(
                  width: 20,
                  height: 20,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: tone!.background,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    chain!.symbol,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: tone.foreground,
                    ),
                  ),
                )
              : Text(
                  label!,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: colors.foreground,
                  ),
                ),
        ),
      ),
    );
    return chain == null ? chip : BeuiTitleHint(title: name, child: chip);
  }
}

class _PopularPill extends StatelessWidget {
  const _PopularPill({
    required this.token,
    required this.chain,
    required this.colors,
    required this.onTap,
  });

  final BeuiToken token;
  final BeuiChain chain;
  final BeuiColors colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return BeuiPressTarget(
      label: token.symbol,
      pressScale: 0.97,
      ringRadius: 999,
      onActivate: (_) => onTap(),
      builder: (context, _) => Container(
        padding: const EdgeInsets.only(left: 4, right: 12, top: 4, bottom: 4),
        decoration: BoxDecoration(
          color: colors.background.withValues(alpha: 0.5),
          border: Border.all(color: colors.border),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            SwapTokenDot(token: token, chain: chain, colors: colors, size: 22),
            Text(
              token.symbol,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: colors.foreground,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TokenRow extends StatelessWidget {
  const _TokenRow({
    required this.token,
    required this.chain,
    required this.active,
    required this.colors,
    required this.onTap,
  });

  final BeuiToken token;
  final BeuiChain chain;
  final bool active;
  final BeuiColors colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final amount =
        token.address ??
        ((token.balance ?? 0) > 0 ? formatAmount(token.balance!) : '');
    return Padding(
      padding: const EdgeInsets.only(bottom: 2), // gap-0.5
      child: BeuiPressTarget(
        label: [
          token.name,
          '${token.symbol} · ${chain.name}',
          if (amount.isNotEmpty) amount,
        ].join(', '),
        selected: active,
        pressScale: 0.97,
        ringRadius: 999,
        onActivate: (_) => onTap(),
        builder: (context, state) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: active || state.hovered
                ? colors.muted.withValues(alpha: colors.muted.a * 0.6)
                : null,
            // Source `rounded-full px-3 py-2`.
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            children: [
              SwapTokenDot(
                token: token,
                chain: chain,
                colors: colors,
                size: 32,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      token.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: colors.foreground,
                      ),
                    ),
                    Text(
                      // Source `{symbol} · {chain name}`.
                      '${token.symbol} · ${chain.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: colors.mutedForeground,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                amount,
                style: TextStyle(
                  fontSize: 11,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: colors.mutedForeground,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
