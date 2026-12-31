import 'package:beta_two/app_store.dart';
import 'package:beta_two/controller.dart';
import 'package:beta_two/format.dart';
import 'package:beta_two/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('blank AI key save keeps keys that were already stored', () async {
    final store = MemoryStore(SavedState(
      grokKey: 'grok-secret',
      claudeKey: 'claude-secret',
      openaiKey: 'openai-secret',
      geminiKey: 'gemini-secret',
    ));
    final controller = AppController(store: store);
    controller.state = await store.load();
    await controller.saveRoomKeys();
    expect(controller.state.grokKey, 'grok-secret');
    expect(controller.state.claudeKey, 'claude-secret');
    expect(controller.state.openaiKey, 'openai-secret');
    expect(controller.state.geminiKey, 'gemini-secret');
    expect(controller.state.aiKey, isNull);

    await controller.saveRoomKeys(grok: 'grok-new');
    expect(controller.state.grokKey, 'grok-new');
    expect(controller.state.claudeKey, 'claude-secret');
    expect(controller.state.openaiKey, 'openai-secret');
    expect(controller.state.geminiKey, 'gemini-secret');
  });

  test('clearing one AI key leaves the others in place', () async {
    final store = MemoryStore(SavedState(
      grokKey: 'grok-secret',
      claudeKey: 'claude-secret',
      openaiKey: 'openai-secret',
      geminiKey: 'gemini-secret',
      aiKey: 'openai-secret',
    ));
    final controller = AppController(store: store);
    controller.state = await store.load();
    await controller.saveRoomKeys(openai: '');
    expect(controller.state.openaiKey, isNull);
    expect(controller.state.aiKey, isNull);
    expect(controller.state.grokKey, 'grok-secret');
    expect(controller.state.claudeKey, 'claude-secret');
    expect(controller.state.geminiKey, 'gemini-secret');
  });

  testWidgets('saving blank AI key fields keeps previously saved keys', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final store = MemoryStore(SavedState(
      grokKey: 'grok-secret',
      claudeKey: 'claude-secret',
      openaiKey: 'openai-secret',
      geminiKey: 'gemini-secret',
    ));
    final controller = AppController(store: store);
    controller.state = await store.load();

    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SettingsPage(controller: controller))));
    await tester.pump();
    await tester.ensureVisible(find.text('Save AI keys'));
    await tester.tap(find.text('Save AI keys'));
    await tester.pump();

    expect(controller.state.grokKey, 'grok-secret');
    expect(controller.state.claudeKey, 'claude-secret');
    expect(controller.state.openaiKey, 'openai-secret');
    expect(controller.state.geminiKey, 'gemini-secret');
  });

  testWidgets('Clear removes only the chosen AI key', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final store = MemoryStore(SavedState(
      grokKey: 'grok-secret',
      claudeKey: 'claude-secret',
      openaiKey: 'openai-secret',
      geminiKey: 'gemini-secret',
    ));
    final controller = AppController(store: store);
    controller.state = await store.load();

    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SettingsPage(controller: controller))));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('clear-claude-key')));
    await tester.tap(find.byKey(const Key('clear-claude-key')));
    await tester.pump();

    expect(controller.state.claudeKey, isNull);
    expect(controller.state.grokKey, 'grok-secret');
    expect(controller.state.openaiKey, 'openai-secret');
    expect(controller.state.geminiKey, 'gemini-secret');
  });

  test('prices at or above one dollar keep two decimals', () {
    expect(formatUsd(1), '\$1.00');
    expect(formatUsd(12.3), '\$12.30');
    expect(formatUsd(0), '\$0.00');
  });

  test('prices below one dollar keep enough decimals for SHIB', () {
    expect(formatUsd(0.5), '\$0.5000');
    expect(formatUsd(0.0123), '\$0.0123');
    expect(formatUsd(0.00001234), '\$0.00001234');
    expect(formatUsd(0.00001234), isNot('\$0.00'));
  });
}
