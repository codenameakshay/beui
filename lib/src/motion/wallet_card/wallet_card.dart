import 'package:flutter/material.dart';

import '../../locale/beui_locale.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/icons.dart';
import '../_press_target.dart';
import '../action_swap.dart';
import '_morph.dart';
import '_types.dart';
import 'account_switcher.dart';
import 'actions.dart';
import 'balance_delta.dart';
import 'messages.dart';
import 'search_bar.dart';

export '_types.dart' show BeuiWalletAccount;
export 'messages.dart' show beuiWalletCardMessages;

/// A composed wallet overview card - the Flutter port of beUI's `wallet-card`
/// block.
///
/// Combines four motion pieces on one surface:
/// * an **account switcher** whose trigger morphs open into a full-width panel
///   ([WalletAccountSwitcher], on the shared `kWalletMorph` spring),
/// * a **search icon** that morphs into a search bar ([WalletSearchBar]),
/// * a **rolling balance** ([BeuiActionSwapText] `cascade`) with an eye toggle
///   that masks it, and a transient [WalletBalanceDelta] change pill, and
/// * a row of **Send / Deposit / Swap / Buy** actions ([WalletActions]) with a
///   spring press.
///
/// Mirrors the source's controlled + uncontrolled account selection: pass
/// [accountId] + [onAccountChange] to control it, or omit [accountId] for
/// internal state seeded from [defaultAccountId]. Actions and search are plain
/// callbacks - the resulting flow is left to the consumer.
class BeuiWalletCard extends StatefulWidget {
  /// Creates a wallet card.
  const BeuiWalletCard({
    required this.accounts,
    required this.balance,
    this.accountId,
    this.defaultAccountId,
    this.onAccountChange,
    this.balancePrefix = r'$',
    this.defaultChange,
    this.defaultBalanceHidden = false,
    this.onSend,
    this.onDeposit,
    this.onSwap,
    this.onBuy,
    this.searchPlaceholder,
    this.searchRecent = const [],
    this.onSearchChange,
    this.onSearchSubmit,
    this.hasNotifications = false,
    this.onNotifications,
    this.labels,
    super.key,
  });

  /// The selectable accounts (first is the default active one).
  final List<BeuiWalletAccount> accounts;

  /// The balance shown, rolling on change.
  final double balance;

  /// Controlled active account id. When null the card manages its own.
  final String? accountId;

  /// Initial active account id when uncontrolled.
  final String? defaultAccountId;

  /// Notified when the active account changes.
  final ValueChanged<String>? onAccountChange;

  /// Currency prefix (source `balancePrefix`, default `$`).
  final String balancePrefix;

  /// Initial change shown in the delta pill before any live change.
  final double? defaultChange;

  /// Start with the balance masked behind dots.
  final bool defaultBalanceHidden;

  /// Called when the Send action is pressed.
  final VoidCallback? onSend;

  /// Called when the Deposit action is pressed.
  final VoidCallback? onDeposit;

  /// Called when the Swap action is pressed.
  final VoidCallback? onSwap;

  /// Called when the Buy action is pressed.
  final VoidCallback? onBuy;

  /// Search input placeholder. Null uses the `searchPlaceholder` message.
  final String? searchPlaceholder;

  /// Recent searches shown in the expanded search panel.
  final List<String> searchRecent;

  /// Called on each search keystroke.
  final ValueChanged<String>? onSearchChange;

  /// Called on search submit.
  final ValueChanged<String>? onSearchSubmit;

  /// Show an unread pulse on the notifications bell.
  final bool hasNotifications;

  /// Called when the bell is tapped.
  final VoidCallback? onNotifications;

  /// Overrides any built-in string (see [beuiWalletCardMessages]).
  final Map<String, String>? labels;

  @override
  State<BeuiWalletCard> createState() => _BeuiWalletCardState();
}

class _BeuiWalletCardState extends State<BeuiWalletCard> {
  final GlobalKey _headerKey = GlobalKey();

  late String? _internalAccountId =
      widget.defaultAccountId ??
      (widget.accounts.isNotEmpty ? widget.accounts.first.id : null);
  late bool _balanceHidden = widget.defaultBalanceHidden;

  String? get _activeId => widget.accountId ?? _internalAccountId;

  BeuiWalletAccount? get _active {
    for (final a in widget.accounts) {
      if (a.id == _activeId) return a;
    }
    return widget.accounts.isNotEmpty ? widget.accounts.first : null;
  }

  void _handleAccountChange(String id) {
    if (widget.accountId == null) setState(() => _internalAccountId = id);
    widget.onAccountChange?.call(id);
  }

  String _formatBalance() {
    final money = walletMoney(widget.balance);
    // The sign sits after the prefix, as the source formats it.
    final sign = widget.balance < 0 ? '-' : '';
    return '${widget.balancePrefix}$sign$money';
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final t = BeuiTranslator.of(
      context,
      'walletCard',
      beuiWalletCardMessages,
      widget.labels,
    );

    final shown = _formatBalance();
    const masked = '*******'; // 7 dots, source `"*".repeat(7)`

    return Container(
      constraints: const BoxConstraints(maxWidth: 320), // max-w-xs
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        border: Border.all(color: colors.border),
        borderRadius: BorderRadius.circular(32), // rounded-4xl
      ),
      padding: const EdgeInsets.all(24), // p-6
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header row: account switcher + search + bell. Shared morph anchor
          // (each panel follows its own trigger; this scope only exposes the
          // header's width for measurement - see WalletHeaderScope).
          WalletHeaderScope(
            headerKey: _headerKey,
            child: SizedBox(
              key: _headerKey,
              child: Row(
                children: [
                  Flexible(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: WalletAccountSwitcher(
                        accounts: widget.accounts,
                        activeAccount: _active,
                        onSelect: _handleAccountChange,
                        labels: widget.labels,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  WalletSearchBar(
                    placeholder: widget.searchPlaceholder,
                    recent: widget.searchRecent,
                    onChanged: widget.onSearchChange,
                    onSubmitted: widget.onSearchSubmit,
                    labels: widget.labels,
                  ),
                  const SizedBox(width: 4),
                  _BellButton(
                    label: t('notifications'),
                    hasNotifications: widget.hasNotifications,
                    onTap: widget.onNotifications,
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 32),

          // Balance block.
          Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    t('balance'),
                    style: TextStyle(
                      fontSize: 12, // text-xs
                      height: 16 / 12, // …/16
                      color: colors.mutedForeground,
                    ),
                  ),
                  const SizedBox(width: 6),
                  _EyeToggle(
                    label: t(_balanceHidden ? 'showBalance' : 'hideBalance'),
                    hidden: _balanceHidden,
                    onTap: () =>
                        setState(() => _balanceHidden = !_balanceHidden),
                  ),
                ],
              ),
              // No gap here: the source stacks the label row and the amount
              // directly inside `flex flex-col items-center`.
              BeuiActionSwapText(
                value: _balanceHidden ? 'hidden' : shown,
                text: _balanceHidden ? masked : shown,
                variant: BeuiActionSwapVariant.cascade,
                style: TextStyle(
                  fontSize: 30, // text-3xl
                  height: 36 / 30, // …/36
                  fontWeight: FontWeight.w600,
                  color: colors.foreground,
                ),
              ),
              if (_balanceHidden)
                Container(
                  // `mt-2 flex h-7` - same row box as the delta it replaces.
                  margin: const EdgeInsets.only(top: 8),
                  height: 28,
                  child: Center(
                    child: Text(
                      '*****',
                      style: TextStyle(
                        fontSize: 14,
                        height: 1,
                        fontWeight: FontWeight.w500, // font-medium
                        color: colors.mutedForeground,
                        letterSpacing: 4.2, // tracking-[0.3em]
                      ),
                    ),
                  ),
                )
              else
                WalletBalanceDelta(
                  balance: widget.balance,
                  initialChange: widget.defaultChange,
                  prefix: widget.balancePrefix,
                ),
            ],
          ),

          const SizedBox(height: 32),

          WalletActions(
            onSend: widget.onSend,
            onDeposit: widget.onDeposit,
            onSwap: widget.onSwap,
            onBuy: widget.onBuy,
            labels: widget.labels,
          ),
        ],
      ),
    );
  }
}

/// The show/hide-balance toggle (source's inline eye button). Keyboard and
/// screen-reader users reach it as a button named for the action it takes.
class _EyeToggle extends StatelessWidget {
  const _EyeToggle({
    required this.label,
    required this.hidden,
    required this.onTap,
  });

  final String label;
  final bool hidden;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);

    return BeuiPressTarget(
      label: label,
      toggled: hidden,
      ringRadius: 4,
      onActivate: (_) => onTap(),
      builder: (context, state) => Icon(
        hidden ? LucideIcons.eye_off : LucideIcons.eye,
        size: 14,
        color: state.hovered ? colors.foreground : colors.mutedForeground,
      ),
    );
  }
}

/// The notifications bell: a 32px ghost icon button with a spring press and an
/// optional unread pulse (source `animate-ping` dot).
class _BellButton extends StatefulWidget {
  const _BellButton({
    required this.label,
    required this.hasNotifications,
    this.onTap,
  });

  final String label;
  final bool hasNotifications;
  final VoidCallback? onTap;

  @override
  State<_BellButton> createState() => _BellButtonState();
}

class _BellButtonState extends State<_BellButton>
    with TickerProviderStateMixin {
  AnimationController? _ping;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncPing();
  }

  @override
  void didUpdateWidget(_BellButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncPing();
  }

  /// Pulses only while there is something unread, and motion is allowed.
  void _syncPing() {
    final pulse =
        widget.hasNotifications && !MediaQuery.disableAnimationsOf(context);
    if (pulse == (_ping != null)) return;
    if (pulse) {
      _ping = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1400),
      )..repeat();
    } else {
      _ping!.dispose();
      _ping = null;
    }
  }

  @override
  void dispose() {
    _ping?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);

    return BeuiPressTarget(
      label: widget.label,
      pressScale: 0.97, // the ghost icon Button's default press
      ringRadius: 16,
      onActivate: (_) => widget.onTap?.call(),
      builder: (context, state) => Container(
        width: 32, // h-8 w-8
        height: 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: state.hovered ? colors.muted : Colors.transparent,
          shape: BoxShape.circle, // rounded-full
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Icon(LucideIcons.bell, size: 16, color: colors.foreground),
            if (widget.hasNotifications)
              Positioned(
                top: -2,
                right: -2,
                child: _PulseDot(color: colors.primary, ping: _ping),
              ),
          ],
        ),
      ),
    );
  }
}

class _PulseDot extends StatelessWidget {
  const _PulseDot({required this.color, required this.ping});
  final Color color;
  final AnimationController? ping;

  @override
  Widget build(BuildContext context) {
    final dot = Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
    final controller = ping;
    if (controller == null) return dot;
    return Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: [
        AnimatedBuilder(
          animation: controller,
          builder: (context, _) {
            final t = controller.value;
            return Opacity(
              opacity: (0.6 * (1 - t)).clamp(0.0, 1.0),
              child: Transform.scale(
                scale: 1 + t,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            );
          },
        ),
        dot,
      ],
    );
  }
}
