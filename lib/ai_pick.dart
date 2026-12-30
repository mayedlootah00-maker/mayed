import 'models.dart';
import 'news.dart';

const _positive = [
  'surge', 'rally', 'gain', 'approval', 'adoption', 'record', 'inflow', 'upgrade', 'partnership', 'bull',
];
const _negative = [
  'hack', 'ban', 'crash', 'lawsuit', 'outflow', 'fraud', 'selloff', 'sell-off', 'fear', 'drop', 'plunge',
];

List<AiPick> rankCoins({
  required Map<String, Map<String, double>> fundamentals,
  required Map<String, double> prices,
  required List<NewsItem> news,
}) {
  final picks = <AiPick>[];
  for (final coin in coins) {
    final stats = fundamentals[coin.id] ?? const <String, double>{};
    final related = news.where((item) {
      final title = item.title.toLowerCase();
      return title.contains(coin.name.toLowerCase()) || title.contains(coin.shortName.toLowerCase());
    }).toList();
    final used = related.isEmpty ? news.take(3).toList() : related.take(4).toList();
    var sentiment = 0;
    for (final item in used) {
      final title = item.title.toLowerCase();
      if (_positive.any(title.contains)) sentiment += 1;
      if (_negative.any(title.contains)) sentiment -= 1;
    }
    final change30 = stats['change30d'] ?? 0;
    final change7 = stats['change7d'] ?? 0;
    final cap = stats['marketCap'] ?? 0;
    final volume = stats['volume'] ?? 0;
    var score = 50.0;
    score += change30.clamp(-20, 20);
    score += (change7.clamp(-10, 10)) * 0.5;
    score += sentiment * 6;
    if (cap > 50000000000) score += 8;
    if (volume > 1000000000) score += 4;
    if ((prices[coin.symbol] ?? 0) <= 0) score -= 20;

    final confidence = score >= 70
        ? 'high'
        : score >= 55
            ? 'medium'
            : 'low';
    final base = score >= 70
        ? 18
        : score >= 55
            ? 10
            : 4;
    final upsideLow = base;
    final upsideHigh = base + (confidence == 'high' ? 22 : confidence == 'medium' ? 16 : 10);
    final trendWord = change30 >= 0 ? 'up' : 'down';
    final reason =
        '${coin.name} scores ${score.toStringAsFixed(0)} from recent news, a 30-day move that is $trendWord ${change30.abs().toStringAsFixed(1)}%, and its market size. This is a rules-based estimate, not a promise.';
    picks.add(AiPick(
      coin: coin,
      score: score,
      reason: reason,
      upsideLow: upsideLow,
      upsideHigh: upsideHigh,
      confidence: confidence,
      sources: used.map((item) => '${item.source}: ${item.title}').toList(),
    ));
  }
  picks.sort((a, b) => b.score.compareTo(a.score));
  return picks;
}
