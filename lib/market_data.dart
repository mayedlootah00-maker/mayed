import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'hub.dart';
import 'models.dart';
import 'net_guard.dart';

class MarketData {
  final http.Client httpClient;
  final HubClient hub;
  File? athCacheFile;
  MarketData({http.Client? httpClient, HubClient? hub, this.athCacheFile})
      : httpClient = httpClient ?? http.Client(),
        hub = hub ?? HubClient(httpClient: httpClient ?? http.Client());

  static const hosts = [
    'https://data-api.binance.vision',
    'https://api.binance.com',
    'https://api1.binance.com',
    'https://api2.binance.com',
  ];

  String dataSource = 'Public market prices';
  String hubNote =
      'The host server is optional. Beta Two works on its own with public prices and built-in scoring.';

  Future<Map<String, double>> prices() async {
    final status = await hub.probe();
    hubNote = status.note;
    dataSource = 'Binance public prices';
    final batch = await _allPrices();
    if (batch.isNotEmpty) return batch;
    final out = <String, double>{};
    Object? lastError;
    for (final coin in coins) {
      try {
        out[coin.symbol] = await lastPrice(coin.symbol);
      } catch (e) {
        lastError = e;
      }
    }
    if (out.isEmpty) {
      throw Exception(lastError ?? 'Price request failed.');
    }
    return out;
  }

  Future<Map<String, double>> _allPrices() async {
    for (final host in hosts) {
      try {
        final uri = Uri.parse('$host/api/v3/ticker/price');
        NetGuard.assertAllowed(uri);
        final res = await httpClient.get(uri).timeout(const Duration(seconds: 15));
        if (res.statusCode != 200) continue;
        final rows = jsonDecode(res.body) as List<dynamic>;
        final wanted = {for (final coin in coins) coin.symbol};
        final out = <String, double>{};
        for (final row in rows) {
          final map = row as Map<String, dynamic>;
          final symbol = map['symbol'] as String? ?? '';
          if (!wanted.contains(symbol)) continue;
          final price = double.tryParse(map['price']?.toString() ?? '') ?? 0;
          if (price > 0) out[symbol] = price;
        }
        if (out.isNotEmpty) return out;
      } catch (_) {}
    }
    return {};
  }

  Future<double> lastPrice(String symbol) async {
    Object? lastError;
    for (final host in hosts) {
      try {
        final uri = Uri.parse('$host/api/v3/ticker/price?symbol=$symbol');
        NetGuard.assertAllowed(uri);
        final res = await httpClient.get(uri).timeout(const Duration(seconds: 12));
        if (res.statusCode != 200) continue;
        final json = jsonDecode(res.body) as Map<String, dynamic>;
        return double.parse(json['price'] as String);
      } catch (e) {
        lastError = e;
      }
    }
    throw Exception(lastError ?? 'Price request failed.');
  }

  Future<List<Candle>> candles(String symbol, String range) async {
    final spec = switch (range) {
      '1D' => ('15m', 96),
      '1W' => ('1h', 168),
      '1M' => ('4h', 180),
      '1Y' => ('1d', 365),
      'DIP' => ('4h', 42),
      _ => ('1w', 260),
    };
    Object? lastError;
    for (final host in hosts) {
      try {
        final uri = Uri.parse(
          '$host/api/v3/klines?symbol=$symbol&interval=${spec.$1}&limit=${spec.$2}',
        );
        NetGuard.assertAllowed(uri);
        final res = await httpClient.get(uri).timeout(const Duration(seconds: 15));
        if (res.statusCode != 200) continue;
        final rows = jsonDecode(res.body) as List<dynamic>;
        return rows.map((row) {
          final item = row as List<dynamic>;
          return Candle(
            DateTime.fromMillisecondsSinceEpoch(item[0] as int),
            double.parse(item[4] as String),
            high: double.parse(item[2] as String),
            low: double.parse(item[3] as String),
            volume: double.parse(item[5] as String),
          );
        }).toList();
      } catch (e) {
        lastError = e;
      }
    }
    throw Exception(lastError ?? 'Chart request failed.');
  }

  Future<Map<String, Map<String, double>>> fundamentals() async {
    final gecko = await _gecko();
    if (gecko.isNotEmpty) return gecko;
    return _binanceVolume();
  }

  Future<Map<String, double>> athPrices(Map<String, Map<String, double>> fundamentals) async {
    final fresh = <String, double>{};
    for (final coin in coins) {
      final ath = fundamentals[coin.id]?['ath'] ?? 0;
      if (ath > 0) fresh[coin.symbol] = ath;
    }
    if (fresh.isNotEmpty) {
      await _writeAthCache(fresh);
      return fresh;
    }
    return _readAthCache();
  }

  Future<void> _writeAthCache(Map<String, double> ath) async {
    final file = athCacheFile;
    if (file == null) return;
    try {
      await file.parent.create(recursive: true);
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(jsonEncode(ath), flush: true);
      if (await file.exists()) await file.delete();
      await tmp.rename(file.path);
    } catch (_) {}
  }

  Future<Map<String, double>> _readAthCache() async {
    final file = athCacheFile;
    if (file == null || !await file.exists()) return {};
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) return {};
      final out = <String, double>{};
      decoded.forEach((key, value) {
        final ath = value is num ? value.toDouble() : double.tryParse(value.toString()) ?? 0;
        if (ath > 0) out[key.toString()] = ath;
      });
      return out;
    } catch (_) {
      return {};
    }
  }

  Future<Map<String, Map<String, double>>> _gecko() async {
    final ids = coins.map((c) => c.id).join(',');
    final uri = Uri.parse(
      'https://api.coingecko.com/api/v3/coins/markets?vs_currency=usd&ids=$ids&price_change_percentage=7d,30d',
    );
    try {
      NetGuard.assertAllowed(uri);
      final res = await httpClient.get(uri).timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) return {};
      final decoded = jsonDecode(res.body);
      if (decoded is! List) return {};
      final out = <String, Map<String, double>>{};
      for (final row in decoded) {
        final map = row as Map<String, dynamic>;
        final id = map['id'] as String? ?? '';
        out[id] = {
          'marketCap': (map['market_cap'] as num?)?.toDouble() ?? 0,
          'volume': (map['total_volume'] as num?)?.toDouble() ?? 0,
          'change7d': (map['price_change_percentage_7d_in_currency'] as num?)?.toDouble() ?? 0,
          'change30d': (map['price_change_percentage_30d_in_currency'] as num?)?.toDouble() ?? 0,
          'ath': (map['ath'] as num?)?.toDouble() ?? 0,
        };
      }
      return out;
    } catch (_) {
      return {};
    }
  }

  Future<Map<String, Map<String, double>>> _binanceVolume() async {
    for (final host in hosts) {
      try {
        final uri = Uri.parse('$host/api/v3/ticker/24hr');
        NetGuard.assertAllowed(uri);
        final res = await httpClient.get(uri).timeout(const Duration(seconds: 15));
        if (res.statusCode != 200) continue;
        final rows = jsonDecode(res.body) as List<dynamic>;
        final bySymbol = {for (final coin in coins) coin.symbol: coin};
        final out = <String, Map<String, double>>{};
        for (final row in rows) {
          final map = row as Map<String, dynamic>;
          final coin = bySymbol[map['symbol']];
          if (coin == null) continue;
          out[coin.id] = {
            'marketCap': 0,
            'volume': double.tryParse(map['quoteVolume']?.toString() ?? '') ?? 0,
            'change7d': 0,
            'change30d': double.tryParse(map['priceChangePercent']?.toString() ?? '') ?? 0,
            'ath': 0,
          };
        }
        if (out.isNotEmpty) return out;
      } catch (_) {}
    }
    return {};
  }
}
