import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:beta_two/app_store.dart';
import 'package:beta_two/controller.dart';
import 'package:beta_two/exchange.dart';
import 'package:beta_two/market_data.dart';
import 'package:beta_two/models.dart';
import 'package:beta_two/news.dart';
import 'package:beta_two/pin_crypto.dart';
import 'package:beta_two/spot.dart';
import 'package:beta_two/strategy.dart';
import 'package:beta_two/support.dart';
import 'package:beta_two/updater.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('signed order is not retried across hosts and unknown outcome is reported', () async {
    var posts = 0;
    final client = MockClient((request) async {
      if (request.method == 'POST' && request.url.path == '/api/v3/order') {
        posts += 1;
        expect(request.body, contains('newClientOrderId='));
        throw TimeoutException('order timed out');
      }
      if (request.url.path == '/api/v3/exchangeInfo') {
        return http.Response(
          jsonEncode({
            'symbols': [
              {
                'filters': [
                  {'filterType': 'LOT_SIZE', 'stepSize': '0.00001000', 'minQty': '0.00001000'},
                  {'filterType': 'NOTIONAL', 'minNotional': '10'},
                ],
              },
            ],
          }),
          200,
        );
      }
      if (request.url.path == '/api/v3/order') {
        return http.Response(jsonEncode({'code': -2013, 'msg': 'Order does not exist.'}), 400);
      }
      return http.Response('{}', 404);
    });
    final exchange = ExchangeClient(httpClient: client);
    await expectLater(
      exchange.marketBuy(apiKey: 'k', secret: 's', symbol: 'BTCUSDT', quoteUsd: 20),
      throwsA(isA<OrderOutcomeUnknown>()),
    );
    expect(posts, 1);
  });

  test('autopilot ignores a second run while one is already running', () async {
    final exchange = _SlowExchange();
    final controller = _readyController(exchange: exchange, market: _FixedMarket());
    final first = controller.runAutopilot();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await controller.runAutopilot();
    await first;
    expect(exchange.buys, 1);
  });

  test('account sync manages only coins the app bought', () async {
    final exchange = _BalanceExchange({'USDT': 80, 'BTC': 2, 'ETH': 1});
    final store = MemoryStore(SavedState(
      apiKey: 'k',
      apiSecret: 's',
      holdings: [const Holding(symbol: 'BTCUSDT', qty: 0.4, costUsd: 40)],
    ));
    final controller = AppController(store: store, exchange: exchange, market: _FixedMarket(), newsFeed: _QuietNews());
    controller.state = await store.load();
    controller.prices = {'BTCUSDT': 100, 'ETHUSDT': 50};
    await controller.syncAccountForTest();
    expect(controller.state.holdings.map((holding) => holding.symbol), ['BTCUSDT']);
    expect(controller.state.holdings.single.qty, 0.4);
    expect(controller.state.holdings.any((holding) => holding.symbol == 'ETHUSDT'), isFalse);

    controller.state.holdings = [const Holding(symbol: 'BTCUSDT', qty: 0.4, costUsd: 40)];
    exchange.balancesMap['BTC'] = 0.1;
    await controller.syncAccountForTest();
    expect(controller.state.holdings.single.qty, 0.1);
  });

  test('next buy stage needs 24 hours and a price at least 3 percent lower', () {
    final dip = {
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
    };
    final held = Holding(
      symbol: 'BTCUSDT',
      qty: 0.2,
      costUsd: 20,
      dcaAdds: 1,
      lastBuyAt: DateTime.utc(2026, 12, 29, 12),
      lastBuyPrice: 100,
    );
    final tooSoon = planStrategy(_snap(
      holdings: [held],
      prices: {'BTCUSDT': 96},
      dips: dip,
      now: DateTime.utc(2026, 12, 30, 10),
    ));
    expect(tooSoon.actions.where((action) => action.kind == 'buy'), isEmpty);

    final notLower = planStrategy(_snap(
      holdings: [held],
      prices: {'BTCUSDT': 98},
      dips: dip,
      now: DateTime.utc(2026, 12, 30, 13),
    ));
    expect(notLower.actions.where((action) => action.kind == 'buy'), isEmpty);

    final ready = planStrategy(_snap(
      holdings: [held],
      prices: {'BTCUSDT': 96},
      dips: dip,
      now: DateTime.utc(2026, 12, 30, 13),
    ));
    expect(ready.actions.where((action) => action.kind == 'buy'), isNotEmpty);
  });

  test('cap below 50 is rejected and setup is not ready', () async {
    final salt = PinCrypto.randomSalt();
    final store = MemoryStore(SavedState(
      acceptedRisk: true,
      keysTested: true,
      apiKey: 'k',
      apiSecret: 's',
      pinSalt: base64Encode(salt),
      pinHash: PinCrypto.hashPin('2468', salt),
      capUsd: 40,
      usdtFree: 200,
    ));
    final controller = AppController(store: store, exchange: _BalanceExchange({'USDT': 200}), market: _FixedMarket());
    controller.state = await store.load();
    expect(controller.setupReady, isFalse);
    final error = await controller.setCap(49, '2468');
    expect(error, contains('50'));
    expect(controller.state.capUsd, 40);
  });

  test('local resume clears only an API pause and app resume does not turn automation on', () async {
    final salt = PinCrypto.randomSalt();
    final store = MemoryStore(SavedState(
      acceptedRisk: true,
      keysTested: true,
      apiKey: 'k',
      apiSecret: 's',
      pinSalt: base64Encode(salt),
      pinHash: PinCrypto.hashPin('2468', salt),
      capUsd: 80,
      automationOn: true,
      paused: true,
      pauseSource: 'max-loss',
      pauseReason: 'Max-loss floor reached.',
    ));
    final controller = AppController(
      store: store,
      exchange: _BalanceExchange({'USDT': 80}),
      market: _FixedMarket(),
      newsFeed: _QuietNews(),
    );
    controller.state = await store.load();
    final blocked = await controller.resumeFromApi();
    expect(blocked, contains('PIN'));
    expect(controller.state.paused, isTrue);

    controller.state.automationOn = false;
    controller.state.paused = true;
    controller.state.pauseSource = 'user';
    final refused = await controller.resumeAutomation('2468');
    expect(refused, contains('not been allowed'));
    expect(controller.state.automationOn, isFalse);

    controller.state.automationOn = true;
    controller.state.pauseSource = 'local-api';
    final cleared = await controller.resumeFromApi();
    expect(cleared, isNull);
    expect(controller.state.paused, isFalse);
  });

  test('sell quantity refuses an unknown step and never rounds up', () {
    expect(
      () => formatSellQuantity(1.239, const SymbolRules(stepSize: 0, minQty: 0, minNotional: 0, known: false)),
      throwsException,
    );
    final qty = formatSellQuantity(
      1.239,
      const SymbolRules(stepSize: 0.01, minQty: 0.01, minNotional: 10, known: true),
    );
    expect(qty, '1.23');
    expect(
      () => formatSellQuantity(
        0.004,
        const SymbolRules(stepSize: 0.01, minQty: 0.01, minNotional: 10, known: true),
      ),
      throwsException,
    );
  });

  test('a non-4xx order error is looked up by client order id', () async {
    var posts = 0;
    var lookups = 0;
    final client = MockClient((request) async {
      if (request.url.path == '/api/v3/exchangeInfo') {
        return http.Response(
          jsonEncode({
            'symbols': [
              {
                'filters': [
                  {'filterType': 'LOT_SIZE', 'stepSize': '0.00001000', 'minQty': '0.00001000'},
                  {'filterType': 'NOTIONAL', 'minNotional': '10'},
                ],
              },
            ],
          }),
          200,
        );
      }
      if (request.method == 'POST' && request.url.path == '/api/v3/order') {
        posts += 1;
        throw const SocketException('connection reset');
      }
      if (request.method == 'GET' && request.url.path == '/api/v3/order') {
        lookups += 1;
        expect(request.url.queryParameters['origClientOrderId'], isNotEmpty);
        return http.Response(jsonEncode({'executedQty': '0.1', 'cummulativeQuoteQty': '20', 'status': 'FILLED'}), 200);
      }
      return http.Response('{}', 404);
    });
    final order = await ExchangeClient(httpClient: client).marketBuy(
      apiKey: 'k',
      secret: 's',
      symbol: 'BTCUSDT',
      quoteUsd: 20,
    );
    expect(posts, 1);
    expect(lookups, 1);
    expect(order['status'], 'FILLED');
  });

  test('local API pause does not replace an existing pause cause', () async {
    final store = MemoryStore(SavedState(
      automationOn: true,
      paused: true,
      pauseSource: 'max-loss',
      pauseReason: 'Max-loss floor reached.',
    ));
    final controller = AppController(store: store, exchange: _BalanceExchange({'USDT': 80}), market: _FixedMarket());
    controller.state = await store.load();
    await controller.pauseAll(reason: 'Paused from the local assistant API.', source: 'local-api');
    expect(controller.state.pauseSource, 'max-loss');
    expect(controller.state.pauseReason, 'Max-loss floor reached.');
    final blocked = await controller.resumeFromApi();
    expect(blocked, contains('PIN'));
    expect(controller.state.paused, isTrue);
  });

  test('dip map is rebuilt instead of keeping stale symbols', () async {
    final controller = AppController(
      store: MemoryStore(),
      exchange: _BalanceExchange({'USDT': 100}),
      market: _FixedMarket(),
      newsFeed: _QuietNews(),
    );
    controller.dips['DOGEUSDT'] = readDip('DOGEUSDT', const [], 0);
    await controller.refresh();
    expect(controller.dips.containsKey('BTCUSDT'), isTrue);
    expect(controller.dips.containsKey('DOGEUSDT'), isFalse);
  });

  test('startup drops holdings the app did not buy', () async {
    final salt = PinCrypto.randomSalt();
    final store = MemoryStore(SavedState(
      acceptedRisk: true,
      keysTested: true,
      apiKey: 'k',
      apiSecret: 's',
      pinSalt: base64Encode(salt),
      pinHash: PinCrypto.hashPin('2468', salt),
      capUsd: 80,
      holdings: [
        const Holding(symbol: 'BTCUSDT', qty: 1, costUsd: 100),
        Holding(symbol: 'ETHUSDT', qty: 0.2, costUsd: 40, dcaAdds: 1, lastBuyAt: DateTime.utc(2026, 12, 1), lastBuyPrice: 200),
      ],
    ));
    final controller = AppController(
      store: store,
      exchange: _BalanceExchange({'USDT': 80, 'BTC': 1, 'ETH': 0.2}),
      market: _FixedMarket(),
      newsFeed: _QuietNews(),
    );
    await controller.boot();
    controller.disposeTimers();
    expect(controller.state.holdings.map((holding) => holding.symbol), ['ETHUSDT']);
  });

  test('cached ATH is not used when a fresh ATH is missing', () async {
    final dir = await Directory.systemTemp.createTemp('beta-two-ath');
    addTearDown(() => dir.delete(recursive: true));
    final cache = File('${dir.path}/ath-cache.json');
    await cache.writeAsString(jsonEncode({'BTCUSDT': 200}));
    final market = MarketData(
      athCacheFile: cache,
      httpClient: MockClient((request) async => http.Response('[]', 500)),
    );
    final ath = await market.athPrices({
      'bitcoin': {'ath': 0},
    });
    expect(ath, isEmpty);
  });

  test('queued check-in is scrubbed again when balance sharing is off', () async {
    final support = _CaptureSupport();
    final store = MemoryStore(SavedState(
      checkInEnabled: true,
      shareBalancesWithDesk: true,
      checkInLastSent: {'status': DateTime.now().toUtc().toIso8601String()},
      checkInPending: {
        'status': ['Portfolio is 1240 USDT'],
      },
    ));
    final controller = AppController(store: store, support: support, market: _FixedMarket());
    controller.state = await store.load();
    controller.state.shareBalancesWithDesk = false;
    controller.state.checkInLastSent['status'] = DateTime.now().subtract(const Duration(minutes: 6)).toIso8601String();
    await controller.flushCheckIns();
    expect(support.lastSummary, isNotNull);
    expect(support.lastSummary, isNot(contains('1240')));
  });

  test('balance sync waits until order recording finishes', () async {
    final exchange = _RaceExchange();
    final controller = _readyController(exchange: exchange, market: _FixedMarket());
    final run = controller.runAutopilot();
    await exchange.buyStarted.future;
    final sync = controller.syncAccountForTest();
    exchange.releaseBuy.complete();
    await run;
    await sync;
    expect(controller.state.holdings, isNotEmpty);
    expect(controller.state.holdings.single.qty, 0.1);
  });

  test('concurrent vault saves keep the last state readable', () async {
    final dir = await Directory.systemTemp.createTemp('beta-two-save');
    addTearDown(() => dir.delete(recursive: true));
    final store = FileStore(dir);
    await Future.wait([
      for (var i = 1; i <= 8; i++) store.save(SavedState(capUsd: i.toDouble(), acceptedRisk: true)),
    ]);
    final loaded = await store.load();
    expect(loaded.capUsd, 8);
    expect(loaded.acceptedRisk, isTrue);
  });

  test('update waits for the current autopilot run to finish', () async {
    final exchange = _SlowExchange();
    final updater = _HoldUpdater();
    final controller = _readyController(exchange: exchange, market: _FixedMarket());
    final running = AppController(
      store: controller.store,
      exchange: exchange,
      market: _FixedMarket(),
      newsFeed: _QuietNews(),
      updater: updater,
    );
    running.state = controller.state;
    running.update = const UpdateInfo(
      version: '2.0.2',
      tag: 'beta-two-2.0.2',
      exeUrl: 'https://example.com/BetaTwo.exe',
      shaUrl: 'https://example.com/SHA256SUMS.txt',
      notes: '',
    );
    final run = running.runAutopilot();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final update = running.installUpdate();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(updater.replaced, isFalse);
    await run;
    await update;
    expect(updater.replaced, isTrue);
    expect(exchange.buys, 1);
  });

  test('offline startup keeps setup and says offline retrying', () async {
    final salt = PinCrypto.randomSalt();
    final store = MemoryStore(SavedState(
      acceptedRisk: true,
      keysTested: true,
      apiKey: 'k',
      apiSecret: 's',
      pinSalt: base64Encode(salt),
      pinHash: PinCrypto.hashPin('2468', salt),
      capUsd: 80,
    ));
    final controller = AppController(
      store: store,
      exchange: _OfflineExchange(),
      market: _OfflineMarket(),
      newsFeed: _QuietNews(),
    );
    await controller.boot();
    controller.disposeTimers();
    expect(controller.setupReady, isTrue);
    expect(controller.state.keysTested, isTrue);
    expect(controller.status, 'offline, retrying');
  });
}

AppController _readyController({required SpotExchange exchange, required MarketData market}) {
  final salt = PinCrypto.randomSalt();
  final store = MemoryStore(SavedState(
    acceptedRisk: true,
    keysTested: true,
    apiKey: 'k',
    apiSecret: 's',
    pinSalt: base64Encode(salt),
    pinHash: PinCrypto.hashPin('2468', salt),
    capUsd: 100,
    perCoinLimitUsd: 40,
    usdtFree: 100,
    automationOn: true,
  ));
  final controller = AppController(store: store, exchange: exchange, market: market, newsFeed: _QuietNews());
  controller.state = store.state;
  return controller;
}

StrategySnapshot _snap({
  List<Holding> holdings = const [],
  Map<String, double>? prices,
  Map<String, DipSignal>? dips,
  DateTime? now,
}) {
  return StrategySnapshot(
    holdings: holdings,
    prices: prices ?? {'BTCUSDT': 100},
    athPrices: {'BTCUSDT': 200},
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
    now: now,
  );
}

class _FixedMarket extends MarketData {
  @override
  Future<Map<String, double>> prices() async => {'BTCUSDT': 88};

  @override
  Future<Map<String, Map<String, double>>> fundamentals() async => {
        'bitcoin': {'marketCap': 900000000000, 'volume': 20000000000, 'change7d': -4, 'change30d': -8, 'ath': 200},
      };

  @override
  Future<Map<String, double>> athPrices(Map<String, Map<String, double>> fundamentals) async => {'BTCUSDT': 200};

  @override
  Future<List<Candle>> candles(String symbol, String range) async {
    final start = DateTime.utc(2026, 12, 1);
    final closes = <double>[
      120, 118, 116, 114, 112, 110, 108, 106, 104, 102, 100, 98, 96, 94, 92, 90, 88, 87, 86, 88,
    ];
    return [
      for (var i = 0; i < closes.length; i++)
        Candle(
          start.add(Duration(hours: 4 * i)),
          closes[i],
          high: closes[i] + 1,
          low: closes[i] - 1,
          volume: i >= closes.length - 3 ? 4 : 12,
        ),
    ];
  }
}

class _QuietNews extends NewsFeed {
  @override
  Future<List<NewsItem>> headlines() async => const [NewsItem('Bitcoin adoption rally', 'CoinDesk')];
}

class _SlowExchange implements SpotExchange {
  int buys = 0;

  @override
  Future<String?> testKey({required String apiKey, required String secret}) async => null;

  @override
  Future<Map<String, double>> balances({required String apiKey, required String secret}) async => {'USDT': 100};

  @override
  Future<SymbolRules> rulesFor(String symbol) async =>
      const SymbolRules(stepSize: 0.00001, minQty: 0.00001, minNotional: 10, known: true);

  @override
  Future<Map<String, dynamic>> marketBuy({
    required String apiKey,
    required String secret,
    required String symbol,
    required double quoteUsd,
  }) async {
    buys += 1;
    await Future<void>.delayed(const Duration(milliseconds: 80));
    return {'executedQty': '0.1', 'cummulativeQuoteQty': quoteUsd.toString()};
  }

  @override
  Future<Map<String, dynamic>> marketSell({
    required String apiKey,
    required String secret,
    required String symbol,
    required double quantity,
    double price = 0,
  }) async =>
      {'executedQty': quantity.toString(), 'cummulativeQuoteQty': '10'};
}

class _SwitchMarket extends _FixedMarket {
  String symbol = 'BTCUSDT';

  @override
  Future<Map<String, double>> prices() async => {symbol: 88};

  @override
  Future<Map<String, Map<String, double>>> fundamentals() async => {
        symbol == 'BTCUSDT' ? 'bitcoin' : 'ethereum': {
          'marketCap': 900000000000,
          'volume': 20000000000,
          'change7d': -4,
          'change30d': -8,
          'ath': 200,
        },
      };
}

class _OfflineMarket extends MarketData {
  @override
  Future<Map<String, double>> prices() async => throw Exception('offline');
}

class _CaptureSupport extends SupportClient {
  String? lastSummary;

  @override
  Future<String?> sendCheckIn({
    required String type,
    required String summary,
    required String installId,
    required Iterable<String> knownSecrets,
    Map<String, double>? balances,
  }) async {
    lastSummary = summary;
    return null;
  }
}

class _HoldUpdater extends AppUpdater {
  bool replaced = false;

  @override
  Future<File> downloadAndVerify(UpdateInfo info, Directory workDir) async {
    return File('${workDir.path}/BetaTwo-update.exe');
  }

  @override
  Future<void> replaceAndRestart(File downloaded) async {
    replaced = true;
  }
}

class _OfflineExchange extends _BalanceExchange {
  _OfflineExchange() : super({'USDT': 80});

  @override
  Future<String?> testKey({required String apiKey, required String secret}) async {
    throw Exception('offline');
  }
}

class _RaceExchange extends _SlowExchange {
  final buyStarted = Completer<void>();
  final releaseBuy = Completer<void>();

  @override
  Future<Map<String, double>> balances({required String apiKey, required String secret}) async {
    return {'USDT': 90, 'BTC': stateQty};
  }

  double stateQty = 0;

  @override
  Future<Map<String, dynamic>> marketBuy({
    required String apiKey,
    required String secret,
    required String symbol,
    required double quoteUsd,
  }) async {
    buys += 1;
    buyStarted.complete();
    await releaseBuy.future;
    stateQty = 0.1;
    return {'executedQty': '0.1', 'cummulativeQuoteQty': quoteUsd.toString()};
  }
}

class _BalanceExchange implements SpotExchange {
  final Map<String, double> balancesMap;
  _BalanceExchange(this.balancesMap);

  @override
  Future<String?> testKey({required String apiKey, required String secret}) async => null;

  @override
  Future<Map<String, double>> balances({required String apiKey, required String secret}) async => balancesMap;

  @override
  Future<SymbolRules> rulesFor(String symbol) async =>
      const SymbolRules(stepSize: 0.00001, minQty: 0.00001, minNotional: 10, known: true);

  @override
  Future<Map<String, dynamic>> marketBuy({
    required String apiKey,
    required String secret,
    required String symbol,
    required double quoteUsd,
  }) async =>
      {'executedQty': '0', 'cummulativeQuoteQty': '0'};

  @override
  Future<Map<String, dynamic>> marketSell({
    required String apiKey,
    required String secret,
    required String symbol,
    required double quantity,
    double price = 0,
  }) async =>
      {'executedQty': '0', 'cummulativeQuoteQty': '0'};
}
