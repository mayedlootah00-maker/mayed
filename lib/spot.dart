abstract class SpotExchange {
  Future<String?> testKey({required String apiKey, required String secret});
  Future<Map<String, double>> balances({required String apiKey, required String secret});
  Future<Map<String, dynamic>> marketBuy({
    required String apiKey,
    required String secret,
    required String symbol,
    required double quoteUsd,
  });
  Future<Map<String, dynamic>> marketSell({
    required String apiKey,
    required String secret,
    required String symbol,
    required double quantity,
  });
}
