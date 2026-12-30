String scrubSecrets(String input, {Iterable<String> knownSecrets = const []}) {
  var text = input;
  for (final secret in knownSecrets) {
    final value = secret.trim();
    if (value.length >= 4) {
      text = text.replaceAll(value, '[removed]');
    }
  }
  text = text.replaceAll(RegExp(r'\b\d{4}\b'), '[pin]');
  text = text.replaceAll(
    RegExp(r'(api[_-]?key|secret|password|pin)\s*[:=]\s*\S+', caseSensitive: false),
    '[removed]',
  );
  text = text.replaceAll(RegExp(r'\b[A-Za-z0-9]{32,}\b'), '[removed]');
  return text;
}

bool looksLikeSecret(String input) {
  final text = input.trim();
  if (RegExp(r'^\d{4}$').hasMatch(text)) return true;
  if (RegExp(r'[A-Za-z0-9]{32,}').hasMatch(text)) return true;
  return false;
}
