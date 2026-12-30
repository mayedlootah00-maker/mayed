import 'package:beta_two/checkin.dart';
import 'package:beta_two/scrub.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('check-ins of the same type are batched inside 5 minutes', () {
    final gate = CheckInGate();
    final last = <String, String>{};
    final pending = <String, List<String>>{};
    final now = DateTime.utc(2026, 12, 30, 18);
    final first = gate.consider(type: 'pick', summary: 'ETH leads', now: now, lastSent: last, pending: pending);
    expect(first.sendNow, isTrue);
    gate.markSent(type: 'pick', now: now, lastSent: last, pending: pending);
    final second = gate.consider(
      type: 'pick',
      summary: 'BTC dipped',
      now: now.add(const Duration(minutes: 2)),
      lastSent: last,
      pending: pending,
    );
    expect(second.sendNow, isFalse);
    expect(pending['pick'], ['BTC dipped']);
    final later = gate.consider(
      type: 'pick',
      summary: 'SOL turned up',
      now: now.add(const Duration(minutes: 6)),
      lastSent: last,
      pending: pending,
    );
    expect(later.sendNow, isTrue);
    expect(later.summary, contains('BTC dipped'));
    expect(later.summary, contains('SOL turned up'));
  });

  test('exact balances are stripped from a check-in summary', () {
    final clean = scrubExactBalances('Portfolio is \$1,240.50 and free cash is 80 USDT.');
    expect(clean.contains('1,240.50'), isFalse);
    expect(clean.contains('80 USDT'), isFalse);
  });

  test('check-in text strips keys and pins', () {
    final clean = scrubSecrets('PIN 2468 key ABCDEFGHIJKLMNOPQRSTUVWXYZ123456');
    expect(clean.contains('2468'), isFalse);
    expect(clean.contains('ABCDEFGHIJKLMNOPQRSTUVWXYZ123456'), isFalse);
  });
}
