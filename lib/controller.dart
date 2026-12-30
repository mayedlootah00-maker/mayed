import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'ai_pick.dart';
import 'ai_room.dart';
import 'checkin.dart';
import 'app_store.dart';
import 'config.dart';
import 'exchange.dart';
import 'market_data.dart';
import 'models.dart';
import 'net_guard.dart';
import 'news.dart';
import 'optional_ai.dart';
import 'pin_crypto.dart';
import 'spot.dart';
import 'strategy.dart';
import 'support.dart';
import 'updater.dart';

class AppController extends ChangeNotifier {
  final AppStore store;
  final MarketData market;
  final NewsFeed newsFeed;
  final SpotExchange exchange;
  final OptionalAi optionalAi;
  final SupportClient support;
  final AppUpdater updater;
  final AiRoom aiRoom;
  final CheckInGate checkInGate;

  SavedState state = SavedState();
  Map<String, double> prices = {};
  Map<String, double> athPrices = {};
  Map<String, DipSignal> dips = {};
  List<NewsItem> headlines = [];
  List<AiPick> picks = [];
  List<Coin> liquid = coins.take(20).toList();
  List<Candle> chart = [];
  List<SupportReply> supportReplies = [];
  String chartRange = '1M';
  String selectedSymbol = coins.first.symbol;
  String status = 'Starting Beta Two…';
  String watchStatus = 'Set up Binance keys, a PIN, and a USDT cap.';
  List<String> watchNotes = [];
  String? error;
  String? vaultError;
  String? updateNote;
  UpdateInfo? update;
  AiRoomResult? room;
  bool loading = true;
  bool hubPublic = false;
  bool updating = false;
  bool _running = false;
  Future<void> _accountChain = Future.value();
  Timer? _watchTimer;
  Timer? _updateTimer;
  Timer? _checkInFlushTimer;

  AppController({
    required this.store,
    MarketData? market,
    NewsFeed? newsFeed,
    SpotExchange? exchange,
    OptionalAi? optionalAi,
    SupportClient? support,
    AppUpdater? updater,
    AiRoom? aiRoom,
    CheckInGate? checkInGate,
  })  : market = market ?? MarketData(),
        newsFeed = newsFeed ?? NewsFeed(),
        exchange = exchange ?? ExchangeClient(),
        optionalAi = optionalAi ?? OptionalAi(),
        support = support ?? SupportClient(),
        updater = updater ?? AppUpdater(),
        aiRoom = aiRoom ?? AiRoom(),
        checkInGate = checkInGate ?? CheckInGate();

  bool get hasPin => (state.pinHash ?? '').isNotEmpty && (state.pinSalt ?? '').isNotEmpty;
  bool get hasKeys => (state.apiKey ?? '').isNotEmpty && (state.apiSecret ?? '').isNotEmpty;
  bool get setupReady => hasKeys && state.keysTested && hasPin && state.capUsd >= minCapUsd;
  double get cash => state.usdtFree;
  List<Holding> get holdings => state.holdings.where((holding) => holding.qty > 0).toList();
  List<ValuePoint> get history => state.history;
  bool get autopilotRunning => _running;

  double get portfolioValue {
    var total = cash;
    for (final holding in holdings) {
      total += holding.qty * (prices[holding.symbol] ?? 0);
    }
    return total;
  }

  Future<void> boot() async {
    NetGuard.allowConfiguredHost(supportWebhookUrl);
    NetGuard.allowConfiguredHost(supportRepliesUrl);
    if (store is FileStore) {
      final dir = (store as FileStore).directory;
      market.athCacheFile = File('${dir.path}${Platform.pathSeparator}ath-cache.json');
    }
    try {
      state = await store.load();
    } on VaultUnreadable catch (e) {
      vaultError = e.message;
      status = e.message;
      loading = false;
      notifyListeners();
      return;
    }
    state.installId ??= _newInstallId();
    state.holdings.removeWhere((holding) => holding.dcaAdds <= 0 && holding.lastBuyAt == null);
    if (state.resumeAfterUpdate) {
      final canResume = state.automationOn && setupReady;
      state.resumeAfterUpdate = false;
      if (canResume) {
        state.paused = false;
        state.pauseReason = '';
        state.pauseSource = '';
      }
    }
    await store.save(state);
    var offline = false;
    if (hasKeys) {
      try {
        final problem = await exchange.testKey(apiKey: state.apiKey!, secret: state.apiSecret!);
        if (problem != null) {
          state.keysTested = false;
          if (state.automationOn) {
            state.paused = true;
            state.pauseReason = problem;
            state.pauseSource = 'key-check';
          }
          await store.save(state);
        }
      } catch (_) {
        offline = true;
      }
    }
    await refresh();
    if (offline || error != null) {
      status = 'offline, retrying';
      watchStatus = status;
    }
    await checkForUpdate();
    _watchTimer = Timer.periodic(const Duration(minutes: 5), (_) => runAutopilot());
    _updateTimer = Timer.periodic(const Duration(hours: 6), (_) => checkForUpdate());
    _checkInFlushTimer = Timer.periodic(const Duration(minutes: 1), (_) => flushCheckIns());
  }

  Future<void> refresh() async {
    if (vaultError != null) return;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final marketOk = await _refreshMarket();
      if (!marketOk) {
        error = 'offline, retrying';
        status = 'offline, retrying';
        watchStatus = status;
        _noteError(error!);
      } else {
        await loadChart(selectedSymbol, chartRange);
        if (hasKeys) {
          try {
            await _syncAccount();
          } catch (e) {
            _noteError('Could not read the Binance account.');
          }
        }
        _recordValue();
        await store.save(state);
        if (state.automationOn && !state.paused && !updating) {
          await runAutopilot();
        } else {
          _previewWatch();
          status = state.paused
              ? 'Autopilot paused'
              : setupReady
                  ? 'Ready. Money stays in USDT until you press Allow.'
                  : 'Finish setup: Binance keys, PIN, and USDT cap.';
        }
      }
    } catch (e) {
      error = 'offline, retrying';
      status = 'offline, retrying';
      watchStatus = status;
      _noteError(error!);
    }
    loading = false;
    notifyListeners();
  }

  Future<bool> _refreshMarket() async {
    try {
      prices = await market.prices();
      hubPublic = market.hub.lastStatus.publiclyReachable;
      headlines = await newsFeed.headlines();
      final fundamentals = await market.fundamentals();
      liquid = liquidCoins(fundamentals);
      athPrices = await market.athPrices(fundamentals);
      picks = rankCoins(fundamentals: fundamentals, prices: prices, news: headlines)
          .where((pick) => liquid.any((coin) => coin.symbol == pick.coin.symbol))
          .toList();
      if ((state.aiKey ?? '').isNotEmpty) {
        final refined = await optionalAi.refine(apiKey: state.aiKey!, ranked: picks, news: headlines);
        if (refined != null) {
          picks = [refined, ...picks.where((pick) => pick.coin.symbol != refined.coin.symbol)];
        }
      }
      await _loadDips();
      return prices.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<void> loadChart(String symbol, String range) async {
    selectedSymbol = symbol;
    chartRange = range;
    try {
      chart = await market.candles(symbol, range);
    } catch (_) {
      chart = [];
    }
    notifyListeners();
  }

  Future<void> acceptRisk() async {
    state.acceptedRisk = true;
    await store.save(state);
    notifyListeners();
  }

  Future<String?> setPin(String pin, String again, {String oldPin = ''}) async {
    if (hasPin) {
      final oldOk = await verifyPin(oldPin);
      if (!oldOk) return pinLockMessage() ?? 'Enter the current PIN to change it.';
    }
    if (!PinCrypto.isFourDigitPin(pin)) return 'Use a 4-digit PIN.';
    if (pin != again) return 'The two PINs do not match.';
    final salt = PinCrypto.randomSalt();
    state.pinSalt = base64Encode(salt);
    state.pinHash = PinCrypto.hashPin(pin, salt);
    state.pinFailCount = 0;
    state.pinLockedUntil = null;
    await store.save(state);
    notifyListeners();
    return null;
  }

  String? pinLockMessage() {
    final until = DateTime.tryParse(state.pinLockedUntil ?? '');
    if (until != null && DateTime.now().isBefore(until)) {
      return 'Too many wrong PIN attempts. Wait 15 minutes.';
    }
    return null;
  }

  Future<bool> verifyPin(String pin) async {
    if (!hasPin) return false;
    final locked = pinLockMessage();
    if (locked != null) return false;
    final ok = PinCrypto.verifyPin(pin, state.pinSalt!, state.pinHash!);
    if (ok) {
      state.pinFailCount = 0;
      state.pinLockedUntil = null;
      await store.save(state);
      return true;
    }
    state.pinFailCount += 1;
    if (state.pinFailCount >= 5) {
      state.pinLockedUntil = DateTime.now().add(const Duration(minutes: 15)).toIso8601String();
      state.pinFailCount = 0;
    }
    await store.save(state);
    return false;
  }

  bool checkPin(String pin) {
    if (!hasPin) return false;
    if (pinLockMessage() != null) return false;
    return PinCrypto.verifyPin(pin, state.pinSalt!, state.pinHash!);
  }

  Future<String?> saveAndTestKeys(String apiKey, String apiSecret) async {
    final key = apiKey.trim();
    final secret = apiSecret.trim();
    if (key.isEmpty || secret.isEmpty) return 'Paste both the Binance API key and the secret.';
    String? problem;
    try {
      problem = await exchange.testKey(apiKey: key, secret: secret);
    } catch (_) {
      return 'offline, retrying';
    }
    if (problem != null) {
      state.keysTested = false;
      await store.save(state);
      notifyListeners();
      return problem;
    }
    state.apiKey = key;
    state.apiSecret = secret;
    state.keysTested = true;
    await _syncAccount();
    await store.save(state);
    notifyListeners();
    return null;
  }

  Future<String?> setCap(double cap, String pin) async {
    if (!await verifyPin(pin)) return pinLockMessage() ?? 'Enter your PIN to change the cap.';
    if (cap < minCapUsd) return 'The cap must be at least 50 USDT. Start small.';
    if (hasKeys && cap > state.usdtFree + _holdingsValue() + 0.01) {
      return 'The cap cannot be higher than the USDT and coins this app can see.';
    }
    state.capUsd = cap;
    state.perCoinLimitUsd = cap * 0.40;
    _log('cap', '', 'USDT cap set to ${cap.toStringAsFixed(2)}.');
    await store.save(state);
    notifyListeners();
    return null;
  }

  Future<void> setSellAllAtAth(bool sellAll) async {
    state.sellAllAtAth = sellAll;
    await store.save(state);
    notifyListeners();
  }

  Future<void> saveAiKey(String key) async {
    state.aiKey = key.trim().isEmpty ? null : key.trim();
    state.openaiKey = state.aiKey;
    await store.save(state);
    notifyListeners();
  }

  Future<void> saveRoomKeys({
    String? grok,
    String? claude,
    String? openai,
    String? gemini,
  }) async {
    if (grok != null) state.grokKey = grok.trim().isEmpty ? null : grok.trim();
    if (claude != null) state.claudeKey = claude.trim().isEmpty ? null : claude.trim();
    if (openai != null) {
      state.openaiKey = openai.trim().isEmpty ? null : openai.trim();
      state.aiKey = state.openaiKey;
    }
    if (gemini != null) state.geminiKey = gemini.trim().isEmpty ? null : gemini.trim();
    await store.save(state);
    notifyListeners();
  }

  Future<void> runAiRoom() async {
    room = await aiRoom.discuss(
      context: aiRoomContext(
        prices: prices,
        picks: picks,
        headlines: headlines.map((item) => '${item.source}: ${item.title}').toList(),
        status: watchStatus,
        holdings: holdings,
        usdtFree: state.usdtFree,
        capUsd: state.capUsd,
        sharePortfolio: state.sharePortfolioWithAi,
      ),
      grokKey: state.grokKey,
      claudeKey: state.claudeKey,
      openaiKey: state.openaiKey ?? state.aiKey,
      geminiKey: state.geminiKey,
    );
    notifyListeners();
  }

  Future<void> setCheckInEnabled(bool enabled) async {
    state.checkInEnabled = enabled;
    await store.save(state);
    notifyListeners();
  }

  Future<void> setShareBalancesWithDesk(bool share) async {
    state.shareBalancesWithDesk = share;
    await store.save(state);
    notifyListeners();
  }

  Future<void> setSharePortfolioWithAi(bool share) async {
    state.sharePortfolioWithAi = share;
    await store.save(state);
    notifyListeners();
  }

  Future<Map<String, dynamic>> checkIn({required String type, required String summary}) async {
    final cleanType = type.trim().isEmpty ? 'status' : type.trim();
    final cleanSummary = summary.trim();
    if (!state.checkInEnabled) {
      return {'ok': true, 'sent': false, 'reason': 'Check-ins are turned off.'};
    }
    if (cleanSummary.isEmpty) {
      return {'ok': false, 'sent': false, 'reason': 'A short summary is required.'};
    }
    final safeSummary = state.shareBalancesWithDesk ? cleanSummary : scrubExactBalances(cleanSummary);
    final now = DateTime.now();
    final decision = checkInGate.consider(
      type: cleanType,
      summary: safeSummary,
      now: now,
      lastSent: state.checkInLastSent,
      pending: state.checkInPending,
    );
    if (!decision.sendNow) {
      await store.save(state);
      return {
        'ok': true,
        'sent': false,
        'batched': true,
        'nextAllowedAt': decision.nextAllowedAt?.toIso8601String(),
        'reason': 'Check-ins are limited to one per type every 5 minutes. This update was batched.',
      };
    }
    return _sendCheckIn(cleanType, decision.summary, now);
  }

  Future<void> flushCheckIns() async {
    if (!state.checkInEnabled || vaultError != null) return;
    final now = DateTime.now();
    final due = checkInGate.dueTypes(
      now: now,
      lastSent: state.checkInLastSent,
      pending: state.checkInPending,
    );
    for (final type in due) {
      final batched = [...?state.checkInPending[type]];
      if (batched.isEmpty) continue;
      state.checkInPending.remove(type);
      await _sendCheckIn(type, batched.join(' | '), now);
    }
  }

  Future<Map<String, dynamic>> _sendCheckIn(String cleanType, String summary, DateTime now) async {
    final outbound = state.shareBalancesWithDesk ? summary : scrubExactBalances(summary);
    final problem = await support.sendCheckIn(
      type: cleanType,
      summary: outbound,
      installId: state.installId ?? '',
      knownSecrets: [
        state.apiKey ?? '',
        state.apiSecret ?? '',
        state.aiKey ?? '',
        state.grokKey ?? '',
        state.claudeKey ?? '',
        state.openaiKey ?? '',
        state.geminiKey ?? '',
      ],
      balances: state.shareBalancesWithDesk ? _balanceSnapshot() : null,
    );
    if (problem != null) {
      state.checkInPending.putIfAbsent(cleanType, () => <String>[]).add(outbound);
      await store.save(state);
      return {'ok': false, 'sent': false, 'reason': problem};
    }
    checkInGate.markSent(
      type: cleanType,
      now: now,
      lastSent: state.checkInLastSent,
      pending: state.checkInPending,
    );
    _log('checkin', '', 'Checked in with Mayed\'s desk. Keys, PIN, and exact balances were left out unless sharing was turned on.');
    await store.save(state);
    notifyListeners();
    return {
      'ok': true,
      'sent': true,
      'type': cleanType,
      'waitForReplyMinutes': 30,
      'reason': 'Check-in sent. Wait for the desk reply, except Pause which may happen immediately.',
    };
  }

  Future<List<Map<String, String>>> checkInReplies() async {
    final replies = await support.replies(state.installId ?? '');
    supportReplies = replies;
    return replies.map((reply) => {'at': reply.at.toIso8601String(), 'text': reply.text}).toList();
  }

  Future<void> saveReplyContact(String contact) async {
    state.replyContact = contact.trim();
    await store.save(state);
    notifyListeners();
  }

  Future<String?> allowAutomation(String pin) async {
    if (!setupReady) return 'Save tested Binance keys, a PIN, and a USDT cap of at least 50 USDT first.';
    if (!await verifyPin(pin)) return pinLockMessage() ?? 'That PIN is not correct.';
    state.automationOn = true;
    state.paused = false;
    state.pauseReason = '';
    state.pauseSource = '';
    _log('allow', '', 'Automated investing is on. Beta Two will keep the money in USDT and wait for a dip that is starting to bottom.');
    await store.save(state);
    await runAutopilot();
    return null;
  }

  Future<void> pauseAll({String reason = 'Paused by you.', String source = 'user'}) async {
    if (source == 'local-api' && state.paused && state.pauseSource.isNotEmpty && state.pauseSource != 'local-api') {
      _log('pause', '', 'Local API pause left the existing pause in place.');
      await store.save(state);
      status = 'Autopilot paused';
      notifyListeners();
      return;
    }
    state.paused = true;
    state.pauseReason = reason;
    state.pauseSource = source;
    if (source != 'update') state.resumeAfterUpdate = false;
    _log('pause', '', reason);
    await store.save(state);
    status = 'Autopilot paused';
    notifyListeners();
  }

  Future<String?> resumeAutomation(String pin) async {
    if (!setupReady || !state.automationOn) {
      return 'Autopilot has not been allowed in the app yet.';
    }
    if (!await verifyPin(pin)) return pinLockMessage() ?? 'Enter your PIN to turn autopilot back on.';
    state.paused = false;
    state.pauseReason = '';
    state.pauseSource = '';
    _log('resume', '', 'Autopilot is on again. Money stays in USDT until a dip bottoms.');
    await store.save(state);
    await runAutopilot();
    return null;
  }

  Future<String?> resumeFromApi() async {
    if (!state.automationOn) return 'Autopilot has not been allowed in the app yet.';
    if (!state.paused) return null;
    if (state.pauseSource != 'local-api') {
      return 'This pause can only be cleared in the app with the PIN.';
    }
    state.paused = false;
    state.pauseReason = '';
    state.pauseSource = '';
    await store.save(state);
    await runAutopilot();
    return null;
  }

  Future<void> runAutopilot() async {
    if (_running) return;
    _running = true;
    try {
      if (!state.automationOn || state.paused || updating || !hasKeys) {
        _previewWatch();
        notifyListeners();
        return;
      }
      final marketOk = await _refreshMarket();
      if (!marketOk) {
        status = 'Autopilot skipped this check because prices could not be refreshed.';
        watchStatus = status;
        notifyListeners();
        return;
      }
      for (final holding in holdings) {
        if ((prices[holding.symbol] ?? 0) <= 0) {
          status = 'Autopilot skipped because a held coin has no price.';
          watchStatus = status;
          notifyListeners();
          return;
        }
      }
      await _syncAccount();
      final snap = _snapshot();
      if (lossFloorHit(snap, state.maxLossPct)) {
        await pauseAll(
          reason:
              'Max-loss floor reached. Holdings fell about ${state.maxLossPct.toStringAsFixed(0)}% below cost, so autopilot paused and is waiting for you.',
          source: 'max-loss',
        );
        return;
      }
      final plan = planStrategy(snap);
      watchStatus = plan.status;
      watchNotes = plan.notes;
      status = plan.status;
      for (final action in plan.actions) {
        if (state.paused || updating) break;
        try {
          if (action.kind == 'sell') {
            await _sell(action);
          } else if (action.kind == 'buy') {
            await _buy(action);
          }
          await store.save(state);
        } on OrderOutcomeUnknown {
          await pauseAll(
            reason: 'An order result is unknown. Autopilot paused so the same order is not sent twice.',
            source: 'order-unknown',
          );
          return;
        } catch (e) {
          _noteError('One autopilot action failed.');
          _log('skip', action.symbol, 'Skipped ${action.kind} on ${action.symbol}. ${e.toString().replaceFirst('Exception: ', '')}');
          await store.save(state);
        }
      }
      if (plan.actions.isEmpty) {
        _log('watch', picks.isEmpty ? '' : picks.first.coin.shortName, plan.status);
      }
      _recordValue();
      await store.save(state);
    } catch (e) {
      _noteError('Autopilot check failed.');
      status = 'Autopilot could not finish this check.';
    } finally {
      _running = false;
    }
    notifyListeners();
  }

  Future<String?> sendSupport(String message, {required bool includeBalances}) async {
    final problem = await support.send(
      message: message,
      installId: state.installId ?? '',
      replyContact: state.replyContact ?? '',
      errorLog: state.errorLog,
      knownSecrets: [
        state.apiKey ?? '',
        state.apiSecret ?? '',
        state.aiKey ?? '',
        state.grokKey ?? '',
        state.claudeKey ?? '',
        state.openaiKey ?? '',
        state.geminiKey ?? '',
      ],
      balances: includeBalances ? _balanceSnapshot() : null,
    );
    if (problem == null) {
      _log('support', '', 'Support message sent. Keys and PIN were removed first.');
      await store.save(state);
      await pollSupport();
    }
    notifyListeners();
    return problem;
  }

  Future<void> pollSupport() async {
    supportReplies = await support.replies(state.installId ?? '');
    notifyListeners();
  }

  Future<void> checkForUpdate() async {
    try {
      update = await updater.check();
      updateNote = update == null ? null : 'Update available: ${update!.version}';
    } catch (_) {
      updateNote = null;
    }
    notifyListeners();
  }

  Future<String?> installUpdate() async {
    if (update == null) return 'No update is ready.';
    final wasRunning = state.automationOn && !state.paused;
    updating = true;
    while (_running) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    state.resumeAfterUpdate = wasRunning;
    await pauseAll(reason: 'Paused for a verified app update.', source: 'update');
    try {
      final dir = await Directory.systemTemp.createTemp('beta-two-update');
      final file = await updater.downloadAndVerify(update!, dir);
      if (!state.resumeAfterUpdate) {
        // User pressed Pause during the download. Stay paused after restart.
      }
      await store.save(state);
      await updater.replaceAndRestart(file);
      return null;
    } catch (e) {
      updating = false;
      if (wasRunning && state.resumeAfterUpdate) {
        state.paused = false;
        state.pauseReason = '';
        state.pauseSource = '';
        state.resumeAfterUpdate = false;
        await store.save(state);
      } else {
        state.resumeAfterUpdate = false;
        await store.save(state);
      }
      notifyListeners();
      return e.toString().replaceFirst('Exception: ', '');
    }
  }

  void disposeTimers() {
    _watchTimer?.cancel();
    _updateTimer?.cancel();
    _checkInFlushTimer?.cancel();
  }

  Future<void> _loadDips() async {
    final next = <String, DipSignal>{};
    final symbols = <String>{
      ...holdings.map((holding) => holding.symbol),
      ...picks.take(6).map((pick) => pick.coin.symbol),
    };
    for (final symbol in symbols) {
      try {
        var candles = await market.candles(symbol, 'DIP');
        candles = closedFourHourCandles(candles, DateTime.now());
        next[symbol] = readDip(symbol, candles, prices[symbol] ?? 0);
      } catch (_) {
        next[symbol] = readDip(symbol, const [], prices[symbol] ?? 0);
      }
    }
    dips = next;
  }

  void _previewWatch() {
    final plan = planStrategy(_snapshot());
    watchStatus = state.automationOn ? plan.status : 'Press Allow when you are ready. Beta Two will not buy immediately.';
    watchNotes = plan.notes;
  }

  StrategySnapshot _snapshot() {
    return StrategySnapshot(
      holdings: holdings,
      prices: prices,
      athPrices: athPrices,
      picks: picks,
      liquid: liquid,
      dips: dips,
      capUsd: state.capUsd,
      perCoinLimitUsd: state.perCoinLimitUsd <= 0 ? state.capUsd * 0.4 : state.perCoinLimitUsd,
      usdtFree: state.usdtFree,
      sellAllAtAth: state.sellAllAtAth,
      partialSellPct: state.partialSellPct,
      now: DateTime.now(),
    );
  }

  Future<void> syncAccountForTest() => _syncAccount();

  Future<T> _withAccountLock<T>(Future<T> Function() action) {
    final done = Completer<void>();
    final previous = _accountChain;
    _accountChain = done.future;
    return previous.catchError((_) {}).then((_) => action()).whenComplete(done.complete);
  }

  Future<void> _syncAccount() {
    return _withAccountLock(_syncAccountNow);
  }

  Future<void> _syncAccountNow() async {
    final balances = await exchange.balances(apiKey: state.apiKey!, secret: state.apiSecret!);
    state.usdtFree = balances['USDT'] ?? 0;
    final next = <Holding>[];
    for (final holding in state.holdings) {
      final free = balances[coinBySymbol(holding.symbol).shortName] ?? 0;
      final qty = holding.qty < free ? holding.qty : free;
      if (qty <= 0) continue;
      final cost = holding.qty > 0 ? holding.costUsd * (qty / holding.qty) : 0.0;
      next.add(holding.copyWith(qty: qty, costUsd: cost));
    }
    state.holdings = next;
  }

  Future<void> _buy(StrategyAction action) {
    return _withAccountLock(() => _buyNow(action));
  }

  Future<void> _buyNow(StrategyAction action) async {
    if (state.paused || updating) return;
    final order = await exchange.marketBuy(
      apiKey: state.apiKey!,
      secret: state.apiSecret!,
      symbol: action.symbol,
      quoteUsd: action.usd,
    );
    final price = prices[action.symbol] ?? 0;
    final qty = double.tryParse(order['executedQty']?.toString() ?? '') ?? (price > 0 ? action.usd / price : 0);
    final cost = double.tryParse(order['cummulativeQuoteQty']?.toString() ?? '') ?? action.usd;
    _log('buy', action.symbol, action.reason, usd: cost);
    state.usdtFree = (state.usdtFree - cost).clamp(0, double.infinity);
    final index = state.holdings.indexWhere((holding) => holding.symbol == action.symbol);
    final fillPrice = qty > 0 ? cost / qty : price;
    if (index < 0) {
      state.holdings.add(Holding(
        symbol: action.symbol,
        qty: qty,
        costUsd: cost,
        dcaAdds: 1,
        lastBuyAt: DateTime.now(),
        lastBuyPrice: fillPrice,
      ));
    } else {
      final current = state.holdings[index];
      state.holdings[index] = current.copyWith(
        qty: current.qty + qty,
        costUsd: current.costUsd + cost,
        dcaAdds: current.dcaAdds + 1,
        lastBuyAt: DateTime.now(),
        lastBuyPrice: fillPrice,
      );
    }
  }

  Future<void> _sell(StrategyAction action) {
    return _withAccountLock(() => _sellNow(action));
  }

  Future<void> _sellNow(StrategyAction action) async {
    if (state.paused || updating) return;
    final order = await exchange.marketSell(
      apiKey: state.apiKey!,
      secret: state.apiSecret!,
      symbol: action.symbol,
      quantity: action.qty,
      price: prices[action.symbol] ?? 0,
    );
    final qty = double.tryParse(order['executedQty']?.toString() ?? '') ?? action.qty;
    final proceeds = double.tryParse(order['cummulativeQuoteQty']?.toString() ?? '') ?? action.usd;
    _log('sell', action.symbol, action.reason, usd: proceeds);
    state.usdtFree += proceeds;
    final index = state.holdings.indexWhere((holding) => holding.symbol == action.symbol);
    if (index < 0) return;
    final current = state.holdings[index];
    final remain = (current.qty - qty).clamp(0, double.infinity);
    if (remain <= 0) {
      state.holdings.removeAt(index);
    } else {
      final cost = current.qty > 0 ? current.costUsd * (remain / current.qty) : 0.0;
      state.holdings[index] = current.copyWith(
        qty: remain.toDouble(),
        costUsd: cost,
        soldAtAth: true,
        athAtSale: athPrices[action.symbol] ?? current.athAtSale,
      );
    }
  }

  void _recordValue() {
    state.history.add(ValuePoint(DateTime.now(), portfolioValue));
    if (state.history.length > 240) {
      state.history.removeRange(0, state.history.length - 240);
    }
  }

  void _log(String kind, String symbol, String reason, {double? usd}) {
    state.logs.insert(0, ActionLog(at: DateTime.now(), kind: kind, symbol: symbol, reason: reason, usd: usd));
    if (state.logs.length > 200) state.logs.removeRange(200, state.logs.length);
  }

  void _noteError(String message) {
    state.errorLog.insert(0, '${DateTime.now().toIso8601String()} $message');
    if (state.errorLog.length > 30) state.errorLog.removeRange(30, state.errorLog.length);
  }

  double _holdingsValue() {
    return holdings.fold(0, (sum, holding) => sum + holding.qty * (prices[holding.symbol] ?? 0));
  }

  Map<String, double> _balanceSnapshot() {
    return {
      'USDT': state.usdtFree,
      for (final holding in holdings) holding.symbol: holding.qty,
    };
  }

  String _newInstallId() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }
}

List<Candle> closedFourHourCandles(List<Candle> candles, DateTime now) {
  if (candles.isEmpty) return candles;
  final last = candles.last;
  if (now.isBefore(last.time.add(const Duration(hours: 4)))) {
    return candles.sublist(0, candles.length - 1);
  }
  return candles;
}
