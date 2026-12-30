import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'config.dart';
import 'net_guard.dart';
import 'scrub.dart';

class SupportReply {
  final DateTime at;
  final String text;
  const SupportReply(this.at, this.text);
}

class SupportClient {
  final http.Client httpClient;
  SupportClient({http.Client? httpClient}) : httpClient = httpClient ?? http.Client();

  bool get canSend => isConfiguredUrl(supportWebhookUrl);
  bool get canReadReplies => isConfiguredUrl(supportRepliesUrl);

  Future<String?> send({
    required String message,
    required String installId,
    required String replyContact,
    required List<String> errorLog,
    required Iterable<String> knownSecrets,
    Map<String, double>? balances,
  }) async {
    if (!canSend) {
      return 'Support sending is not set up yet. The message stayed on this computer.';
    }
    final cleanMessage = scrubSecrets(message, knownSecrets: knownSecrets);
    if (cleanMessage.trim().isEmpty) return 'Write the problem first.';
    if (looksLikeSecret(message) && cleanMessage.contains('[removed]')) {
      // Still send the scrubbed text. Keys never leave the computer.
    }
    final uri = Uri.parse(supportWebhookUrl);
    NetGuard.assertAllowed(uri);
    final body = <String, dynamic>{
      'message': cleanMessage,
      'appVersion': appVersion,
      'os': Platform.operatingSystem,
      'osVersion': Platform.operatingSystemVersion,
      'errorLog': errorLog.map((line) => scrubSecrets(line, knownSecrets: knownSecrets)).toList(),
      'installId': installId,
      'replyContact': scrubSecrets(replyContact, knownSecrets: knownSecrets),
    };
    if (balances != null) body['balances'] = balances;
    final res = await httpClient
        .post(
          uri,
          headers: const {'Content-Type': 'application/json', 'Accept': 'application/json'},
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 20));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      return 'Support did not accept the message. Try again later.';
    }
    return null;
  }

  Future<String?> sendCheckIn({
    required String type,
    required String summary,
    required String installId,
    required Iterable<String> knownSecrets,
    Map<String, double>? balances,
  }) async {
    if (!canSend) {
      return 'Check-in was not sent because the support address is not set yet.';
    }
    final clean = scrubSecrets(summary, knownSecrets: knownSecrets);
    final uri = Uri.parse(supportWebhookUrl);
    NetGuard.assertAllowed(uri);
    final body = <String, dynamic>{
      'kind': 'checkin',
      'type': type,
      'summary': clean,
      'appVersion': appVersion,
      'installId': installId,
    };
    if (balances != null) body['balances'] = balances;
    final res = await httpClient
        .post(
          uri,
          headers: const {'Content-Type': 'application/json', 'Accept': 'application/json'},
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 20));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      return 'Mayed\'s desk did not accept the check-in.';
    }
    return null;
  }

  Future<List<SupportReply>> replies(String installId) async {
    if (!canReadReplies) return [];
    final base = Uri.parse(supportRepliesUrl);
    final uri = base.replace(queryParameters: {
      ...base.queryParameters,
      'installId': installId,
    });
    NetGuard.assertAllowed(uri);
    final res = await httpClient.get(uri, headers: const {'Accept': 'application/json'}).timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) return [];
    final decoded = jsonDecode(res.body);
    final rows = decoded is List
        ? decoded
        : decoded is Map && decoded['replies'] is List
            ? decoded['replies'] as List
            : decoded is Map && decoded[installId] is List
                ? decoded[installId] as List
                : const [];
    final out = <SupportReply>[];
    for (final row in rows) {
      if (row is! Map) continue;
      final text = row['text']?.toString() ?? row['message']?.toString() ?? '';
      if (text.trim().isEmpty) continue;
      final at = DateTime.tryParse(row['at']?.toString() ?? '') ?? DateTime.now();
      out.add(SupportReply(at, text));
    }
    return out;
  }
}
