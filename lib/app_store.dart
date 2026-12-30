import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'dpapi.dart';
import 'models.dart';

class VaultUnreadable implements Exception {
  final String message;
  VaultUnreadable(this.message);
  @override
  String toString() => message;
}

class SavedState {
  bool acceptedRisk;
  bool keysTested;
  bool automationOn;
  bool paused;
  bool sellAllAtAth;
  bool checkInEnabled;
  bool shareBalancesWithDesk;
  bool sharePortfolioWithAi;
  bool resumeAfterUpdate;
  double usdtFree;
  double capUsd;
  double perCoinLimitUsd;
  double maxLossPct;
  double partialSellPct;
  String? pinSalt;
  String? pinHash;
  String? apiKey;
  String? apiSecret;
  String? aiKey;
  String? grokKey;
  String? claudeKey;
  String? openaiKey;
  String? geminiKey;
  String? installId;
  String? replyContact;
  String pauseReason;
  String pauseSource;
  int pinFailCount;
  String? pinLockedUntil;
  Map<String, String> checkInLastSent;
  Map<String, List<String>> checkInPending;
  List<Holding> holdings;
  List<ValuePoint> history;
  List<ActionLog> logs;
  List<String> errorLog;

  SavedState({
    this.acceptedRisk = false,
    this.keysTested = false,
    this.automationOn = false,
    this.paused = false,
    this.sellAllAtAth = true,
    this.checkInEnabled = true,
    this.shareBalancesWithDesk = false,
    this.sharePortfolioWithAi = false,
    this.resumeAfterUpdate = false,
    this.usdtFree = 0,
    this.capUsd = 0,
    this.perCoinLimitUsd = 0,
    this.maxLossPct = 20,
    this.partialSellPct = 80,
    this.pinSalt,
    this.pinHash,
    this.apiKey,
    this.apiSecret,
    this.aiKey,
    this.grokKey,
    this.claudeKey,
    this.openaiKey,
    this.geminiKey,
    this.installId,
    this.replyContact,
    this.pauseReason = '',
    this.pauseSource = '',
    this.pinFailCount = 0,
    this.pinLockedUntil,
    Map<String, String>? checkInLastSent,
    Map<String, List<String>>? checkInPending,
    List<Holding>? holdings,
    List<ValuePoint>? history,
    List<ActionLog>? logs,
    List<String>? errorLog,
  })  : checkInLastSent = checkInLastSent ?? {},
        checkInPending = checkInPending ?? {},
        holdings = holdings ?? [],
        history = history ?? [],
        logs = logs ?? [],
        errorLog = errorLog ?? [];

  Map<String, dynamic> toJson() => {
        'acceptedRisk': acceptedRisk,
        'keysTested': keysTested,
        'automationOn': automationOn,
        'paused': paused,
        'sellAllAtAth': sellAllAtAth,
        'checkInEnabled': checkInEnabled,
        'shareBalancesWithDesk': shareBalancesWithDesk,
        'sharePortfolioWithAi': sharePortfolioWithAi,
        'resumeAfterUpdate': resumeAfterUpdate,
        'usdtFree': usdtFree,
        'capUsd': capUsd,
        'perCoinLimitUsd': perCoinLimitUsd,
        'maxLossPct': maxLossPct,
        'partialSellPct': partialSellPct,
        'pinSalt': pinSalt,
        'pinHash': pinHash,
        'apiKey': apiKey,
        'apiSecret': apiSecret,
        'aiKey': aiKey,
        'grokKey': grokKey,
        'claudeKey': claudeKey,
        'openaiKey': openaiKey,
        'geminiKey': geminiKey,
        'installId': installId,
        'replyContact': replyContact,
        'pauseReason': pauseReason,
        'pauseSource': pauseSource,
        'pinFailCount': pinFailCount,
        'pinLockedUntil': pinLockedUntil,
        'checkInLastSent': checkInLastSent,
        'checkInPending': checkInPending,
        'holdings': holdings.map((h) => h.toJson()).toList(),
        'history': history.map((p) => p.toJson()).toList(),
        'logs': logs.map((item) => item.toJson()).toList(),
        'errorLog': errorLog,
      };

  factory SavedState.fromJson(Map<String, dynamic> json) => SavedState(
        acceptedRisk: json['acceptedRisk'] == true,
        keysTested: json['keysTested'] == true,
        automationOn: json['automationOn'] == true,
        paused: json['paused'] == true,
        sellAllAtAth: json['sellAllAtAth'] != false,
        checkInEnabled: json['checkInEnabled'] != false,
        shareBalancesWithDesk: json['shareBalancesWithDesk'] == true,
        sharePortfolioWithAi: json['sharePortfolioWithAi'] == true,
        resumeAfterUpdate: json['resumeAfterUpdate'] == true,
        usdtFree: (json['usdtFree'] as num?)?.toDouble() ?? 0,
        capUsd: (json['capUsd'] as num?)?.toDouble() ?? 0,
        perCoinLimitUsd: (json['perCoinLimitUsd'] as num?)?.toDouble() ?? 0,
        maxLossPct: (json['maxLossPct'] as num?)?.toDouble() ?? 20,
        partialSellPct: (json['partialSellPct'] as num?)?.toDouble() ?? 80,
        pinSalt: json['pinSalt'] as String?,
        pinHash: json['pinHash'] as String?,
        apiKey: json['apiKey'] as String?,
        apiSecret: json['apiSecret'] as String?,
        aiKey: json['aiKey'] as String?,
        grokKey: json['grokKey'] as String?,
        claudeKey: json['claudeKey'] as String?,
        openaiKey: (json['openaiKey'] as String?) ?? (json['aiKey'] as String?),
        geminiKey: json['geminiKey'] as String?,
        installId: json['installId'] as String?,
        replyContact: json['replyContact'] as String?,
        pauseReason: json['pauseReason'] as String? ?? '',
        pauseSource: json['pauseSource'] as String? ?? '',
        pinFailCount: (json['pinFailCount'] as num?)?.toInt() ?? 0,
        pinLockedUntil: json['pinLockedUntil'] as String?,
        checkInLastSent: _stringMap(json['checkInLastSent']),
        checkInPending: _pendingMap(json['checkInPending']),
        holdings: _holdings(json['holdings'] ?? json['realHoldings']),
        history: _history(json['history'] ?? json['realHistory']),
        logs: _logs(json['logs']),
        errorLog: (json['errorLog'] is List) ? (json['errorLog'] as List).map((e) => e.toString()).toList() : [],
      );

  static Map<String, String> _stringMap(Object? raw) {
    if (raw is! Map) return {};
    return raw.map((key, value) => MapEntry(key.toString(), value.toString()));
  }

  static Map<String, List<String>> _pendingMap(Object? raw) {
    if (raw is! Map) return {};
    return raw.map((key, value) {
      final items = value is List ? value.map((item) => item.toString()).toList() : <String>[];
      return MapEntry(key.toString(), items);
    });
  }

  static List<ActionLog> _logs(Object? raw) {
    if (raw is! List) return [];
    return raw.whereType<Map>().map((row) => ActionLog.fromJson(Map<String, dynamic>.from(row))).toList();
  }

  static List<Holding> _holdings(Object? raw) {
    if (raw is! List) return [];
    return raw.whereType<Map>().map((row) => Holding.fromJson(Map<String, dynamic>.from(row))).toList();
  }

  static List<ValuePoint> _history(Object? raw) {
    if (raw is! List) return [];
    return raw.whereType<Map>().map((row) => ValuePoint.fromJson(Map<String, dynamic>.from(row))).toList();
  }
}

abstract class AppStore {
  Future<SavedState> load();
  Future<void> save(SavedState state);
  String get locationLabel;
}

class MemoryStore implements AppStore {
  SavedState state;
  MemoryStore([SavedState? state]) : state = state ?? SavedState();

  @override
  String get locationLabel => 'memory';

  @override
  Future<SavedState> load() async => SavedState.fromJson(state.toJson());

  @override
  Future<void> save(SavedState next) async {
    state = SavedState.fromJson(next.toJson());
  }
}

/// Portable encrypted store: next to the app when that folder is writable, otherwise %APPDATA%\BetaTwo.
class FileStore implements AppStore {
  final Directory directory;
  FileStore(this.directory);

  Future<void> _saveChain = Future.value();
  int _tempSeq = 0;

  static Future<FileStore> open() async {
    final dir = await resolveDataDirectory();
    await dir.create(recursive: true);
    return FileStore(dir);
  }

  @override
  String get locationLabel => directory.path;

  File get _vault => File('${directory.path}${Platform.pathSeparator}vault.bin');
  File get _vaultBak => File('${directory.path}${Platform.pathSeparator}vault.bin.bak');
  File get _keyFile => File('${directory.path}${Platform.pathSeparator}vault.key');

  @override
  Future<SavedState> load() async {
    if (!await _vault.exists() && !await _vaultBak.exists()) return SavedState();
    final key = await _masterKey(createIfMissing: false);
    final primary = await _tryDecrypt(_vault, key);
    if (primary != null) return primary;
    final backup = await _tryDecrypt(_vaultBak, key);
    if (backup != null) return backup;
    throw VaultUnreadable('The saved Beta Two vault could not be decrypted. Nothing was overwritten.');
  }

  Future<SavedState?> _tryDecrypt(File file, Uint8List key) async {
    if (!await file.exists()) return null;
    try {
      final packed = base64Decode(await file.readAsString());
      if (packed.length < 28) return null;
      final nonce = packed.sublist(0, 12);
      final mac = Mac(packed.sublist(12, 28));
      final cipher = packed.sublist(28);
      final clear = await AesGcm.with256bits().decrypt(
        SecretBox(cipher, nonce: nonce, mac: mac),
        secretKey: SecretKey(key),
      );
      final json = jsonDecode(utf8.decode(clear));
      if (json is Map<String, dynamic>) return SavedState.fromJson(json);
      if (json is Map) return SavedState.fromJson(Map<String, dynamic>.from(json));
    } catch (_) {}
    return null;
  }

  @override
  Future<void> save(SavedState state) {
    final done = Completer<void>();
    final previous = _saveChain;
    _saveChain = done.future;
    return previous.catchError((_) {}).then((_) => _saveNow(state)).whenComplete(done.complete);
  }

  Future<void> _saveNow(SavedState state) async {
    await directory.create(recursive: true);
    if (await _vault.exists()) {
      final key = await _masterKey(createIfMissing: false);
      final readable = await _tryDecrypt(_vault, key) ?? await _tryDecrypt(_vaultBak, key);
      if (readable == null) {
        throw VaultUnreadable('The saved Beta Two vault could not be decrypted. Nothing was overwritten.');
      }
    }
    final key = await _masterKey(createIfMissing: true);
    final algorithm = AesGcm.with256bits();
    final nonce = algorithm.newNonce();
    final box = await algorithm.encrypt(
      utf8.encode(jsonEncode(state.toJson())),
      secretKey: SecretKey(key),
      nonce: nonce,
    );
    final packed = <int>[...box.nonce, ...box.mac.bytes, ...box.cipherText];
    _tempSeq += 1;
    final tmp = File('${_vault.path}.${DateTime.now().microsecondsSinceEpoch}.$_tempSeq.tmp');
    await tmp.writeAsString(base64Encode(packed), flush: true);
    if (await _vault.exists()) {
      if (await _vaultBak.exists()) await _vaultBak.delete();
      await _vault.copy(_vaultBak.path);
    }
    if (await _vault.exists()) await _vault.delete();
    await tmp.rename(_vault.path);
  }

  Future<Uint8List> _masterKey({required bool createIfMissing}) async {
    if (await _keyFile.exists()) {
      final raw = (await _keyFile.readAsString()).trim();
      if (raw.startsWith('dpapi:')) {
        final opened = dpapiUnprotect(Uint8List.fromList(base64Decode(raw.substring(6))));
        if (opened == null || opened.length != 32) {
          throw VaultUnreadable('The vault key could not be opened for this Windows user.');
        }
        return opened;
      }
      final plain = raw.startsWith('plain:') ? raw.substring(6) : raw;
      final key = Uint8List.fromList(base64Decode(plain));
      if (Platform.isWindows) {
        await _writeKey(key);
      }
      return key;
    }
    if (!createIfMissing || await _vault.exists()) {
      throw VaultUnreadable('The vault key is missing. Nothing was overwritten.');
    }
    final rng = Random.secure();
    final key = Uint8List.fromList(List<int>.generate(32, (_) => rng.nextInt(256)));
    await _writeKey(key);
    return key;
  }

  Future<void> _writeKey(Uint8List key) async {
    final protected = dpapiProtect(key);
    final text = protected == null ? 'plain:${base64Encode(key)}' : 'dpapi:${base64Encode(protected)}';
    final tmp = File('${_keyFile.path}.tmp');
    await tmp.writeAsString(text, flush: true);
    if (await _keyFile.exists()) await _keyFile.delete();
    await tmp.rename(_keyFile.path);
  }
}

Future<Directory> resolveDataDirectory() async {
  final override = Platform.environment['BETA_TWO_DATA'];
  if (override != null && override.trim().isNotEmpty) {
    return Directory(override);
  }
  try {
    final exeDir = File(Platform.resolvedExecutable).parent;
    final beside = Directory('${exeDir.path}${Platform.pathSeparator}BetaTwoData');
    final probe = File('${beside.path}${Platform.pathSeparator}.write-test');
    await beside.create(recursive: true);
    await probe.writeAsString('ok', flush: true);
    await probe.delete();
    return beside;
  } catch (_) {}
  if (Platform.isWindows) {
    final appData = Platform.environment['APPDATA'] ?? Platform.environment['LOCALAPPDATA'] ?? '.';
    return Directory('$appData${Platform.pathSeparator}BetaTwo');
  }
  final home = Platform.environment['HOME'] ?? '.';
  return Directory('$home${Platform.pathSeparator}.beta-two');
}
