import 'package:flutter/material.dart';

import '../../locale/beui_locale.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/icons.dart';
import '../_press_target.dart';
import 'messages.dart';

/// A single wallet action (icon-over-label).
class _WalletAction {
  const _WalletAction(this.label, this.icon, this.onTap);
  final String label;
  final IconData icon;
  final VoidCallback? onTap;
}

/// Row of primary wallet actions rendered icon-over-label, with a spring press
/// - the Flutter port of the source's `WalletActions`.
///
/// Each button squishes to `scale 0.94` while pressed on `beuiSpringPress`
/// (source `whileTap={{ scale: 0.94 }} transition={SPRING_PRESS}`). Reduced
/// motion drops the squish. Each one is a button, so Tab and Enter reach it.
class WalletActions extends StatelessWidget {
  /// Creates the actions row.
  const WalletActions({
    this.onSend,
    this.onDeposit,
    this.onSwap,
    this.onBuy,
    this.labels,
    super.key,
  });

  /// Tap callbacks for the four actions.
  final VoidCallback? onSend;

  /// Tap callback for the Deposit action.
  final VoidCallback? onDeposit;

  /// Tap callback for the Swap action.
  final VoidCallback? onSwap;

  /// Tap callback for the Buy action.
  final VoidCallback? onBuy;

  /// Overrides any built-in string (see [beuiWalletCardMessages]).
  final Map<String, String>? labels;

  @override
  Widget build(BuildContext context) {
    final t = BeuiTranslator.of(
      context,
      'walletCard',
      beuiWalletCardMessages,
      labels,
    );
    final actions = <_WalletAction>[
      _WalletAction(t('send'), LucideIcons.arrow_up, onSend),
      _WalletAction(t('deposit'), LucideIcons.arrow_down_to_line, onDeposit),
      _WalletAction(t('swap'), LucideIcons.repeat, onSwap),
      _WalletAction(t('buy'), LucideIcons.credit_card, onBuy),
    ];

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8, // gap-2
      children: [
        for (final a in actions)
          Expanded(child: _WalletActionButton(action: a)),
      ],
    );
  }
}

class _WalletActionButton extends StatelessWidget {
  const _WalletActionButton({required this.action});
  final _WalletAction action;

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);

    return BeuiPressTarget(
      label: action.label,
      pressScale: 0.94,
      ringRadius: 12,
      onActivate: (_) => action.onTap?.call(),
      builder: (context, state) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.muted,
              shape: BoxShape.circle,
            ),
            child: Icon(action.icon, size: 20, color: colors.foreground),
          ),
          const SizedBox(height: 8),
          Text(
            action.label,
            style: TextStyle(
              fontSize: 12, // text-xs
              height: 16 / 12, // …/16
              fontWeight: FontWeight.w500,
              color: colors.mutedForeground,
            ),
          ),
        ],
      ),
    );
  }
}
