import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

/// Update-safe, atomic local file database for OryvexVPN on Windows Desktop & Android.
///
/// Mirrors every critical store (`settings`, `xray_configs`, `history`, `fox_relays`)
/// across THREE independent persistent locations on Windows:
///   1. `%APPDATA%\OryvexVPN\db`
///   2. `%LOCALAPPDATA%\OryvexVPN\db`
///   3. `%USERPROFILE%\.oryvexvpn\db` (indestructible across NSIS reinstall/portable updates)
/// and persistent app-files directories on Android, using atomic `.tmp` -> `.bak` -> `.json`
/// writes plus non-empty downgrade protection so updates never wipe user configs or history.
class OryvexDb {
  OryvexDb._();

  static const MethodChannel _coreChannel = MethodChannel('oryvexcore/core');
  static String? _androidFilesDir;
  static Future<String?>? _androidDirFuture;

  /// Explicitly sets the resolved Android `context.filesDir` path (safe for secondary users & Work Profiles).
  static void setAndroidFilesDir(String? dir) {
    final trimmed = dir?.trim() ?? '';
    if (trimmed.isNotEmpty) {
      _androidFilesDir = trimmed;
    }
  }

  static Future<void> _ensureAndroidDir() async {
    if (_isTest || !Platform.isAndroid) return;
    if (_androidFilesDir != null && _androidFilesDir!.isNotEmpty) return;
    _androidDirFuture ??= () async {
      try {
        final dir = await _coreChannel.invokeMethod<String>('configDir');
        final trimmed = dir?.trim() ?? '';
        if (trimmed.isNotEmpty) {
          _androidFilesDir = trimmed;
          return trimmed;
        }
      } catch (_) {}
      return null;
    }();
    await _androidDirFuture;
  }

  static bool get _isTest =>
      Platform.environment.containsKey('FLUTTER_TEST') ||
      Platform.environment.containsKey('UNIT_TEST_ASSETS');

  static List<Directory> _candidateDirs() {
    if (_isTest) return const <Directory>[];
    final dirs = <Directory>[];
    try {
      if (Platform.isWindows) {
        final roaming = Platform.environment['APPDATA'];
        final local = Platform.environment['LOCALAPPDATA'];
        final profile = Platform.environment['USERPROFILE'];
        if (roaming != null && roaming.trim().isNotEmpty) {
          dirs.add(Directory('${roaming.trim()}\\OryvexVPN\\db'));
        }
        if (local != null && local.trim().isNotEmpty) {
          dirs.add(Directory('${local.trim()}\\OryvexVPN\\db'));
        }
        if (profile != null && profile.trim().isNotEmpty) {
          dirs.add(Directory('${profile.trim()}\\.oryvexvpn\\db'));
        }
      } else if (Platform.isAndroid) {
        final base = _androidFilesDir;
        if (base != null && base.isNotEmpty) {
          dirs.add(Directory('$base/oryvex_db'));
        }
      } else {
        final home = Platform.environment['HOME'];
        if (home != null && home.trim().isNotEmpty) {
          dirs.add(Directory('${home.trim()}/.config/oryvexvpn/db'));
          dirs.add(Directory('${home.trim()}/.oryvexvpn/db'));
        }
      }
    } catch (_) {}
    return dirs;
  }

  static String _sep() => Platform.isWindows ? '\\' : '/';

  /// Atomically writes [payload] to all available DB directories with rolling `.bak`.
  static Future<void> writeRaw(String name, String payload) async {
    if (_isTest || payload.isEmpty) return;
    await _ensureAndroidDir();
    final sep = _sep();
    for (final dir in _candidateDirs()) {
      try {
        if (!await dir.exists()) {
          await dir.create(recursive: true);
        }
        final target = File('${dir.path}$sep$name.json');
        final tmp = File('${dir.path}$sep$name.json.tmp');
        final bak = File('${dir.path}$sep$name.json.bak');
        await tmp.writeAsString(payload, flush: true);
        if (await target.exists()) {
          try {
            await target.copy(bak.path);
          } catch (_) {}
        }
        try {
          await tmp.rename(target.path);
        } catch (_) {
          await target.writeAsString(payload, flush: true);
          try {
            if (await tmp.exists()) await tmp.delete();
          } catch (_) {}
        }
      } catch (_) {}
    }
  }

  /// Synchronous write helper for FakeAsync-safe stores (e.g. CloudflareRelayStore).
  static void writeRawSync(String name, String payload) {
    if (_isTest || payload.isEmpty) return;
    final sep = _sep();
    for (final dir in _candidateDirs()) {
      try {
        if (!dir.existsSync()) {
          dir.createSync(recursive: true);
        }
        final target = File('${dir.path}$sep$name.json');
        final tmp = File('${dir.path}$sep$name.json.tmp');
        final bak = File('${dir.path}$sep$name.json.bak');
        tmp.writeAsStringSync(payload, flush: true);
        if (target.existsSync()) {
          try {
            target.copySync(bak.path);
          } catch (_) {}
        }
        try {
          tmp.renameSync(target.path);
        } catch (_) {
          target.writeAsStringSync(payload, flush: true);
          try {
            if (tmp.existsSync()) tmp.deleteSync();
          } catch (_) {}
        }
      } catch (_) {}
    }
  }

  /// Returns all valid raw JSON strings found across primary, `.bak`, and mirror locations.
  static Future<List<String>> readAllCandidates(String name) async {
    if (_isTest) return const <String>[];
    await _ensureAndroidDir();
    final results = <String>[];
    final sep = _sep();
    for (final dir in _candidateDirs()) {
      var gotPrimary = false;
      for (final suffix in const <String>['.json', '.json.bak']) {
        if (suffix == '.json.bak' && gotPrimary) break;
        try {
          final file = File('${dir.path}$sep$name$suffix');
          if (!await file.exists()) continue;
          final raw = await file.readAsString();
          if (raw.trim().isNotEmpty) {
            jsonDecode(raw);
            results.add(raw);
            if (suffix == '.json') gotPrimary = true;
          }
        } catch (_) {}
      }
    }
    return results;
  }

  /// Synchronous read helper returning the first valid JSON string found.
  static String? readFirstSync(String name) {
    if (_isTest) return null;
    final sep = _sep();
    for (final dir in _candidateDirs()) {
      for (final suffix in const <String>['.json', '.json.bak']) {
        try {
          final file = File('${dir.path}$sep$name$suffix');
          if (!file.existsSync()) continue;
          final raw = file.readAsStringSync();
          if (raw.trim().isNotEmpty) {
            jsonDecode(raw);
            return raw;
          }
        } catch (_) {}
      }
    }
    return null;
  }
}
