import 'package:beta_two/ai_room.dart';
import 'package:beta_two/models.dart';
import 'package:beta_two/scrub.dart';
import 'package:beta_two/strategy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('allow does not buy when there is no bottoming dip', () {
    final plan = planStrategy(_snap(dips: {
      'BTCUSDT': const DipSignal(
        symbol: 'BTCUSDT',
        falling: false,
        wellBelowRange: false,
        sellingSlowing: false,
        turningUp: false,
        recentAverage: 100,
        recentLow: 90,
        reason: 'Waiting for a dip on BTC.',
      ),
    }));
    expect(plan.actions.where((action) => action.kind == 'buy'), isEmpty);
    expect(plan.status, contains('Waiting for a dip'));
  });

  test('buys one step only after a bottoming dip and keeps a cash reserve', () {
    final plan = planStrategy(_snap(dips: {
      'BTCUSDT': const DipSignal(
        symbol: 'BTCUSDT',
        falling: true,
        wellBelowRange: true,
        sellingSlowing: true,
        turningUp: true,
        recentAverage: 100,
        recentLow: 90,
        reason: 'BTC turned up from the low.',
      ),
    }));
    final buys = plan.actions.where((action) => action.kind == 'buy').toList();
    expect(buys, isNotEmpty);
    expect(buys.first.usd, lessThan(100));
  });

  test('does not sell before the all-time high', () {
    final plan = planStrategy(_snap(
      holdings: [const Holding(symbol: 'BTCUSDT', qty: 1, costUsd: 80)],
      prices: {'BTCUSDT': 90},
      ath: {'BTCUSDT': 120},
    ));
    expect(plan.actions.where((action) => action.kind == 'sell'), isEmpty);
  });

  test('sells when price is within 2 percent of the all-time high', () {
    final plan = planStrategy(_snap(
      holdings: [const Holding(symbol: 'BTCUSDT', qty: 1, costUsd: 80)],
      prices: {'BTCUSDT': 119},
      ath: {'BTCUSDT': 120},
    ));
    expect(plan.actions.where((action) => action.kind == 'sell'), isNotEmpty);
  });

  test('ATH sell message keeps small-coin decimals', () {
    final plan = planStrategy(_snap(
      holdings: [const Holding(symbol: 'SHIBUSDT', qty: 1000000, costUsd: 12)],
      prices: {'SHIBUSDT': 0.00001234},
      ath: {'SHIBUSDT': 0.00001234},
    ));
    final sells = plan.actions.where((action) => action.kind == 'sell').toList();
    expect(sells, isNotEmpty);
    expect(sells.first.reason, contains('\$0.00001234'));
    expect(sells.first.reason.contains('\$0.00 '), isFalse);
  });

  test('scrub removes keys and pins', () {
    final clean = scrubSecrets('pin 1234 and key ABCDEFGHIJKLMNOPQRSTUVWXYZ123456', knownSecrets: ['1234']);
    expect(clean.contains('1234'), isFalse);
    expect(clean.contains('ABCDEFGHIJKLMNOPQRSTUVWXYZ123456'), isFalse);
  });

  test('ai room with no keys returns the rules view', () async {
    final room = await AiRoom().discuss(context: {
      'bestPick': 'Bitcoin',
      'bestReason': 'Rules score.',
      'status': 'Waiting for a dip on BTC',
    });
    expect(room.voices.where((voice) => voice.name != 'Ollama'), isEmpty);
    expect(room.combined, contains('built-in rules'));
  });
}

StrategySnapshot _snap({
  List<Holding> holdings = const [],
  Map<String, double>? prices,
  Map<String, double>? ath,
  Map<String, DipSignal>? dips,
}) {
  return StrategySnapshot(
    holdings: holdings,
    prices: prices ?? {'BTCUSDT': 100},
    athPrices: ath ?? {'BTCUSDT': 200},
    picks: [
      const AiPick(
        coin: Coin('BTCUSDT', 'bitcoin', 'Bitcoin', 'BTC'),
        score: 70,
        reason: 'Rules pick.',
        upsideLow: 8,
        upsideHigh: 20,
        confidence: 'medium',
        sources: ['CoinDesk: test'],
      ),
    ],
    liquid: const [Coin('BTCUSDT', 'bitcoin', 'Bitcoin', 'BTC')],
    dips: dips ?? const {},
    capUsd: 100,
    perCoinLimitUsd: 40,
    usdtFree: 100,
  );
}
