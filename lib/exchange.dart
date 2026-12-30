import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import 'net_guard.dart';
import 'spot.dart';

class BinanceHttpException implements Exception {
  final int statusCode;
  final String message;
  BinanceHttpException(this.statusCode, this.message);
  @override
  String toString() => message;
}

class BinanceUnreachable implements Exception {
  @override
  String toString() => 'Binance could not be reached.';
}

class OrderOutcomeUnknown implements Exception {
  final String clientOrderId;
  final String symbol;
  OrderOutcomeUnknown(this.clientOrderId, this.symbol);
  @override
  String toString() => 'Binance order outcome is unknown for $symbol.';
}

class SymbolRules {
  final double stepSize;
  final double minQty;
  final double minNotional;
  final bool known;
  const SymbolRules({
    required this.stepSize,
    required this.minQty,
    required this.minNotional,
    required this.known,
  });
}

/// Talks only to Binance spot over public HTTPS.
/// Keys stay on this computer and are never sent to the host server.
class ExchangeClient implements SpotExchange {
  final http.Client httpClient;
  ExchangeClient({http.Client? httpClient}) : httpClient = httpClient ?? http.Client();
  final Map<String, SymbolRules> _rules = {};
  String? _orderHost;

  static const hosts = [
    'https://api.binance.com',
    'https://api1.binance.com',
    'https://api2.binance.com',
    'https://api3.binance.com',
    'https://api4.binance.com',
  ];

  @override
  Future<String?> testKey({required String apiKey, required String secret}) async {
    try {
      final restrictions = await _signedGet('/sapi/v1/account/apiRestrictions', apiKey, secret, {});
      if (restrictions['enableWithdrawals'] == true) {
        return 'Withdrawals are ON for this Binance key. Turn withdrawals OFF, then test again.';
      }
      if (restrictions['enableFutures'] == true) {
        return 'This key allows futures. Create a spot-only key with withdrawals OFF.';
      }
      if (restrictions['enableMargin'] == true) {
        return 'This key allows margin. Create a spot-only key with withdrawals OFF.';
      }
      if (restrictions['enableVanillaOptions'] == true) {
        return 'This key allows options. Create a spot-only key with withdrawals OFF.';
      }
      if (restrictions['enableInternalTransfer'] == true || restrictions['permitsUniversalTransfer'] == true) {
        return 'This key allows transfers. Create a spot-only key with withdrawals and transfers OFF.';
      }
      if (restrictions['enableSpotAndMarginTrading'] != true) {
        return 'Turn on Enable Spot & Margin Trading for this key. Leave withdrawals OFF.';
      }
      return null;
    } on BinanceHttpException catch (error) {
      if (error.statusCode >= 400 && error.statusCode < 500 && error.statusCode != 418 && error.statusCode != 429) {
        return 'Binance rejected this key. Check the key, the secret, and the key permissions.';
      }
      throw BinanceUnreachable();
    } catch (_) {
      throw BinanceUnreachable();
    }
  }

  Future<double> usdtBalance({required String apiKey, required String secret}) async {
    final all = await balances(apiKey: apiKey, secret: secret);
    return all['USDT'] ?? 0;
  }

  @override
  Future<Map<String, double>> balances({required String apiKey, required String secret}) async {
    final account = await _signedGet('/api/v3/account', apiKey, secret, {'omitZeroBalances': 'true'});
    final rows = account['balances'];
    final out = <String, double>{};
    if (rows is! List) return out;
    for (final row in rows) {
      if (row is! Map) continue;
      final asset = row['asset']?.toString() ?? '';
      final free = double.tryParse(row['free']?.toString() ?? '') ?? 0;
      if (asset.isNotEmpty) out[asset] = free;
    }
    return out;
  }

  @override
  Future<SymbolRules> rulesFor(String symbol) => _loadRules(symbol);

  @override
  Future<Map<String, dynamic>> marketBuy({
    required String apiKey,
    required String secret,
    required String symbol,
    required double quoteUsd,
  }) async {
    final rules = await _loadRules(symbol);
    if (!rules.known) {
      throw Exception('Binance step size is unknown for $symbol. The buy was refused.');
    }
    if (rules.minNotional > 0 && quoteUsd + 1e-9 < rules.minNotional) {
      throw Exception('The buy is below the Binance minimum order value for $symbol.');
    }
    final clientId = newClientOrderId();
    return _placeOrder(
      apiKey: apiKey,
      secret: secret,
      symbol: symbol,
      clientId: clientId,
      query: {
        'symbol': symbol,
        'side': 'BUY',
        'type': 'MARKET',
        'quoteOrderQty': quoteUsd.toStringAsFixed(2),
        'newOrderRespType': 'FULL',
        'newClientOrderId': clientId,
      },
    );
  }

  @override
  Future<Map<String, dynamic>> marketSell({
    required String apiKey,
    required String secret,
    required String symbol,
    required double quantity,
    double price = 0,
  }) async {
    final rules = await _loadRules(symbol);
    final qty = formatSellQuantity(quantity, rules);
    final qtyValue = double.tryParse(qty) ?? 0;
    if (price > 0 && rules.minNotional > 0 && qtyValue * price + 1e-9 < rules.minNotional) {
      throw Exception('The sell is below the Binance minimum order value for $symbol.');
    }
    final clientId = newClientOrderId();
    return _placeOrder(
      apiKey: apiKey,
      secret: secret,
      symbol: symbol,
      clientId: clientId,
      query: {
        'symbol': symbol,
        'side': 'SELL',
        'type': 'MARKET',
        'quantity': qty,
        'newOrderRespType': 'FULL',
        'newClientOrderId': clientId,
      },
    );
  }

  String newClientOrderId() {
    final rng = Random.secure();
    final tail = List<int>.generate(8, (_) => rng.nextInt(256)).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return 'bt${DateTime.now().millisecondsSinceEpoch}$tail';
  }

  Future<Map<String, dynamic>> _placeOrder({
    required String apiKey,
    required String secret,
    required String symbol,
    required String clientId,
    required Map<String, String> query,
  }) async {
    try {
      return await _signedPostOnce('/api/v3/order', apiKey, secret, query);
    } on BinanceHttpException catch (error) {
      if (error.statusCode >= 400 && error.statusCode < 500) rethrow;
      return _resolveUnknown(apiKey, secret, symbol, clientId);
    } catch (_) {
      return _resolveUnknown(apiKey, secret, symbol, clientId);
    }
  }

  Future<Map<String, dynamic>> _resolveUnknown(
    String apiKey,
    String secret,
    String symbol,
    String clientId,
  ) async {
    try {
      return await _signedGet('/api/v3/order', apiKey, secret, {
        'symbol': symbol,
        'origClientOrderId': clientId,
      });
    } catch (_) {
      throw OrderOutcomeUnknown(clientId, symbol);
    }
  }

  Future<SymbolRules> _loadRules(String symbol) async {
    final cached = _rules[symbol];
    if (cached != null) return cached;
    for (final host in ['https://data-api.binance.vision', 'https://api.binance.com']) {
      try {
        final uri = Uri.parse('$host/api/v3/exchangeInfo?symbol=$symbol');
        NetGuard.assertAllowed(uri);
        final res = await httpClient.get(uri).timeout(const Duration(seconds: 12));
        if (res.statusCode != 200) continue;
        final json = jsonDecode(res.body) as Map<String, dynamic>;
        final symbols = json['symbols'] as List<dynamic>? ?? const [];
        if (symbols.isEmpty) continue;
        final filters = (symbols.first as Map)['filters'] as List<dynamic>? ?? const [];
        var step = 0.0;
        var minQty = 0.0;
        var minNotional = 0.0;
        var sawLot = false;
        for (final filter in filters) {
          if (filter is! Map) continue;
          if (filter['filterType'] == 'LOT_SIZE') {
            step = double.tryParse(filter['stepSize']?.toString() ?? '') ?? 0;
            minQty = double.tryParse(filter['minQty']?.toString() ?? '') ?? 0;
            sawLot = step > 0;
          }
          if (filter['filterType'] == 'NOTIONAL' || filter['filterType'] == 'MIN_NOTIONAL') {
            minNotional = double.tryParse(
                  (filter['minNotional'] ?? filter['notional'])?.toString() ?? '',
                ) ??
                minNotional;
          }
        }
        final rules = SymbolRules(stepSize: step, minQty: minQty, minNotional: minNotional, known: sawLot);
        if (rules.known) {
          _rules[symbol] = rules;
          return rules;
        }
      } catch (_) {}
    }
    return const SymbolRules(stepSize: 0, minQty: 0, minNotional: 0, known: false);
  }

  Future<Map<String, dynamic>> _signedGet(
    String path,
    String apiKey,
    String secret,
    Map<String, String> query,
  ) async {
    Object? lastError;
    for (final host in hosts) {
      try {
        final decoded = await _signedOnce('GET', host, path, apiKey, secret, query);
        _orderHost ??= host;
        return decoded;
      } catch (e) {
        lastError = e;
      }
    }
    if (lastError is BinanceHttpException) throw lastError;
    throw lastError ?? Exception('Binance request failed.');
  }

  Future<Map<String, dynamic>> _signedPostOnce(
    String path,
    String apiKey,
    String secret,
    Map<String, String> query,
  ) {
    final host = _orderHost ?? hosts.first;
    return _signedOnce('POST', host, path, apiKey, secret, query);
  }

  Future<Map<String, dynamic>> _signedOnce(
    String method,
    String host,
    String path,
    String apiKey,
    String secret,
    Map<String, String> query,
  ) async {
    final params = {
      ...query,
      'timestamp': DateTime.now().millisecondsSinceEpoch.toString(),
      'recvWindow': '10000',
    };
    final qs = _query(params);
    final sig = _sign(qs, secret);
    final uri = method == 'GET' ? Uri.parse('$host$path?$qs&signature=$sig') : Uri.parse('$host$path');
    NetGuard.assertAllowed(uri);
    final res = method == 'GET'
        ? await httpClient.get(uri, headers: {'X-MBX-APIKEY': apiKey}).timeout(const Duration(seconds: 20))
        : await httpClient
            .post(
              uri,
              headers: {
                'X-MBX-APIKEY': apiKey,
                'Content-Type': 'application/x-www-form-urlencoded',
              },
              body: '$qs&signature=$sig',
            )
            .timeout(const Duration(seconds: 20));
    if (res.statusCode == 451) {
      throw BinanceHttpException(451, 'Binance is unavailable from this location.');
    }
    if (res.statusCode >= 500) {
      throw BinanceHttpException(res.statusCode, 'Binance request failed.');
    }
    return _decode(res);
  }

  Map<String, dynamic> _decode(http.Response res) {
    final decoded = jsonDecode(res.body);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      final msg = decoded is Map ? decoded['msg']?.toString() : null;
      throw BinanceHttpException(res.statusCode, msg ?? 'Binance request failed.');
    }
    return decoded as Map<String, dynamic>;
  }

  String _query(Map<String, String> params) =>
      params.entries.map((e) => '${e.key}=${Uri.encodeQueryComponent(e.value)}').join('&');

  String _sign(String query, String secret) =>
      Hmac(sha256, utf8.encode(secret)).convert(utf8.encode(query)).toString();
}

/// Floors to the Binance step. Never rounds up. Refuses an unknown step or a quantity below minQty.
String formatSellQuantity(double quantity, SymbolRules rules) {
  if (!rules.known || rules.stepSize <= 0) {
    throw Exception('Binance step size is unknown. The sell was refused.');
  }
  final units = (quantity / rules.stepSize).floor();
  final rounded = units * rules.stepSize;
  if (rounded <= 0 || (rules.minQty > 0 && rounded + 1e-12 < rules.minQty)) {
    throw Exception('The sell quantity is below the Binance minimum.');
  }
  final text = rules.stepSize >= 1 ? rounded.toStringAsFixed(0) : rounded.toStringAsFixed(_decimals(rules.stepSize));
  return text;
}

int _decimals(double step) {
  var text = step.toString();
  if (text.contains('e') || text.contains('E')) return 8;
  final dot = text.indexOf('.');
  if (dot < 0) return 0;
  return text.length - dot - 1;
}
