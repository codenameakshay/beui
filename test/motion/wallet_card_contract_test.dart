import 'package:beui/beui.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

const _accounts = [
  BeuiWalletAccount(
    id: 'main',
    name: 'Main Wallet',
    address: '0x8f3Cb1a29e4D7c6F1B2a3E9d0C4b5A6f7D8e9C0b',
  ),
  BeuiWalletAccount(
    id: 'trading',
    name: 'Trading',
    address: '0x1a2B3c4D5e6F7a8B9c0D1e2F3a4B5c6D7e8F9a0B',
  ),
];

Widget _card({
  String balancePrefix = r'$',
  double? defaultChange,
  Map<String, String>? labels,
  String? searchPlaceholder,
  VoidCallback? onSend,
  VoidCallback? onDeposit,
  VoidCallback? onSwap,
  VoidCallback? onBuy,
  ValueChanged<String>? onAccountChange,
  VoidCallback? onNotifications,
}) {
  return beuiTestApp(
    BeuiWalletCard(
      accounts: _accounts,
      balance: 12480.32,
      balancePrefix: balancePrefix,
      defaultChange: defaultChange,
      labels: labels,
      searchPlaceholder: searchPlaceholder,
      onSend: onSend,
      onDeposit: onDeposit,
      onSwap: onSwap,
      onBuy: onBuy,
      onAccountChange: onAccountChange,
      onNotifications: onNotifications,
    ),
  );
}

void main() {
  group('BeuiWalletCard strings', () {
    testWidgets('labels override each built-in string the card shows', (
      tester,
    ) async {
      await tester.pumpWidget(
        _card(
          labels: const {
            'send': 'Envoyer',
            'balance': 'Solde',
            'copyAddress': 'Copier',
            'search': 'Chercher',
            'searchPlaceholder': 'Rechercher…',
            'notifications': 'Alertes',
            'hideBalance': 'Masquer',
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Solde'), findsOneWidget);
      expect(find.bySemanticsLabel('Envoyer'), findsOneWidget);
      expect(find.bySemanticsLabel('Alertes'), findsOneWidget);
      expect(find.bySemanticsLabel('Masquer'), findsOneWidget);
      expect(find.bySemanticsLabel('Chercher'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Chercher'));
      await tester.pumpAndSettle();
      expect(find.text('Rechercher…'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Main Wallet'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Copier'), findsWidgets);
    });

    testWidgets('an unset label falls back to the English default', (
      tester,
    ) async {
      await tester.pumpWidget(_card());
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('Send'), findsOneWidget);
      expect(find.bySemanticsLabel('Notifications'), findsOneWidget);
      expect(find.text('Balance'), findsOneWidget);
    });

    testWidgets('searchPlaceholder prop still wins over the labels map', (
      tester,
    ) async {
      await tester.pumpWidget(
        _card(
          searchPlaceholder: 'Find a token',
          labels: const {'searchPlaceholder': 'Buscar'},
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Search'));
      await tester.pumpAndSettle();

      expect(find.text('Find a token'), findsOneWidget);
      expect(find.text('Buscar'), findsNothing);
    });
  });

  group('BeuiWalletCard balance delta', () {
    testWidgets('balancePrefix is placed in the change pill', (tester) async {
      await tester.pumpWidget(_card(balancePrefix: '€', defaultChange: 124.5));
      await tester.pumpAndSettle();

      expect(find.text('+€124.50'), findsOneWidget);
      expect(find.text(r'+$124.50'), findsNothing);
    });
  });

  group('BeuiWalletCard actions and copy', () {
    testWidgets('a pointer press reaches every action callback', (
      tester,
    ) async {
      final pressed = <String>[];
      await tester.pumpWidget(
        _card(
          onSend: () => pressed.add('send'),
          onDeposit: () => pressed.add('deposit'),
          onSwap: () => pressed.add('swap'),
          onBuy: () => pressed.add('buy'),
        ),
      );
      await tester.pumpAndSettle();

      for (final label in ['Send', 'Deposit', 'Swap', 'Buy']) {
        await tester.tap(find.bySemanticsLabel(label));
        await tester.pump();
      }
      expect(pressed, ['send', 'deposit', 'swap', 'buy']);
    });

    testWidgets('Enter on Send, reached by Tab, fires onSend once', (
      tester,
    ) async {
      var sent = 0;
      await tester.pumpWidget(_card(onSend: () => sent++));
      await tester.pumpAndSettle();

      // The Send button is the first action; tab until its semantics node is
      // focused by pressing Enter and watching the callback.
      for (var i = 0; i < 30 && sent == 0; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
      }
      expect(sent, 1);
    });

    testWidgets('copy swaps to Copied even when the clipboard refuses', (
      tester,
    ) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData') {
              throw PlatformException(code: 'denied');
            }
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null),
      );

      await tester.pumpWidget(_card());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Main Wallet'));
      await tester.pumpAndSettle();

      await tester.tap(find.bySemanticsLabel('Copy address').first);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Copied'), findsOneWidget);
    });
  });

  group('BeuiWalletCard account switcher keyboard', () {
    testWidgets('Tab to an account row and Enter chooses it', (tester) async {
      String? chosen;
      await tester.pumpWidget(_card(onAccountChange: (id) => chosen = id));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Main Wallet'));
      await tester.pumpAndSettle();

      // Tab through the header controls into the open panel, pressing Enter at
      // each stop, until a row picks an account. Enter on a non-row stop only
      // toggles its own control, and the callback records only real choices.
      for (var i = 0; i < 40 && chosen == null; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
      }
      expect(chosen, anyOf('main', 'trading'));
    });

    testWidgets('disposing mid morph does not throw', (tester) async {
      await tester.pumpWidget(_card());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Main Wallet'));
      await tester.pump(const Duration(milliseconds: 60));

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 700));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a pointer press on the bell reaches onNotifications', (
      tester,
    ) async {
      var rang = 0;
      await tester.pumpWidget(_card(onNotifications: () => rang++));
      await tester.pumpAndSettle();

      await tester.tap(find.bySemanticsLabel('Notifications'));
      await tester.pump();
      expect(rang, 1);
    });
  });
}
