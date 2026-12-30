/// Public HTTPS only. Private and local addresses are blocked.
class NetGuard {
  static const allowedHosts = {
    'api.binance.com',
    'api1.binance.com',
    'api2.binance.com',
    'api3.binance.com',
    'api4.binance.com',
    'data-api.binance.vision',
    'api.coingecko.com',
    'www.coindesk.com',
    'coindesk.com',
    'cointelegraph.com',
    'www.cointelegraph.com',
    'family-trade-feed.apps.grok.bot',
    'api.openai.com',
    'api.x.ai',
    'api.anthropic.com',
    'generativelanguage.googleapis.com',
    'api.alternative.me',
    'api.github.com',
    'github.com',
    'objects.githubusercontent.com',
    'release-assets.githubusercontent.com',
  };

  static final extraHosts = <String>{};

  static void allowConfiguredHost(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return;
    if (_isPrivateHost(uri.host.toLowerCase())) return;
    extraHosts.add(uri.host.toLowerCase());
  }

  /// Local Ollama only. No other loopback or private address is allowed.
  static void assertLocalOllama(Uri uri) {
    final host = uri.host.toLowerCase();
    final loopback = host == '127.0.0.1' || host == 'localhost';
    if (uri.scheme != 'http' || !loopback || uri.port != 11434) {
      throw StateError('Only the local Ollama port is allowed on this computer.');
    }
  }

  static void assertAllowed(Uri uri) {
    if (uri.scheme != 'https') {
      throw StateError('Beta Two only uses public HTTPS.');
    }
    final host = uri.host.toLowerCase();
    if (_isPrivateHost(host) || (!allowedHosts.contains(host) && !extraHosts.contains(host))) {
      throw StateError('Blocked a non-public address.');
    }
  }

  static bool _isPrivateHost(String host) {
    if (host == 'localhost' || host.endsWith('.local') || host.endsWith('.lan')) {
      return true;
    }
    final parts = host.split('.');
    if (parts.length == 4 && parts.every((part) => int.tryParse(part) != null)) {
      final a = int.parse(parts[0]);
      final b = int.parse(parts[1]);
      if (a == 10 || a == 127 || a == 0) return true;
      if (a == 192 && b == 168) return true;
      if (a == 172 && b >= 16 && b <= 31) return true;
      if (a == 100 && b >= 64 && b <= 127) return true;
      if (a == 169 && b == 254) return true;
    }
    return false;
  }
}
