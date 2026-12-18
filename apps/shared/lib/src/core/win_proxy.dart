import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

typedef _RegOpenKeyExN = Int32 Function(
    IntPtr hKey, Pointer<Utf16> subKey, Uint32 options, Uint32 sam, Pointer<IntPtr> result);
typedef _RegOpenKeyExD = int Function(
    int hKey, Pointer<Utf16> subKey, int options, int sam, Pointer<IntPtr> result);

typedef _RegSetValueExN = Int32 Function(IntPtr hKey, Pointer<Utf16> name, Uint32 reserved,
    Uint32 type, Pointer<Uint8> data, Uint32 cbData);
typedef _RegSetValueExD = int Function(
    int hKey, Pointer<Utf16> name, int reserved, int type, Pointer<Uint8> data, int cbData);

typedef _RegQueryValueExN = Int32 Function(IntPtr hKey, Pointer<Utf16> name,
    Pointer<Uint32> reserved, Pointer<Uint32> type, Pointer<Uint8> data, Pointer<Uint32> cbData);
typedef _RegQueryValueExD = int Function(int hKey, Pointer<Utf16> name,
    Pointer<Uint32> reserved, Pointer<Uint32> type, Pointer<Uint8> data, Pointer<Uint32> cbData);

typedef _RegDeleteValueN = Int32 Function(IntPtr hKey, Pointer<Utf16> name);
typedef _RegDeleteValueD = int Function(int hKey, Pointer<Utf16> name);

typedef _RegCloseKeyN = Int32 Function(IntPtr hKey);
typedef _RegCloseKeyD = int Function(int hKey);

typedef _InternetSetOptionN = Int32 Function(
    IntPtr h, Uint32 option, Pointer<Void> buffer, Uint32 length);
typedef _InternetSetOptionD = int Function(int h, int option, Pointer<Void> buffer, int length);

/// Sets and restores the per-user WinINet proxy (what Edge, Chrome and most Windows apps follow).
/// The previous values are kept in %APPDATA%\OryvexCore\proxy-backup.json, so a crash while
/// connected is undone the next time the app opens.
class WinProxy {
  WinProxy._();

  // HKEY_CURRENT_USER is ((HKEY)(ULONG_PTR)((LONG)0x80000001)): sign-extended on 64-bit.
  static const _hkcu = -2147483647;
  static const _keyPath = r'Software\Microsoft\Windows\CurrentVersion\Internet Settings';
  static const _keyQuery = 0x0001;
  static const _keySet = 0x0002;
  static const _regSz = 1;
  static const _regDword = 4;
  static const _optionSettingsChanged = 39;
  static const _optionRefresh = 37;

  static String get _backupPath {
    final base = Platform.environment['APPDATA'] ?? '.';
    return '$base\\OryvexCore\\proxy-backup.json';
  }

  static bool get hasBackup => File(_backupPath).existsSync();

  static DynamicLibrary? _advapi;
  static DynamicLibrary? _wininet;

  static DynamicLibrary get _adv => _advapi ??= DynamicLibrary.open('advapi32.dll');
  static DynamicLibrary get _inet => _wininet ??= DynamicLibrary.open('wininet.dll');

  static int? _open(int sam) {
    final fn = _adv.lookupFunction<_RegOpenKeyExN, _RegOpenKeyExD>('RegOpenKeyExW');
    final out = calloc<IntPtr>();
    final path = _keyPath.toNativeUtf16();
    try {
      final rc = fn(_hkcu, path, 0, sam, out);
      return rc == 0 ? out.value : null;
    } finally {
      calloc.free(out);
      calloc.free(path);
    }
  }

  static void _close(int key) =>
      _adv.lookupFunction<_RegCloseKeyN, _RegCloseKeyD>('RegCloseKey')(key);

  static Object? _query(int key, String name) {
    final fn = _adv.lookupFunction<_RegQueryValueExN, _RegQueryValueExD>('RegQueryValueExW');
    final n = name.toNativeUtf16();
    final type = calloc<Uint32>();
    final size = calloc<Uint32>()..value = 4096;
    final data = calloc<Uint8>(4096);
    try {
      final rc = fn(key, n, nullptr, type, data, size);
      if (rc == 2) return null; // ERROR_FILE_NOT_FOUND is the only valid "unset" case.
      if (rc != 0) throw StateError('Could not read Windows proxy value $name (error $rc).');
      if (type.value == _regDword) return data.cast<Uint32>().value;
      if (type.value == _regSz || type.value == 2) {
        return data.cast<Utf16>().toDartString();
      }
      throw StateError('Windows proxy value $name has an unsupported registry type.');
    } finally {
      calloc.free(n);
      calloc.free(type);
      calloc.free(size);
      calloc.free(data);
    }
  }

  static bool _setDword(int key, String name, int value) {
    final fn = _adv.lookupFunction<_RegSetValueExN, _RegSetValueExD>('RegSetValueExW');
    final n = name.toNativeUtf16();
    final data = calloc<Uint32>()..value = value;
    try {
      return fn(key, n, 0, _regDword, data.cast<Uint8>(), 4) == 0;
    } finally {
      calloc.free(n);
      calloc.free(data);
    }
  }

  static bool _setString(int key, String name, String value) {
    final fn = _adv.lookupFunction<_RegSetValueExN, _RegSetValueExD>('RegSetValueExW');
    final n = name.toNativeUtf16();
    final data = value.toNativeUtf16();
    try {
      return fn(key, n, 0, _regSz, data.cast<Uint8>(), (value.length + 1) * 2) == 0;
    } finally {
      calloc.free(n);
      calloc.free(data);
    }
  }

  static bool _delete(int key, String name) {
    final fn = _adv.lookupFunction<_RegDeleteValueN, _RegDeleteValueD>('RegDeleteValueW');
    final n = name.toNativeUtf16();
    try {
      final rc = fn(key, n);
      return rc == 0 || rc == 2; // Missing is already the requested state.
    } finally {
      calloc.free(n);
    }
  }

  static void _broadcast() {
    try {
      final fn =
          _inet.lookupFunction<_InternetSetOptionN, _InternetSetOptionD>('InternetSetOptionW');
      fn(0, _optionSettingsChanged, nullptr, 0);
      fn(0, _optionRefresh, nullptr, 0);
    } catch (_) {}
  }

  /// Points the system proxy at [hostPort] (the core's HTTP proxy). Returns false on failure.
  static bool enable(String hostPort, {List<String> extraOverrides = const <String>[]}) {
    if (!Platform.isWindows) return false;
    try {
      final backupFile = File(_backupPath);
      // A previous run may have died while the proxy was enabled. Never overwrite its recovery
      // record with the Oryvex proxy; recover the original first or leave this run's proxy off.
      if (backupFile.existsSync() && !restore()) return false;

      final key = _open(_keyQuery | _keySet);
      if (key == null) return false;
      var ok = false;
      try {
        final enabled = _query(key, 'ProxyEnable');
        final server = _query(key, 'ProxyServer');
        final override = _query(key, 'ProxyOverride');
        if (enabled != null && enabled is! int) {
          throw StateError('Windows ProxyEnable is not a DWORD.');
        }
        if (server != null && server is! String) {
          throw StateError('Windows ProxyServer is not a string.');
        }
        if (override != null && override is! String) {
          throw StateError('Windows ProxyOverride is not a string.');
        }

        backupFile.parent.createSync(recursive: true);
        final pendingBackup = File('${backupFile.path}.tmp');
        final backupData = jsonEncode({
          'ProxyEnable': enabled,
          'ProxyServer': server,
          'ProxyOverride': override,
        });
        final backupHandle = pendingBackup.openSync(mode: FileMode.write);
        try {
          backupHandle.writeStringSync(backupData);
          backupHandle.flushSync();
        } finally {
          backupHandle.closeSync();
        }
        pendingBackup.renameSync(backupFile.path);
        const baseOverride =
            'localhost;127.*;10.*;172.16.*;172.17.*;172.18.*;172.19.*;172.20.*;172.21.*;172.22.*;172.23.*;172.24.*;172.25.*;172.26.*;172.27.*;172.28.*;172.29.*;172.30.*;172.31.*;192.168.*';
        final cleanedExtra = extraOverrides.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
        final fullOverride = cleanedExtra.isEmpty
            ? '$baseOverride;<local>'
            : '$baseOverride;${cleanedExtra.join(';')};<local>';
        ok = _setString(key, 'ProxyServer', hostPort) &&
            _setString(key, 'ProxyOverride', fullOverride) &&
            _setDword(key, 'ProxyEnable', 1);
        _broadcast();
      } finally {
        _close(key);
      }
      if (!ok) {
        restore();
        return false;
      }
      return true;
    } catch (_) {
      restore();
      return false;
    }
  }

  /// Puts back whatever was there before [enable]. Safe to call any number of times.
  /// The recovery record is kept until the registry matches the saved state exactly.

  /// Extracts the loopback port if [server] points to 127.0.0.1:<port> or localhost:<port>
  /// (handles both `127.0.0.1:10809` and `http=127.0.0.1:10809;https=127.0.0.1:10809`).
  static int? _extractLoopbackPort(Object? server) {
    if (server is! String) return null;
    final raw = server.trim();
    if (raw.isEmpty) return null;
    for (final part in raw.split(';')) {
      final seg = part.contains('=') ? part.substring(part.indexOf('=') + 1).trim() : part.trim();
      final low = seg.toLowerCase();
      if (low.startsWith('127.0.0.1:') || low.startsWith('localhost:')) {
        final portStr = seg.substring(seg.lastIndexOf(':') + 1).trim();
        final port = int.tryParse(portStr);
        if (port != null && port > 0 && port <= 65535) return port;
      }
    }
    return null;
  }

  /// Detects and clears a stale/dead Windows loopback System Proxy left behind when
  /// another VPN/proxy app (such as v2rayN / Clash) closed or crashed without disabling
  /// ProxyEnable. Returns true if a dead loopback proxy was cleared.
  static Future<bool> clearDeadLocalProxy() async {
    if (!Platform.isWindows) return false;
    int? port;
    bool hasEnable = false;
    final key = _open(_keyQuery);
    if (key == null) return false;
    try {
      final curEnable = _query(key, 'ProxyEnable');
      final curServer = _query(key, 'ProxyServer');
      hasEnable = curEnable == 1;
      if (!hasEnable) return false;
      port = _extractLoopbackPort(curServer);
      if (port == null) return false;
    } catch (_) {
      return false;
    } finally {
      _close(key);
    }

    // Probe loopback port quickly; if something is actively listening, do NOT touch it.
    try {
      final sock = await Socket.connect(
        InternetAddress.loopbackIPv4,
        port,
        timeout: const Duration(milliseconds: 250),
      );
      sock.destroy();
      return false;
    } catch (_) {
      // Port is dead/unreachable — clear the zombie Windows system proxy immediately.
      return _disableIfLocalProxy();
    }
  }

  static bool _isLocalOryvexProxy(Object? server) {
    if (server is! String) return false;
    final s = server.trim().toLowerCase();
    return s.contains('127.0.0.1:') || s.contains('localhost:');
  }

  /// Force-disables Windows system proxy if it is still pointing at our local loopback proxy.
  static bool _disableIfLocalProxy() {
    final key = _open(_keyQuery | _keySet);
    if (key == null) return false;
    try {
      final curEnable = _query(key, 'ProxyEnable');
      final curServer = _query(key, 'ProxyServer');
      if (curEnable == 1 && (_isLocalOryvexProxy(curServer) || curServer == null)) {
        final ok1 = _setDword(key, 'ProxyEnable', 0);
        final ok2 = _delete(key, 'ProxyServer');
        _delete(key, 'ProxyOverride');
        _broadcast();
        return ok1 && ok2;
      }
      return true;
    } catch (_) {
      return false;
    } finally {
      _close(key);
    }
  }

  /// Puts back whatever was there before [enable]. Safe to call any number of times.
  /// If backup is missing or was accidentally captured while pointing at 127.0.0.1,
  /// force-disables ProxyEnable so disconnecting NEVER leaves Windows proxy stuck ON.
  static bool restore() {
    if (!Platform.isWindows) return true;
    final backupFile = File(_backupPath);
    if (!backupFile.existsSync()) {
      return _disableIfLocalProxy();
    }
    try {
      final saved = jsonDecode(backupFile.readAsStringSync()) as Map<String, dynamic>;
      final rawEnable = saved['ProxyEnable'];
      final server = saved['ProxyServer'];
      final override = saved['ProxyOverride'];

      // Guard: if backup itself captured our own 127.0.0.1 loopback proxy, force proxy OFF!
      final savedWasLocal = _isLocalOryvexProxy(server);
      final enable = savedWasLocal ? 0 : (rawEnable is int ? rawEnable : 0);
      final enablePresent = savedWasLocal || rawEnable is int;
      final restoreServer = savedWasLocal ? null : (server is String ? server : null);
      final restoreOverride = savedWasLocal ? null : (override is String ? override : null);

      final key = _open(_keyQuery | _keySet);
      if (key == null) return false;
      var writesOk = false;
      try {
        final serverOk = restoreServer != null
            ? _setString(key, 'ProxyServer', restoreServer)
            : _delete(key, 'ProxyServer');
        final overrideOk = restoreOverride != null
            ? _setString(key, 'ProxyOverride', restoreOverride)
            : _delete(key, 'ProxyOverride');
        final enableOk = enablePresent
            ? _setDword(key, 'ProxyEnable', enable)
            : _delete(key, 'ProxyEnable');
        writesOk = serverOk && overrideOk && enableOk;
        _broadcast();
      } finally {
        _close(key);
      }

      if (!writesOk) {
        return _disableIfLocalProxy();
      }
      try {
        backupFile.deleteSync();
      } catch (_) {}
      return true;
    } catch (_) {
      return _disableIfLocalProxy();
    }
  }
}
