import 'package:material_ui/material_ui.dart';

import 'app_store.dart';
import 'charts.dart';
import 'config.dart';
import 'controller.dart';
import 'format.dart';
import 'guide.dart';
import 'local_api.dart';
import 'models.dart';
import 'single_instance.dart';
import 'strategy.dart';

final localApi = LocalAssistantApi();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!claimSingleInstance()) {
    runApp(const MaterialApp(
      home: Scaffold(body: Center(child: Text('Beta Two is already running.'))),
    ));
    return;
  }
  final store = await FileStore.open();
  final controller = AppController(store: store);
  runApp(BetaTwoApp(controller: controller));
  await controller.boot();
  if (controller.vaultError == null) {
    await localApi.start(controller, store.directory);
  }
}

class BetaTwoApp extends StatelessWidget {
  final AppController controller;
  const BetaTwoApp({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Beta Two',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFE0B15A), brightness: Brightness.dark),
        scaffoldBackgroundColor: const Color(0xFF0E1624),
        useMaterial3: true,
      ),
      home: AnimatedBuilder(
        animation: controller,
        builder: (context, _) {
          if (controller.vaultError != null) {
            return Scaffold(body: Center(child: Text(controller.vaultError!)));
          }
          if (!controller.state.acceptedRisk) return WelcomeScreen(controller: controller);
          if (!controller.setupReady) return SetupScreen(controller: controller);
          return HomeScreen(controller: controller);
        },
      ),
    );
  }
}

class WelcomeScreen extends StatelessWidget {
  final AppController controller;
  const WelcomeScreen({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Card(
            color: const Color(0xFF172338),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Beta Two', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 12),
                  const Text(
                    'This is automated real-money investing on your own Binance spot account. The strategy is not guaranteed. Crypto can drop a lot. Start with a small amount.',
                    style: TextStyle(fontSize: 16, height: 1.4, color: Color(0xFFE0B15A)),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Check-ins with Mayed\'s desk are ON by default. When your Grok assistant gets new market data, a pick, a status update, helper-bot output, or an error, it sends a short summary, the app version, and an anonymous install id. API keys and the PIN are never sent. Exact balances are sent only if you turn on “Share balances with Mayed\'s desk”. You can turn check-ins off in Settings.',
                    style: TextStyle(fontSize: 15, height: 1.4),
                  ),
                  const SizedBox(height: 24),
                  FilledButton(onPressed: controller.acceptRisk, child: const Text('I understand. Continue setup')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SetupScreen extends StatefulWidget {
  final AppController controller;
  const SetupScreen({super.key, required this.controller});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  final keyCtrl = TextEditingController();
  final secretCtrl = TextEditingController();
  final pinCtrl = TextEditingController();
  final pinAgainCtrl = TextEditingController();
  final capCtrl = TextEditingController(text: '50');
  final capPinCtrl = TextEditingController();
  String? message;

  @override
  void dispose() {
    keyCtrl.dispose();
    secretCtrl.dispose();
    pinCtrl.dispose();
    pinAgainCtrl.dispose();
    capCtrl.dispose();
    capPinCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.all(28),
        children: [
          const Text('Set up Beta Two', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          const Text('Use your own Binance spot keys. Withdrawals must be OFF. Keys stay on this computer.'),
          const SizedBox(height: 16),
          TextField(controller: keyCtrl, decoration: const InputDecoration(labelText: 'Binance API key')),
          const SizedBox(height: 8),
          TextField(controller: secretCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'Binance API secret')),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: () async {
              final error = await c.saveAndTestKeys(keyCtrl.text, secretCtrl.text);
              setState(() => message = error ?? 'Binance key saved. Withdrawals were off.');
            },
            child: const Text('Save and test keys'),
          ),
          const SizedBox(height: 8),
          Text(c.state.keysTested ? 'Spot key tested.' : 'No tested key yet.'),
          const SizedBox(height: 16),
          TextField(controller: pinCtrl, obscureText: true, decoration: const InputDecoration(labelText: '4-digit PIN')),
          const SizedBox(height: 8),
          TextField(controller: pinAgainCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'Repeat PIN')),
          OutlinedButton(
            onPressed: () async {
              final error = await c.setPin(pinCtrl.text.trim(), pinAgainCtrl.text.trim());
              setState(() => message = error ?? 'PIN saved.');
            },
            child: const Text('Save PIN'),
          ),
          const SizedBox(height: 16),
          TextField(controller: capCtrl, decoration: const InputDecoration(labelText: 'USDT cap the app may use')),
          const SizedBox(height: 8),
          TextField(controller: capPinCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'PIN to save the cap')),
          OutlinedButton(
            onPressed: () async {
              final error = await c.setCap(double.tryParse(capCtrl.text.trim()) ?? 0, capPinCtrl.text.trim());
              setState(() => message = error ?? 'Cap saved.');
            },
            child: const Text('Save cap'),
          ),
          if (message != null) ...[const SizedBox(height: 12), Text(message!, style: const TextStyle(color: Color(0xFFE0B15A)))],
        ],
      ),
    );
  }
}

class HomeScreen extends StatefulWidget {
  final AppController controller;
  const HomeScreen({super.key, required this.controller});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int tab = 0;
  AppController get c => widget.controller;

  @override
  Widget build(BuildContext context) {
    final pages = [
      DashboardPage(controller: c),
      MarketsPage(controller: c),
      AiPickPage(controller: c),
      AiRoomPage(controller: c),
      SupportPage(controller: c),
      GuidePage(),
      SettingsPage(controller: c),
    ];
    return Scaffold(
      body: Column(
        children: [
          _TopBar(controller: c),
          if (c.state.paused)
            Container(
              width: double.infinity,
              color: const Color(0xFF7A1F1F),
              padding: const EdgeInsets.all(10),
              child: Text(c.state.pauseReason.isEmpty ? 'Autopilot is paused.' : c.state.pauseReason),
            ),
          if (c.updateNote != null)
            Container(
              width: double.infinity,
              color: const Color(0xFF1F4D3A),
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  Expanded(child: Text(c.updateNote!)),
                  TextButton(onPressed: () => c.installUpdate(), child: const Text('Update now')),
                ],
              ),
            ),
          Expanded(
            child: Row(
              children: [
                NavigationRail(
                  selectedIndex: tab,
                  onDestinationSelected: (value) => setState(() => tab = value),
                  labelType: NavigationRailLabelType.all,
                  destinations: const [
                    NavigationRailDestination(icon: Icon(Icons.pie_chart), label: Text('Dashboard')),
                    NavigationRailDestination(icon: Icon(Icons.show_chart), label: Text('Charts')),
                    NavigationRailDestination(icon: Icon(Icons.auto_awesome), label: Text('AI Pick')),
                    NavigationRailDestination(icon: Icon(Icons.forum), label: Text('AI Room')),
                    NavigationRailDestination(icon: Icon(Icons.support_agent), label: Text('Support')),
                    NavigationRailDestination(icon: Icon(Icons.menu_book), label: Text('Guide')),
                    NavigationRailDestination(icon: Icon(Icons.settings), label: Text('Settings')),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: pages[tab]),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  final AppController controller;
  const _TopBar({required this.controller});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF132033),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          const Text('Beta Two', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          const SizedBox(width: 8),
          Text(appVersion, style: const TextStyle(color: Color(0xFFB7C0CE))),
          const SizedBox(width: 12),
          Chip(
            label: Text(controller.state.automationOn && !controller.state.paused ? 'AUTOPILOT ON' : 'REAL MONEY'),
            backgroundColor: const Color(0xFF7A1F1F),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(controller.watchStatus, overflow: TextOverflow.ellipsis)),
          TextButton(onPressed: controller.loading ? null : controller.refresh, child: const Text('Refresh')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB42318)),
            onPressed: () => controller.pauseAll(),
            child: const Text('PAUSE / STOP ALL'),
          ),
        ],
      ),
    );
  }
}

class DashboardPage extends StatelessWidget {
  final AppController controller;
  const DashboardPage({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text('Dashboard', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Text(c.watchStatus, style: const TextStyle(fontSize: 18, color: Color(0xFFE0B15A))),
        ...c.watchNotes.map((note) => Padding(padding: const EdgeInsets.only(top: 4), child: Text(note))),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _Stat(label: 'Portfolio', value: formatUsd(c.portfolioValue)),
            _Stat(label: 'USDT free', value: formatUsd(c.state.usdtFree)),
            _Stat(label: 'Cap', value: formatUsd(c.state.capUsd)),
          ],
        ),
        const SizedBox(height: 8),
        Text(c.market.hubNote, style: const TextStyle(color: Color(0xFFB7C0CE))),
        if (!c.state.automationOn) ...[
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => _allow(context, c),
            child: const Text('Allow automated investment'),
          ),
        ],
        const SizedBox(height: 16),
        const Text('Holdings, all-time high, and distance to it', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        if (c.holdings.isEmpty) const Text('No coins yet. Money stays in USDT until a dip starts to bottom.'),
        ...c.holdings.map((holding) {
          final coin = coinBySymbol(holding.symbol);
          final price = c.prices[holding.symbol] ?? 0;
          final ath = c.athPrices[holding.symbol] ?? 0;
          final gap = athDistancePct(price, ath);
          return ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(coin.name),
            subtitle: Text(ath <= 0
                ? 'ATH unavailable'
                : price <= 0
                    ? 'ATH ${formatUsd(ath)}'
                    : 'ATH ${formatUsd(ath)} · ${gap.toStringAsFixed(1)}% below ATH'),
            trailing: Text(price <= 0 ? 'Price unavailable' : formatUsd(holding.qty * price)),
          );
        }),
        const SizedBox(height: 12),
        SizedBox(height: 160, child: LineChart(values: c.history.map((p) => p.valueUsd).toList())),
        const SizedBox(height: 16),
        const Text('Action log', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        ...c.state.logs.take(12).map((item) => ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(item.reason),
              subtitle: Text(_logLabel(item.kind)),
            )),
      ],
    );
  }
}

class MarketsPage extends StatelessWidget {
  final AppController controller;
  const MarketsPage({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final coin = coinBySymbol(c.selectedSymbol);
    final ath = c.athPrices[coin.symbol] ?? 0;
    final price = c.prices[coin.symbol] ?? 0;
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          SizedBox(
            width: 280,
            child: ListView(
              children: coins.map((item) {
                return ListTile(
                  selected: item.symbol == c.selectedSymbol,
                  title: Text(item.name),
                  trailing: Text((c.prices[item.symbol] ?? 0) <= 0 ? '—' : formatUsd(c.prices[item.symbol]!)),
                  onTap: () => c.loadChart(item.symbol, c.chartRange),
                );
              }).toList(),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${coin.name}  ${price <= 0 ? 'Price unavailable' : formatUsd(price)}', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                Text(ath <= 0
                    ? 'ATH unavailable'
                    : price <= 0
                        ? 'ATH ${formatUsd(ath)}'
                        : 'ATH ${formatUsd(ath)} · ${athDistancePct(price, ath).toStringAsFixed(1)}% below ATH'),
                Wrap(
                  spacing: 8,
                  children: ['1D', '1W', '1M', '1Y', 'All'].map((range) {
                    return ChoiceChip(
                      label: Text(range),
                      selected: c.chartRange == range,
                      onSelected: (_) => c.loadChart(coin.symbol, range),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                Expanded(child: CandleChart(candles: c.chart)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class AiPickPage extends StatelessWidget {
  final AppController controller;
  const AiPickPage({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final picks = controller.picks;
    if (picks.isEmpty) return const Center(child: Text('AI Pick appears after Binance prices load.'));
    final best = picks.first;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text('AI Pick', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
        const Text('Estimate only, not a guarantee.'),
        const SizedBox(height: 12),
        Text('Best pick: ${best.coin.name}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
        Text(best.reason),
        Text('Estimated 6–12 month upside: ${best.upsideLow}% to ${best.upsideHigh}%'),
        Text('Confidence: ${best.confidence}'),
        ...best.sources.map((source) => Text('• $source')),
      ],
    );
  }
}

class AiRoomPage extends StatelessWidget {
  final AppController controller;
  const AiRoomPage({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final room = controller.room;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text('AI Room', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
        const Text('Grok, Claude, ChatGPT, Gemini, and a local Ollama model can discuss the market. They can suggest only. They cannot place orders or change settings.'),
        const SizedBox(height: 12),
        FilledButton(onPressed: controller.runAiRoom, child: const Text('Ask the AI Room')),
        const SizedBox(height: 12),
        if (room == null) const Text('With no AI keys, the room shows the built-in rules score only.'),
        if (room != null) ...[
          Text(room.combined),
          ...room.voices.map((voice) => ListTile(title: Text(voice.name), subtitle: Text(voice.text))),
        ],
      ],
    );
  }
}

class SupportPage extends StatefulWidget {
  final AppController controller;
  const SupportPage({super.key, required this.controller});

  @override
  State<SupportPage> createState() => _SupportPageState();
}

class _SupportPageState extends State<SupportPage> {
  final messageCtrl = TextEditingController();
  final contactCtrl = TextEditingController();
  bool includeBalances = false;
  String? note;

  @override
  void initState() {
    super.initState();
    widget.controller.pollSupport();
  }

  @override
  void dispose() {
    messageCtrl.dispose();
    contactCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text('Support', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
        const Text('Describe the problem. Keys, secrets, and the PIN are stripped before anything is sent.'),
        const SizedBox(height: 12),
        TextField(controller: messageCtrl, maxLines: 4, decoration: const InputDecoration(labelText: 'What happened?')),
        const SizedBox(height: 8),
        TextField(controller: contactCtrl, decoration: const InputDecoration(labelText: 'Optional reply contact')),
        CheckboxListTile(
          value: includeBalances,
          onChanged: (value) => setState(() => includeBalances = value ?? false),
          title: const Text('Include balances in this support message'),
        ),
        FilledButton(
          onPressed: () async {
            await c.saveReplyContact(contactCtrl.text);
            final error = await c.sendSupport(messageCtrl.text, includeBalances: includeBalances);
            setState(() => note = error ?? 'Support message sent.');
          },
          child: const Text('Send to support'),
        ),
        if (note != null) Text(note!),
        const SizedBox(height: 16),
        const Text('Replies', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        if (!c.support.canReadReplies) const Text('Support replies are not set up yet.'),
        ...c.supportReplies.map((reply) => ListTile(title: Text(reply.text))),
      ],
    );
  }
}

class GuidePage extends StatelessWidget {
  const GuidePage({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text('Setup Guide', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
        ...setupGuideSections.map(
          (section) => Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(section.$1, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                Text(section.$2),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class SettingsPage extends StatefulWidget {
  final AppController controller;
  const SettingsPage({super.key, required this.controller});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final grokCtrl = TextEditingController();
  final claudeCtrl = TextEditingController();
  final openaiCtrl = TextEditingController();
  final geminiCtrl = TextEditingController();
  final capCtrl = TextEditingController();
  final pinCtrl = TextEditingController();
  final resumePinCtrl = TextEditingController();
  final oldPinCtrl = TextEditingController();
  final newPinCtrl = TextEditingController();
  final newPinAgainCtrl = TextEditingController();
  String? message;

  @override
  void dispose() {
    grokCtrl.dispose();
    claudeCtrl.dispose();
    openaiCtrl.dispose();
    geminiCtrl.dispose();
    capCtrl.dispose();
    pinCtrl.dispose();
    resumePinCtrl.dispose();
    oldPinCtrl.dispose();
    newPinCtrl.dispose();
    newPinAgainCtrl.dispose();
    super.dispose();
  }

  String? _typedKey(String text) {
    final value = text.trim();
    return value.isEmpty ? null : value;
  }

  Future<void> _clearAiKey({String? grok, String? claude, String? openai, String? gemini}) async {
    await widget.controller.saveRoomKeys(grok: grok, claude: claude, openai: openai, gemini: gemini);
    if (!mounted) return;
    if (grok != null) grokCtrl.clear();
    if (claude != null) claudeCtrl.clear();
    if (openai != null) openaiCtrl.clear();
    if (gemini != null) geminiCtrl.clear();
    setState(() => message = 'AI key cleared.');
  }

  Widget _aiKeyRow({
    required TextEditingController controller,
    required String label,
    required String clearKey,
    required Future<void> Function() onClear,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: TextField(controller: controller, obscureText: true, decoration: InputDecoration(labelText: label)),
        ),
        const SizedBox(width: 8),
        TextButton(key: Key(clearKey), onPressed: onClear, child: const Text('Clear')),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text('Settings', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
        Text('Beta Two $appVersion'),
        Text('Saved locally at ${c.store.locationLabel}'),
        const SizedBox(height: 8),
        SwitchListTile(
          value: c.state.sellAllAtAth,
          onChanged: c.setSellAllAtAth,
          title: const Text('Sell all at the all-time high'),
          subtitle: const Text('Off means sell 80% and keep the rest.'),
        ),
        SwitchListTile(
          value: c.state.checkInEnabled,
          onChanged: c.setCheckInEnabled,
          title: const Text('Check in with Mayed\'s desk'),
          subtitle: const Text('On by default. Sends a short summary, app version, and anonymous install id. Never sends API keys or the PIN.'),
        ),
        SwitchListTile(
          value: c.state.shareBalancesWithDesk,
          onChanged: c.setShareBalancesWithDesk,
          title: const Text('Share balances with Mayed\'s desk'),
          subtitle: const Text('Off by default. Turn on only if you want exact balances included in check-ins.'),
        ),
        SwitchListTile(
          value: c.state.sharePortfolioWithAi,
          onChanged: c.setSharePortfolioWithAi,
          title: const Text('Share holdings with outside AIs'),
          subtitle: const Text('Off by default. AI Room does not send holdings, free USDT, or the cap unless you turn this on.'),
        ),
        const SizedBox(height: 12),
        TextField(controller: capCtrl, decoration: const InputDecoration(labelText: 'New USDT cap')),
        const SizedBox(height: 8),
        TextField(controller: pinCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'PIN to change the cap')),
        OutlinedButton(
          onPressed: () async {
            final error = await c.setCap(double.tryParse(capCtrl.text.trim()) ?? 0, pinCtrl.text.trim());
            setState(() => message = error ?? 'Cap updated.');
          },
          child: const Text('Change cap'),
        ),
        const SizedBox(height: 12),
        TextField(controller: resumePinCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'PIN to resume autopilot')),
        OutlinedButton(
          onPressed: () async {
            final error = await c.resumeAutomation(resumePinCtrl.text.trim());
            setState(() => message = error ?? 'Autopilot resumed.');
          },
          child: const Text('Resume autopilot'),
        ),
        const SizedBox(height: 12),
        TextField(controller: oldPinCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'Current PIN')),
        const SizedBox(height: 8),
        TextField(controller: newPinCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'New 4-digit PIN')),
        const SizedBox(height: 8),
        TextField(controller: newPinAgainCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'Repeat new PIN')),
        OutlinedButton(
          onPressed: () async {
            final error = await c.setPin(newPinCtrl.text.trim(), newPinAgainCtrl.text.trim(), oldPin: oldPinCtrl.text.trim());
            setState(() => message = error ?? 'PIN updated.');
          },
          child: const Text('Change PIN'),
        ),
        const SizedBox(height: 16),
        const Text('Optional AI keys. A blank field keeps the saved key. Use Clear to remove it. Keys stay on this computer.'),
        const SizedBox(height: 8),
        _aiKeyRow(
          controller: grokCtrl,
          label: 'Grok key',
          clearKey: 'clear-grok-key',
          onClear: () => _clearAiKey(grok: ''),
        ),
        const SizedBox(height: 8),
        _aiKeyRow(
          controller: claudeCtrl,
          label: 'Claude key',
          clearKey: 'clear-claude-key',
          onClear: () => _clearAiKey(claude: ''),
        ),
        const SizedBox(height: 8),
        _aiKeyRow(
          controller: openaiCtrl,
          label: 'ChatGPT key',
          clearKey: 'clear-openai-key',
          onClear: () => _clearAiKey(openai: ''),
        ),
        const SizedBox(height: 8),
        _aiKeyRow(
          controller: geminiCtrl,
          label: 'Gemini key',
          clearKey: 'clear-gemini-key',
          onClear: () => _clearAiKey(gemini: ''),
        ),
        OutlinedButton(
          onPressed: () async {
            await c.saveRoomKeys(
              grok: _typedKey(grokCtrl.text),
              claude: _typedKey(claudeCtrl.text),
              openai: _typedKey(openaiCtrl.text),
              gemini: _typedKey(geminiCtrl.text),
            );
            setState(() => message = 'AI keys saved on this computer.');
          },
          child: const Text('Save AI keys'),
        ),
        const Text('If Ollama is installed on this computer, AI Room uses it automatically. No key is needed.'),
        if (message != null) ...[
          const SizedBox(height: 12),
          Text(message!, style: const TextStyle(color: Color(0xFFE0B15A))),
        ],
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final String value;
  const _Stat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 200,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: const Color(0xFF172338), borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: Color(0xFFB7C0CE))),
          Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

Future<void> _allow(BuildContext context, AppController c) async {
  final pinCtrl = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Allow automated investment?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'This is automated real-money investing. The strategy is not guaranteed. Crypto can drop a lot. Start with a small amount. After Allow, Beta Two keeps the money in USDT and waits for a dip that is starting to bottom. It does not buy immediately.',
          ),
          TextField(controller: pinCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'PIN')),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Allow')),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  final error = await c.allowAutomation(pinCtrl.text.trim());
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error ?? c.watchStatus)));
}

String _logLabel(String kind) {
  switch (kind) {
    case 'buy':
      return 'Buy';
    case 'sell':
      return 'Sell';
    case 'pause':
      return 'Pause';
    case 'resume':
      return 'Resume';
    case 'allow':
      return 'Allow';
    case 'cap':
      return 'Cap';
    case 'watch':
      return 'Watch';
    case 'checkin':
      return 'Check-in';
    case 'support':
      return 'Support';
    case 'skip':
      return 'Skipped';
    default:
      return kind;
  }
}
