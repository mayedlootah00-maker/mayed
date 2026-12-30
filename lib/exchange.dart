import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import 'net_guard.dart';
import 'spot.dart';

/// Talks only to Binance spot over public HTTPS.
/// Keys stay on this computer and are never sent to the host server.
class ExchangeClient implements SpotExchange {
  final http.Client httpClient;
  ExchangeClient({http.Client? httpClient}) : httpClient = httpClient ?? http.Client();
  final Map<String, double> _steps = {};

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
      if (restrictions['enableFutures'] == true || restrictions['enableMargin'] == true) {
        return 'This key allows futures or margin. Create a spot-only key with withdrawals OFF.';
      }
      if (restrictions['enableSpotAndMarginTrading'] != true) {
        return 'Turn on Enable Spot & Margin Trading for this key. Leave withdrawals OFF.';
      }
      return null;
    } catch (_) {
      try {
        final account = await _signedGet('/api/v3/account', apiKey, secret, {'omitZeroBalances': 'true'});
        if (account['canWithdraw'] == true) {
          return 'Withdrawals are ON for this Binance key. Turn withdrawals OFF, then test again.';
        }
        if (account['canTrade'] != true) {
          return 'This key cannot trade. Enable Spot trading and leave withdrawals OFF.';
        }
        return null;
      } catch (e) {
        return 'Could not test the Binance key from this internet connection. Check the key, the secret, and that Binance is reachable.';
      }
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
  Future<Map<String, dynamic>> marketBuy({
    required String apiKey,
    required String secret,
    required String symbol,
    required double quoteUsd,
  }) {
    return _signedPost('/api/v3/order', apiKey, secret, {
      'symbol': symbol,
      'side': 'BUY',
      'type': 'MARKET',
      'quoteOrderQty': quoteUsd.toStringAsFixed(2),
      'newOrderRespType': 'FULL',
    });
  }

  @override
  Future<Map<String, dynamic>> marketSell({
    required String apiKey,
    required String secret,
    required String symbol,
    required double quantity,
  }) async {
    final qty = await _formatQty(symbol, quantity);
    return _signedPost('/api/v3/order', apiKey, secret, {
      'symbol': symbol,
      'side': 'SELL',
      'type': 'MARKET',
      'quantity': qty,
      'newOrderRespType': 'FULL',
    });
  }

  Future<String> _formatQty(String symbol, double quantity) async {
    final step = await _stepSize(symbol);
    if (step <= 0) return quantity.toStringAsFixed(6);
    final units = (quantity / step).floor();
    final rounded = units * step;
    final text = step >= 1 ? rounded.toStringAsFixed(0) : rounded.toStringAsFixed(_decimals(step));
    return text;
  }

  int _decimals(double step) {
    var text = step.toString();
    if (text.contains('e') || text.contains('E')) return 8;
    final dot = text.indexOf('.');
    if (dot < 0) return 0;
    return text.length - dot - 1;
  }

  Future<double> _stepSize(String symbol) async {
    if (_steps.containsKey(symbol)) return _steps[symbol]!;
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
        for (final filter in filters) {
          if (filter is Map && filter['filterType'] == 'LOT_SIZE') {
            final step = double.tryParse(filter['stepSize']?.toString() ?? '') ?? 0;
            _steps[symbol] = step;
            return step;
          }
        }
      } catch (_) {}
    }
    return 0;
  }

  Future<Map<String, dynamic>> _signedGet(
    String path,
    String apiKey,
    String secret,
    Map<String, String> query,
  ) {
    return _signed('GET', path, apiKey, secret, query);
  }

  Future<Map<String, dynamic>> _signedPost(
    String path,
    String apiKey,
    String secret,
    Map<String, String> query,
  ) {
    return _signed('POST', path, apiKey, secret, query);
  }

  Future<Map<String, dynamic>> _signed(
    String method,
    String path,
    String apiKey,
    String secret,
    Map<String, String> query,
  ) async {
    Object? lastError;
    for (final host in hosts) {
      try {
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
          lastError = Exception('Binance is unavailable from this location.');
          continue;
        }
        return _decode(res);
      } catch (e) {
        lastError = e;
      }
    }
    throw Exception(lastError ?? 'Binance request failed.');
  }

  Map<String, dynamic> _decode(http.Response res) {
    final decoded = jsonDecode(res.body);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      final msg = decoded is Map ? decoded['msg']?.toString() : null;
      throw Exception(msg ?? 'Binance request failed.');
    }
    return decoded as Map<String, dynamic>;
  }

  String _query(Map<String, String> params) =>
      params.entries.map((e) => '${e.key}=${Uri.encodeQueryComponent(e.value)}').join('&');

  String _sign(String query, String secret) =>
      Hmac(sha256, utf8.encode(secret)).convert(utf8.encode(query)).toString();
}
