import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';
import 'net_guard.dart';

class AiVoice {
  final String name;
  final String text;
  final bool ok;
  const AiVoice({required this.name, required this.text, required this.ok});
}

class AiRoomResult {
  final String rulesView;
  final List<AiVoice> voices;
  final String combined;
  const AiRoomResult({required this.rulesView, required this.voices, required this.combined});
}

/// Read-only discussion. This class never places orders or changes settings.
class AiRoom {
  final http.Client httpClient;
  AiRoom({http.Client? httpClient}) : httpClient = httpClient ?? http.Client();

  Future<AiRoomResult> discuss({
    required Map<String, dynamic> context,
    String? grokKey,
    String? claudeKey,
    String? openaiKey,
    String? geminiKey,
  }) async {
    final rules = _rulesView(context);
    final prompt = _prompt(context, rules);
    final voices = <AiVoice>[];
    if (_set(grokKey)) {
      voices.add(await _openAiStyle('Grok', 'https://api.x.ai/v1/chat/completions', grokKey!, 'grok-3-mini', prompt));
    }
    if (_set(claudeKey)) {
      voices.add(await _claude(claudeKey!, prompt));
    }
    if (_set(openaiKey)) {
      voices.add(await _openAiStyle('ChatGPT', 'https://api.openai.com/v1/chat/completions', openaiKey!, 'gpt-4o-mini', prompt));
    }
    if (_set(geminiKey)) {
      voices.add(await _gemini(geminiKey!, prompt));
    }
    final ollama = await _ollama(prompt);
    if (ollama != null) voices.add(ollama);

    final spoken = voices.where((voice) => voice.ok).toList();
    final combined = spoken.isEmpty
        ? '$rules No AI keys are set, and no local Ollama model answered, so this is the built-in rules score only. It is an estimate, not a guarantee.'
        : _combine(rules, spoken);
    return AiRoomResult(rulesView: rules, voices: voices, combined: combined);
  }

  bool _set(String? key) => key != null && key.trim().isNotEmpty;

  String _rulesView(Map<String, dynamic> context) {
    final pick = context['bestPick']?.toString() ?? 'none';
    final reason = context['bestReason']?.toString() ?? 'No pick yet.';
    final status = context['status']?.toString() ?? '';
    return 'Built-in rules pick: $pick. $reason Status: $status';
  }

  String _prompt(Map<String, dynamic> context, String rules) {
    return 'You are in a read-only AI room for a long-term crypto app. '
        'You may discuss and suggest. You cannot place orders, change settings, or ask for API keys. '
        'Reply in plain English in 80 words or fewer. Say this is an estimate, not a guarantee.\n'
        'Rules view: $rules\n'
        'Context JSON: ${jsonEncode(context)}';
  }

  String _combine(String rules, List<AiVoice> voices) {
    final names = voices.map((voice) => voice.name).join(', ');
    final bits = voices.map((voice) => '${voice.name}: ${voice.text}').join(' ');
    return 'Combined view from the built-in rules and $names. $rules $bits '
        'This is a discussion, not an order. Autopilot rules and your own taps are the only things that trade. Estimate only, not a guarantee.';
  }

  Future<AiVoice> _openAiStyle(String name, String url, String key, String model, String prompt) async {
    try {
      final uri = Uri.parse(url);
      NetGuard.assertAllowed(uri);
      final res = await httpClient
          .post(
            uri,
            headers: {
              'Authorization': 'Bearer $key',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'model': model,
              'temperature': 0.2,
              'messages': [
                {'role': 'user', 'content': prompt},
              ],
            }),
          )
          .timeout(const Duration(seconds: 25));
      if (res.statusCode != 200) {
        return AiVoice(name: name, text: '$name did not answer.', ok: false);
      }
      final decoded = jsonDecode(res.body) as Map<String, dynamic>;
      final text = (((decoded['choices'] as List).first as Map)['message'] as Map)['content']?.toString() ?? '';
      return AiVoice(name: name, text: text.trim().isEmpty ? '$name returned an empty view.' : text.trim(), ok: text.trim().isNotEmpty);
    } catch (_) {
      return AiVoice(name: name, text: '$name could not be reached.', ok: false);
    }
  }

  Future<AiVoice> _claude(String key, String prompt) async {
    try {
      final uri = Uri.parse('https://api.anthropic.com/v1/messages');
      NetGuard.assertAllowed(uri);
      final res = await httpClient
          .post(
            uri,
            headers: {
              'x-api-key': key,
              'anthropic-version': '2023-06-01',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'model': 'claude-3-5-haiku-latest',
              'max_tokens': 220,
              'messages': [
                {'role': 'user', 'content': prompt},
              ],
            }),
          )
          .timeout(const Duration(seconds: 25));
      if (res.statusCode != 200) {
        return const AiVoice(name: 'Claude', text: 'Claude did not answer.', ok: false);
      }
      final decoded = jsonDecode(res.body) as Map<String, dynamic>;
      final content = decoded['content'] as List<dynamic>? ?? const [];
      final text = content.isEmpty ? '' : (content.first as Map)['text']?.toString() ?? '';
      return AiVoice(name: 'Claude', text: text.trim().isEmpty ? 'Claude returned an empty view.' : text.trim(), ok: text.trim().isNotEmpty);
    } catch (_) {
      return const AiVoice(name: 'Claude', text: 'Claude could not be reached.', ok: false);
    }
  }

  Future<AiVoice> _gemini(String key, String prompt) async {
    try {
      final uri = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent?key=${Uri.encodeQueryComponent(key)}',
      );
      NetGuard.assertAllowed(uri);
      final res = await httpClient
          .post(
            uri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'contents': [
                {
                  'parts': [
                    {'text': prompt},
                  ],
                },
              ],
            }),
          )
          .timeout(const Duration(seconds: 25));
      if (res.statusCode != 200) {
        return const AiVoice(name: 'Gemini', text: 'Gemini did not answer.', ok: false);
      }
      final decoded = jsonDecode(res.body) as Map<String, dynamic>;
      final candidates = decoded['candidates'] as List<dynamic>? ?? const [];
      final parts = candidates.isEmpty ? const [] : (((candidates.first as Map)['content'] as Map)['parts'] as List? ?? const []);
      final text = parts.isEmpty ? '' : (parts.first as Map)['text']?.toString() ?? '';
      return AiVoice(name: 'Gemini', text: text.trim().isEmpty ? 'Gemini returned an empty view.' : text.trim(), ok: text.trim().isNotEmpty);
    } catch (_) {
      return const AiVoice(name: 'Gemini', text: 'Gemini could not be reached.', ok: false);
    }
  }

  Future<AiVoice?> _ollama(String prompt) async {
    try {
      final tags = Uri.parse('http://127.0.0.1:11434/api/tags');
      NetGuard.assertLocalOllama(tags);
      final tagRes = await httpClient.get(tags).timeout(const Duration(seconds: 2));
      if (tagRes.statusCode != 200) return null;
      final decoded = jsonDecode(tagRes.body) as Map<String, dynamic>;
      final models = decoded['models'] as List<dynamic>? ?? const [];
      if (models.isEmpty) return null;
      final model = (models.first as Map)['name']?.toString() ?? 'llama3.2';
      final uri = Uri.parse('http://127.0.0.1:11434/api/generate');
      NetGuard.assertLocalOllama(uri);
      final res = await httpClient
          .post(
            uri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({'model': model, 'prompt': prompt, 'stream': false}),
          )
          .timeout(const Duration(seconds: 40));
      if (res.statusCode != 200) {
        return const AiVoice(name: 'Ollama', text: 'Local Ollama did not answer.', ok: false);
      }
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      final text = body['response']?.toString() ?? '';
      return AiVoice(name: 'Ollama', text: text.trim().isEmpty ? 'Local Ollama returned an empty view.' : text.trim(), ok: text.trim().isNotEmpty);
    } catch (_) {
      return null;
    }
  }
}

Map<String, dynamic> aiRoomContext({
  required Map<String, double> prices,
  required List<AiPick> picks,
  required List<String> headlines,
  required String status,
  required List<Holding> holdings,
  required double usdtFree,
  required double capUsd,
  bool sharePortfolio = false,
}) {
  final best = picks.isEmpty ? null : picks.first;
  final context = <String, dynamic>{
    'bestPick': best?.coin.name ?? 'none',
    'bestReason': best?.reason ?? 'No pick yet.',
    'status': status,
    'prices': prices,
    'headlines': headlines.take(8).toList(),
    'picks': picks
        .take(5)
        .map((pick) => {
              'coin': pick.coin.name,
              'score': pick.score,
              'reason': pick.reason,
            })
        .toList(),
  };
  if (sharePortfolio) {
    context['usdtFree'] = usdtFree;
    context['capUsd'] = capUsd;
    context['holdings'] = holdings
        .map((holding) => {
              'symbol': holding.symbol,
              'qty': holding.qty,
            })
        .toList();
  }
  return context;
}
