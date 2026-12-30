import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'config.dart';
import 'controller.dart';

/// Local-only assistant API. Bound to 127.0.0.1. Cannot trade or reveal secrets.
class LocalAssistantApi {
  HttpServer? _server;
  String token = '';
  int port = 0;

  Future<void> start(AppController controller, Directory dataDir) async {
    await dataDir.create(recursive: true);
    token = _token();
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    port = _server!.port;
    final portFile = File('${dataDir.path}${Platform.pathSeparator}beta-two-api.json');
    final tokenFile = File('${dataDir.path}${Platform.pathSeparator}beta-two-api.token');
    await portFile.writeAsString(jsonEncode({
      'host': '127.0.0.1',
      'port': port,
      'tokenFile': 'beta-two-api.token',
    }));
    await tokenFile.writeAsString(token);
    _server!.listen((request) => _handle(controller, request));
  }

  Future<void> stop() async {
    await _server?.close(force: true);
  }

  Future<void> _handle(AppController controller, HttpRequest request) async {
    final remote = request.connectionInfo?.remoteAddress;
    if (remote == null || !remote.isLoopback) {
      await _reply(request, 403, {'error': 'Local only.'});
      return;
    }
    final given = request.headers.value('x-beta-two-token') ??
        request.headers.value('authorization')?.replaceFirst(RegExp(r'^Bearer\s+', caseSensitive: false), '');
    if (given != token) {
      await _reply(request, 401, {'error': 'Missing or wrong local token.'});
      return;
    }
    final path = request.uri.path;
    if (request.method == 'GET' && path == '/status') {
      await _reply(request, 200, {
        'app': 'Beta Two',
        'appVersion': appVersion,
        'status': controller.status,
        'watchStatus': controller.watchStatus,
        'automationOn': controller.state.automationOn,
        'paused': controller.state.paused,
        'pauseReason': controller.state.pauseReason,
        'capUsd': controller.state.capUsd,
        'usdtFree': controller.state.usdtFree,
        'portfolioValue': controller.portfolioValue,
        'hubOptional': controller.market.hubNote,
        'checkInEnabled': controller.state.checkInEnabled,
        'shareBalancesWithDesk': controller.state.shareBalancesWithDesk,
      });
      return;
    }
    if (request.method == 'GET' && path == '/holdings') {
      await _reply(request, 200, {
        'holdings': controller.holdings
            .map((holding) => {
                  'symbol': holding.symbol,
                  'qty': holding.qty,
                  'price': controller.prices[holding.symbol],
                  'ath': controller.athPrices[holding.symbol],
                })
            .toList(),
      });
      return;
    }
    if (request.method == 'GET' && path == '/log') {
      await _reply(request, 200, {
        'log': controller.state.logs
            .take(50)
            .map((item) => {
                  'at': item.at.toIso8601String(),
                  'kind': item.kind,
                  'symbol': item.symbol,
                  'reason': item.reason,
                })
            .toList(),
      });
      return;
    }
    if (request.method == 'GET' && path == '/picks') {
      await _reply(request, 200, {
        'picks': controller.picks
            .map((pick) => {
                  'coin': pick.coin.name,
                  'symbol': pick.coin.symbol,
                  'score': pick.score,
                  'reason': pick.reason,
                  'confidence': pick.confidence,
                })
            .toList(),
        'watchNotes': controller.watchNotes,
      });
      return;
    }
    if (request.method == 'POST' && path == '/checkin') {
      final raw = await utf8.decoder.bind(request).join();
      Map<String, dynamic> body = {};
      if (raw.trim().isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) body = Map<String, dynamic>.from(decoded);
      }
      final result = await controller.checkIn(
        type: body['type']?.toString() ?? 'status',
        summary: body['summary']?.toString() ?? '',
      );
      await _reply(request, result['ok'] == true ? 200 : 400, result);
      return;
    }
    if (request.method == 'GET' && path == '/checkin/replies') {
      final replies = await controller.checkInReplies();
      await _reply(request, 200, {'replies': replies});
      return;
    }
    if (request.method == 'POST' && path == '/pause') {
      await controller.pauseAll(reason: 'Paused from the local assistant API.');
      await _reply(request, 200, {'ok': true, 'paused': true});
      return;
    }
    if (request.method == 'POST' && path == '/resume') {
      if (!controller.state.automationOn) {
        await _reply(request, 409, {'error': 'Autopilot has not been allowed in the app yet.'});
        return;
      }
      controller.state.paused = false;
      controller.state.pauseReason = '';
      await controller.store.save(controller.state);
      await controller.runAutopilot();
      await _reply(request, 200, {'ok': true, 'paused': false});
      return;
    }
    await _reply(request, 404, {'error': 'Unknown local endpoint.'});
  }

  Future<void> _reply(HttpRequest request, int code, Map<String, dynamic> body) async {
    request.response.statusCode = code;
    request.response.headers.contentType = ContentType.json;
    request.response.write(jsonEncode(body));
    await request.response.close();
  }

  String _token() {
    final rng = Random.secure();
    return List<int>.generate(24, (_) => rng.nextInt(256)).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }
}
