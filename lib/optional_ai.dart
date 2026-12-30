import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';
import 'net_guard.dart';
import 'news.dart';

/// Optional user-entered AI key. Never baked in. Rules-based scoring works without it.
class OptionalAi {
  final http.Client httpClient;
  OptionalAi({http.Client? httpClient}) : httpClient = httpClient ?? http.Client();

  Future<AiPick?> refine({
    required String apiKey,
    required List<AiPick> ranked,
    required List<NewsItem> news,
  }) async {
    if (apiKey.trim().isEmpty || ranked.isEmpty) return null;
    try {
      final uri = Uri.parse('https://api.openai.com/v1/chat/completions');
      NetGuard.assertAllowed(uri);
      final best = ranked.first;
      final res = await httpClient
          .post(
            uri,
            headers: {
              'Authorization': 'Bearer $apiKey',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'model': 'gpt-4o-mini',
              'temperature': 0.2,
              'messages': [
                {
                  'role': 'system',
                  'content':
                      'You explain a long-term crypto hold pick in plain English. Reply with JSON only: {"symbol":"BTCUSDT","reason":"...","upsideLow":8,"upsideHigh":20,"confidence":"medium"}. This is an estimate, not a guarantee. No short selling, leverage, or trading advice beyond a hold.',
                },
                {
                  'role': 'user',
                  'content': jsonEncode({
                    'ranked': ranked
                        .map((pick) => {
                              'symbol': pick.coin.symbol,
                              'score': pick.score,
                              'reason': pick.reason,
                            })
                        .toList(),
                    'headlines': news.take(8).map((item) => item.title).toList(),
                    'fallback': best.coin.symbol,
                  }),
                },
              ],
            }),
          )
          .timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) return null;
      final decoded = jsonDecode(res.body) as Map<String, dynamic>;
      final content = (((decoded['choices'] as List).first as Map)['message'] as Map)['content'] as String;
      final start = content.indexOf('{');
      final end = content.lastIndexOf('}');
      if (start < 0 || end <= start) return null;
      final pick = jsonDecode(content.substring(start, end + 1)) as Map<String, dynamic>;
      final symbol = pick['symbol']?.toString() ?? best.coin.symbol;
      final coin = coins.firstWhere((item) => item.symbol == symbol, orElse: () => best.coin);
      return AiPick(
        coin: coin,
        score: best.score,
        reason:
            '${pick['reason'] ?? best.reason} This is an estimate, not a guarantee.',
        upsideLow: (pick['upsideLow'] as num?)?.toInt() ?? best.upsideLow,
        upsideHigh: (pick['upsideHigh'] as num?)?.toInt() ?? best.upsideHigh,
        confidence: pick['confidence']?.toString() ?? best.confidence,
        sources: best.sources,
      );
    } catch (_) {
      return null;
    }
  }
}
