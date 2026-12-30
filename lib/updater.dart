import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import 'config.dart';
import 'net_guard.dart';

class UpdateInfo {
  final String version;
  final String tag;
  final String exeUrl;
  final String shaUrl;
  final String notes;
  const UpdateInfo({
    required this.version,
    required this.tag,
    required this.exeUrl,
    required this.shaUrl,
    required this.notes,
  });
}

class AppUpdater {
  final http.Client httpClient;
  AppUpdater({http.Client? httpClient}) : httpClient = httpClient ?? http.Client();

  Future<UpdateInfo?> check() async {
    final uri = Uri.parse('https://api.github.com/repos/$githubOwner/$githubRepo/releases');
    NetGuard.assertAllowed(uri);
    final res = await httpClient.get(uri, headers: const {
      'Accept': 'application/vnd.github+json',
      'User-Agent': 'BetaTwo-updater',
    }).timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) return null;
    final rows = jsonDecode(res.body);
    if (rows is! List) return null;
    UpdateInfo? best;
    for (final row in rows) {
      if (row is! Map) continue;
      if (row['draft'] == true || row['prerelease'] == true) continue;
      final tag = row['tag_name']?.toString() ?? '';
      if (!tag.startsWith(releaseTagPrefix)) continue;
      final version = tag.substring(releaseTagPrefix.length).replaceFirst(RegExp(r'^v'), '');
      if (!isNewerVersion(version, appVersion)) continue;
      final assets = row['assets'] as List<dynamic>? ?? const [];
      String? exeUrl;
      String? shaUrl;
      for (final asset in assets) {
        if (asset is! Map) continue;
        final name = asset['name']?.toString() ?? '';
        final url = asset['browser_download_url']?.toString() ?? '';
        if (name == 'BetaTwo.exe') exeUrl = url;
        if (name == 'BetaTwo.exe.sha256' || name == 'SHA256SUMS.txt') shaUrl = url;
      }
      if (exeUrl == null || shaUrl == null) continue;
      if (best == null || isNewerVersion(version, best.version)) {
        best = UpdateInfo(
          version: version,
          tag: tag,
          exeUrl: exeUrl,
          shaUrl: shaUrl,
          notes: row['body']?.toString() ?? '',
        );
      }
    }
    return best;
  }

  Future<File> downloadAndVerify(UpdateInfo info, Directory workDir) async {
    await workDir.create(recursive: true);
    final exeUri = Uri.parse(info.exeUrl);
    final shaUri = Uri.parse(info.shaUrl);
    NetGuard.assertAllowed(exeUri);
    NetGuard.assertAllowed(shaUri);
    final exeRes = await httpClient.get(exeUri, headers: const {'User-Agent': 'BetaTwo-updater'}).timeout(const Duration(minutes: 3));
    final shaRes = await httpClient.get(shaUri, headers: const {'User-Agent': 'BetaTwo-updater'}).timeout(const Duration(seconds: 30));
    if (exeRes.statusCode != 200 || shaRes.statusCode != 200) {
      throw Exception('Could not download the update.');
    }
    final expected = _expectedHash(shaRes.body, 'BetaTwo.exe');
    final actual = sha256.convert(exeRes.bodyBytes).toString();
    if (expected.isEmpty || expected != actual) {
      throw Exception('The update file did not match its SHA-256 checksum. Nothing was installed.');
    }
    final file = File('${workDir.path}${Platform.pathSeparator}BetaTwo-update.exe');
    await file.writeAsBytes(exeRes.bodyBytes, flush: true);
    return file;
  }

  Future<void> replaceAndRestart(File downloaded) async {
    final target = Platform.environment['BETA_TWO_EXE'] ?? Platform.resolvedExecutable;
    if (!Platform.isWindows) {
      throw Exception('Self-update runs on Windows. The verified file is at ${downloaded.path}.');
    }
    final script = File('${downloaded.parent.path}${Platform.pathSeparator}apply-update.cmd');
    final runtime = File(target).parent.path;
    final localRuntime = Platform.environment['LOCALAPPDATA'] ?? '';
    await script.writeAsString('''
@echo off
setlocal
set "PID=$pid"
:wait
tasklist /FI "PID eq %PID%" | find "%PID%" >nul
if not errorlevel 1 (
  timeout /t 1 /nobreak >nul
  goto wait
)
copy /y "${downloaded.path}" "$target"
if errorlevel 1 (
  start "" "$target"
  exit /b 1
)
if exist "$runtime\\BetaTwo-runtime" rmdir /s /q "$runtime\\BetaTwo-runtime"
if exist "$localRuntime\\BetaTwo\\runtime" rmdir /s /q "$localRuntime\\BetaTwo\\runtime"
start "" "$target"
''');
    await Process.start('cmd.exe', ['/c', script.path], mode: ProcessStartMode.detached);
    exit(0);
  }

  String _expectedHash(String body, String fileName) {
    for (final line in body.split(RegExp(r'\r?\n'))) {
      if (!line.contains(fileName)) continue;
      final match = RegExp(r'\b[a-fA-F0-9]{64}\b').firstMatch(line);
      if (match != null) return match.group(0)!.toLowerCase();
    }
    final match = RegExp(r'\b[a-fA-F0-9]{64}\b').firstMatch(body);
    return match?.group(0)?.toLowerCase() ?? '';
  }
}

class ParsedVersion {
  final int major;
  final int minor;
  final int patch;
  final bool beta;
  const ParsedVersion(this.major, this.minor, this.patch, this.beta);
}

ParsedVersion parseAppVersion(String value) {
  final beta = value.toLowerCase().contains('beta');
  final nums = RegExp(r'\d+').allMatches(value).map((match) => int.parse(match.group(0)!)).toList();
  return ParsedVersion(
    nums.isNotEmpty ? nums[0] : 0,
    nums.length > 1 ? nums[1] : 0,
    nums.length > 2 ? nums[2] : 0,
    beta,
  );
}

/// Compare major.minor.patch first. When those match, a final release is newer than a beta.
bool isNewerVersion(String candidate, String current) {
  final a = parseAppVersion(candidate);
  final b = parseAppVersion(current);
  if (a.major != b.major) return a.major > b.major;
  if (a.minor != b.minor) return a.minor > b.minor;
  if (a.patch != b.patch) return a.patch > b.patch;
  if (a.beta != b.beta) return !a.beta && b.beta;
  return false;
}
