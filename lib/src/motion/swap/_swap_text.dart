import 'package:flutter/widgets.dart';

import '../../locale/beui_locale.dart';

/// English strings of [BeuiMultiChainSwap] and its token picker, under the
/// `swap` namespace. Override one through `labels`, or app-wide with
/// `BeuiLocaleProvider`. `{symbol}`, `{from}`, `{to}` and `{address}` are filled
/// in. Every key is used by the card or the picker.
const beuiSwapMessages = <String, String>{
  'title': 'Swap',
  'settings': 'Settings',
  'reverse': 'Reverse direction',
  'enterAmount': 'Enter an amount',
  'insufficient': 'Insufficient {symbol}',
  'swapAndSend': 'Swap + Send to {address}',
  'swapTokens': 'Swap {from} → {to}',
  'sendToOther': 'Send to different address',
  'sendTo': 'To: {address}',
  'addressPlaceholder': '0x... or name.eth',
  'clearAddress': 'Clear address',
  'close': 'Close',
  'selectFromToken': 'Select from token',
  'selectToToken': 'Select to token',
  'searchPlaceholder': 'Search name or paste address',
  'allChains': 'All',
  'popular': 'Most popular',
  'results': 'Results',
  'trending': 'Trending',
  'tokens': 'Tokens',
  'empty': 'No tokens found',
  'youPay': 'You pay',
  'youGet': 'You get',
  'rate': 'Rate',
  'networkFee': 'Network fee',
  'slippage': 'Slippage',
  'eta': 'ETA',
  'max': 'Max',
};

/// Hands the resolved swap strings to the card and its picker.
class BeuiSwapText extends InheritedWidget {
  /// Creates the scope for [t].
  const BeuiSwapText({required this.t, required super.child, super.key});

  /// The strings in effect.
  final BeuiTranslator t;

  /// The strings in effect for [context].
  static BeuiTranslator of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<BeuiSwapText>();
    assert(scope != null, 'BeuiSwapText is missing above this widget');
    return scope?.t ?? BeuiTranslator(beuiSwapMessages);
  }

  @override
  bool updateShouldNotify(BeuiSwapText oldWidget) => true;
}
