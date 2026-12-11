import 'dart:convert';
import 'dart:io';

/// Persists original Windows network adapter DNS settings to `%APPDATA%\OryvexCore\dns-backup.json`
/// before Direct/DNS mode modifies them, so a crash or forced kill restores them on the next launch.
class WinDnsBackup {
  WinDnsBackup._();

  static String get _backupPath {
    final base = Platform.environment['APPDATA'] ?? Platform.environment['USERPROFILE'] ?? '.';
    return '$base\\OryvexCore\\dns-backup.json';
  }

  static bool get hasBackup => Platform.isWindows && File(_backupPath).existsSync();

  /// Atomically writes [adapters] (`interfaceAlias -> original IPv4 server list`) to disk.
  /// Never overwrites an existing un-restored backup so a double-crash cannot lose original DNS.
  static Future<void> save(Map<String, List<String>> adapters) async {
    if (!Platform.isWindows || adapters.isEmpty) return;
    try {
      final file = File(_backupPath);
      if (await file.exists()) return;
      await file.parent.create(recursive: true);
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(jsonEncode(adapters), flush: true);
      await tmp.rename(file.path);
    } catch (_) {}
  }

  /// Reads the saved adapter map from disk, or returns an empty map if absent/unreadable.
  static Map<String, List<String>> load() {
    if (!Platform.isWindows) return <String, List<String>>{};
    try {
      final file = File(_backupPath);
      if (!file.existsSync()) return <String, List<String>>{};
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is! Map) return <String, List<String>>{};
      final out = <String, List<String>>{};
      for (final entry in decoded.entries) {
        final key = entry.key.toString().trim();
        if (key.isEmpty) continue;
        final val = entry.value;
        final list = val is List
            ? val.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList()
            : <String>[];
        out[key] = list;
      }
      return out;
    } catch (_) {
      return <String, List<String>>{};
    }
  }

  /// Restores every adapter recorded in [adapters] (or loaded from disk if omitted),
  /// deleting the backup file only once restoration completes without failure.
  static Future<bool> restore({Map<String, List<String>>? adapters}) async {
    if (!Platform.isWindows) return true;
    final map = (adapters != null && adapters.isNotEmpty) ? adapters : load();
    if (map.isEmpty) {
      clear();
      return true;
    }

    var allOk = true;
    for (final entry in map.entries) {
      final escaped = entry.key.replaceAll("'", "''");
      try {
        final ProcessResult res;
        if (entry.value.isEmpty) {
          res = await Process.run(
            'powershell',
            <String>[
              '-NoProfile',
              '-NonInteractive',
              '-WindowStyle',
              'Hidden',
              '-Command',
              "Set-DnsClientServerAddress -InterfaceAlias '$escaped' -ResetServerAddresses",
            ],
            runInShell: false,
          ).timeout(const Duration(seconds: 4));
        } else {
          final restoreArg = entry.value.map((ip) => "'$ip'").join(',');
          res = await Process.run(
            'powershell',
            <String>[
              '-NoProfile',
              '-NonInteractive',
              '-WindowStyle',
              'Hidden',
              '-Command',
              "Set-DnsClientServerAddress -InterfaceAlias '$escaped' -ServerAddresses @($restoreArg)",
            ],
            runInShell: false,
          ).timeout(const Duration(seconds: 4));
        }
        if (res.exitCode != 0) allOk = false;
      } catch (_) {
        allOk = false;
      }
    }

    if (allOk) {
      clear();
    }
    return allOk;
  }

  static void clear() {
    try {
      final file = File(_backupPath);
      if (file.existsSync()) file.deleteSync();
    } catch (_) {}
  }
}
