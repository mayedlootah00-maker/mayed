class CheckInDecision {
  final bool sendNow;
  final String summary;
  final DateTime? nextAllowedAt;

  const CheckInDecision.send(this.summary)
      : sendNow = true,
        nextAllowedAt = null;

  const CheckInDecision.batch(this.nextAllowedAt)
      : sendNow = false,
        summary = '';
}

class CheckInGate {
  static const window = Duration(minutes: 5);

  CheckInDecision consider({
    required String type,
    required String summary,
    required DateTime now,
    required Map<String, String> lastSent,
    required Map<String, List<String>> pending,
  }) {
    final previous = DateTime.tryParse(lastSent[type] ?? '');
    if (previous != null && now.difference(previous) < window) {
      pending.putIfAbsent(type, () => <String>[]).add(summary);
      return CheckInDecision.batch(previous.add(window));
    }
    final batched = [...?pending[type], summary];
    return CheckInDecision.send(batched.join(' | '));
  }

  /// Types whose 5-minute window has ended and that still have a batched summary.
  List<String> dueTypes({
    required DateTime now,
    required Map<String, String> lastSent,
    required Map<String, List<String>> pending,
  }) {
    final due = <String>[];
    for (final entry in pending.entries) {
      if (entry.value.isEmpty) continue;
      final previous = DateTime.tryParse(lastSent[entry.key] ?? '');
      if (previous == null || now.difference(previous) >= window) {
        due.add(entry.key);
      }
    }
    return due;
  }

  void markSent({
    required String type,
    required DateTime now,
    required Map<String, String> lastSent,
    required Map<String, List<String>> pending,
  }) {
    pending.remove(type);
    lastSent[type] = now.toIso8601String();
  }
}

String scrubExactBalances(String input) {
  return input.replaceAll(RegExp(r'\d[\d,]*(?:\.\d+)?'), '[number omitted]');
}
