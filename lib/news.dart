import 'package:http/http.dart' as http;

import 'net_guard.dart';

class NewsItem {
  final String title;
  final String source;
  const NewsItem(this.title, this.source);
}

class NewsFeed {
  final http.Client httpClient;
  NewsFeed({http.Client? httpClient}) : httpClient = httpClient ?? http.Client();

  Future<List<NewsItem>> headlines() async {
    const feeds = [
      ('CoinDesk', 'https://www.coindesk.com/arc/outboundfeeds/rss/'),
      ('Cointelegraph', 'https://cointelegraph.com/rss'),
    ];
    final items = <NewsItem>[];
    for (final feed in feeds) {
      try {
        final uri = Uri.parse(feed.$2);
        NetGuard.assertAllowed(uri);
        final res = await httpClient
            .get(uri, headers: const {'User-Agent': 'BetaTwo-news'})
            .timeout(const Duration(seconds: 10));
        if (res.statusCode != 200) continue;
        items.addAll(_titles(res.body).take(8).map((title) => NewsItem(title, feed.$1)));
      } catch (_) {}
    }
    return items;
  }

  List<String> _titles(String xml) {
    final matches = RegExp(r'<title>(?:<!\[CDATA\[)?(.*?)(?:\]\]>)?</title>', dotAll: true)
        .allMatches(xml)
        .map((m) => m.group(1)!.replaceAll(RegExp(r'\s+'), ' ').trim())
        .where((title) => title.isNotEmpty && !title.toLowerCase().contains('coindesk') && title != 'Cointelegraph.com News')
        .toList();
    return matches;
  }
}
