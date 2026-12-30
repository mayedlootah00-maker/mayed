import 'dart:convert';

import 'package:http/http.dart' as http;

import 'net_guard.dart';

class HubStatus {
  final bool publiclyReachable;
  final String note;
  const HubStatus({required this.publiclyReachable, required this.note});
}

/// Optional read-only host server. Never send Binance keys, the PIN, or orders here.
class HubClient {
  final http.Client httpClient;
  HubClient({http.Client? httpClient}) : httpClient = httpClient ?? http.Client();

  static const origin = 'https://family-trade-feed.apps.grok.bot';

  HubStatus lastStatus = const HubStatus(
    publiclyReachable: false,
    note: 'The host server is optional. Beta Two works on its own with public prices and built-in scoring.',
  );

  Future<HubStatus> probe() async {
    final json = await getJson(const ['/api/prices', '/api/public/prices', '/api/ai-pick', '/api/health']);
    if (json != null) {
      lastStatus = const HubStatus(
        publiclyReachable: true,
        note: 'Optional host server is reachable for market data and AI picks.',
      );
    } else {
      lastStatus = const HubStatus(
        publiclyReachable: false,
        note:
            'The host server is optional and is not publicly reachable without a sign-in. Beta Two is working on its own with public prices and built-in scoring.',
      );
    }
    return lastStatus;
  }

  Future<Map<String, dynamic>?> getJson(List<String> paths) async {
    for (final path in paths) {
      try {
        final uri = Uri.parse('$origin$path');
        NetGuard.assertAllowed(uri);
        final res = await httpClient
            .get(uri, headers: const {'Accept': 'application/json'})
            .timeout(const Duration(seconds: 8));
        if (res.statusCode != 200) continue;
        final body = res.body.trim();
        if (body.isEmpty || body.startsWith('<') || body.toLowerCase().contains('sign-in')) {
          continue;
        }
        final decoded = jsonDecode(body);
        if (decoded is Map<String, dynamic>) return decoded;
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {}
    }
    return null;
  }
}
