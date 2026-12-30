import 'dart:io';

import 'package:beta_two/app_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('encrypted file store round-trips keys without leaving them in plain text', () async {
    final dir = await Directory.systemTemp.createTemp('beta-two-store');
    addTearDown(() => dir.delete(recursive: true));
    final store = FileStore(dir);
    final state = SavedState(
      acceptedRisk: true,
      apiKey: 'local-test-key',
      apiSecret: 'local-test-secret',
      capUsd: 80,
    );
    await store.save(state);
    final raw = await File('${dir.path}/vault.bin').readAsString();
    expect(raw.contains('local-test-key'), isFalse);
    expect(raw.contains('local-test-secret'), isFalse);
    final loaded = await store.load();
    expect(loaded.apiKey, 'local-test-key');
    expect(loaded.capUsd, 80);
  });
}
