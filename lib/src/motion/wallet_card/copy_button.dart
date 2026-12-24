import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../locale/beui_locale.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/icons.dart';
import '../_press_target.dart';
import '../action_swap.dart';
import 'messages.dart';

/// Copies [value] to the clipboard and swaps the copy icon for a check via
/// [BeuiActionSwapIcon] (`cascade`) - the Flutter port of the source's
/// `CopyButton`. Reverts after 1400ms. A clipboard that refuses the write still
/// swaps to the check, as the source does.
class WalletCopyButton extends StatefulWidget {
  /// Creates a copy button for [value].
  const WalletCopyButton({required this.value, this.labels, super.key});

  /// The text copied to the clipboard on tap.
  final String value;

  /// Overrides any built-in string (see [beuiWalletCardMessages]).
  final Map<String, String>? labels;

  @override
  State<WalletCopyButton> createState() => _WalletCopyButtonState();
}

class _WalletCopyButtonState extends State<WalletCopyButton> {
  bool _copied = false;
  Timer? _revertTimer;

  Future<void> _copy() async {
    try {
      await Clipboard.setData(ClipboardData(text: widget.value));
    } catch (_) {
      // The clipboard may be unavailable (an insecure context): swap anyway.
    }
    if (!mounted) return;
    setState(() => _copied = true);
    _revertTimer?.cancel();
    _revertTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  void dispose() {
    _revertTimer?.cancel();
    super.dispose();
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

    return BeuiPressTarget(
      label: _copied ? t('copied') : t('copyAddress'),
      ringRadius: 14,
      onActivate: (_) => _copy(),
      builder: (context, state) => Container(
        width: 28, // h-7 w-7
        height: 28,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: state.hovered ? colors.muted : Colors.transparent,
          shape: BoxShape.circle, // rounded-full
        ),
        child: IconTheme.merge(
          // Check draws in the success accent (source `text-emerald-500`);
          // the copy glyph reads as muted foreground.
          data: IconThemeData(
            color: _copied
                ? colors.success
                : (state.hovered ? colors.foreground : colors.mutedForeground),
          ),
          child: BeuiActionSwapIcon(
            value: _copied ? 'check' : 'copy',
            icon: _copied ? LucideIcons.check : LucideIcons.copy,
            variant: BeuiActionSwapVariant.cascade,
            size: 14,
          ),
        ),
      ),
    );
  }
}
