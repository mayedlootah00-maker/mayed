import 'dart:convert';
import 'dart:io';

import 'package:beta_two/ai_pick.dart';
import 'package:beta_two/models.dart';
import 'package:beta_two/net_guard.dart';
import 'package:beta_two/news.dart';
import 'package:beta_two/pin_crypto.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('pin hash verifies and rejects a wrong pin', () {
    final salt = PinCrypto.randomSalt();
    final hash = PinCrypto.hashPin('2468', salt);
    expect(PinCrypto.verifyPin('2468', base64Encode(salt), hash), isTrue);
    expect(PinCrypto.verifyPin('0000', base64Encode(salt), hash), isFalse);
    expect(PinCrypto.isFourDigitPin('2468'), isTrue);
    expect(PinCrypto.isFourDigitPin('24'), isFalse);
  });

  test('rules-based pick works without an AI key', () {
    final picks = rankCoins(
      fundamentals: {
        'bitcoin': {'marketCap': 900000000000, 'volume': 20000000000, 'change7d': 2, 'change30d': 8},
      },
      prices: {for (final coin in coins) coin.symbol: 100},
      news: const [NewsItem('Bitcoin adoption rally', 'CoinDesk')],
    );
    expect(picks, isNotEmpty);
    expect(picks.first.reason, contains('estimate'));
    expect(picks.first.upsideHigh, greaterThan(picks.first.upsideLow));
  });

  test('private and local addresses are blocked', () {
    expect(() => NetGuard.assertAllowed(Uri.parse('https://192.168.1.10/prices')), throwsStateError);
    expect(() => NetGuard.assertAllowed(Uri.parse('https://100.64.1.2/prices')), throwsStateError);
    expect(() => NetGuard.assertAllowed(Uri.parse('http://api.binance.com/api/v3/ticker/price')), throwsStateError);
    NetGuard.assertAllowed(Uri.parse('https://data-api.binance.vision/api/v3/ticker/price?symbol=BTCUSDT'));
    NetGuard.assertAllowed(Uri.parse('https://family-trade-feed.apps.grok.bot/api/prices'));
  });

  test('source has no private hosts, wallet addresses, or baked keys', () {
    final roots = [Directory('lib'), Directory('tool')];
    final banned = [
      '192.168.',
      '100.64.',
      'tailscale',
      'supabase',
    ];
    final wallet = RegExp(r'0x[a-f0-9]{40}');
    for (final root in roots) {
      if (!root.existsSync()) continue;
      for (final file in root.listSync(recursive: true).whereType<File>()) {
        if (!file.path.endsWith('.dart') && !file.path.endsWith('.ps1') && !file.path.endsWith('.cs')) continue;
        final text = file.readAsStringSync().toLowerCase();
        for (final item in banned) {
          expect(text.contains(item), isFalse, reason: '${file.path} contains $item');
        }
        expect(wallet.hasMatch(text), isFalse, reason: '${file.path} contains a wallet address');
      }
    }
  });
}
