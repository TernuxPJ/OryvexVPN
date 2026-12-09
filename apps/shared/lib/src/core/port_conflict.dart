import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Details about a single OS process currently holding a local TCP port.
class PortOccupant {
  const PortOccupant({
    required this.pid,
    required this.processName,
    required this.localAddress,
    required this.port,
    this.executablePath,
    this.commandLine,
    this.isSystemProcess = false,
    this.isOryvexRelated = false,
    this.isCurrentApp = false,
  });

  final int pid;
  final String processName;
  final String localAddress;
  final int port;
  final String? executablePath;
  final String? commandLine;
  final bool isSystemProcess;
  final bool isOryvexRelated;
  final bool isCurrentApp;

  /// True when it is safe to offer terminating this process from the UI.
  bool get canTerminate => pid > 0 && !isSystemProcess && !isCurrentApp;
}

/// Snapshot of what is currently occupying a conflicting local port.
class PortConflictInfo {
  const PortConflictInfo({
    required this.port,
    required this.address,
    required this.rawError,
    required this.occupants,
    this.isWindowsExcludedPort = false,
    this.lookupError,
  });

  final int port;
  final String address;
  final String rawError;
  final List<PortOccupant> occupants;
  final bool isWindowsExcludedPort;
  final String? lookupError;

  bool get hasOccupants => occupants.isNotEmpty;
  bool get hasKillableOccupant => occupants.any((o) => o.canTerminate);
}

/// Outcome of attempting to terminate a conflicting process.
class PortTerminateResult {
  const PortTerminateResult({
    required this.success,
    required this.message,
    this.requiresAdmin = false,
  });

  final bool success;
  final String message;
  final bool requiresAdmin;
}

/// Detects port-in-use errors, identifies the occupying OS process, and can safely close it.
class PortConflictInspector {
  PortConflictInspector._();

  static const Set<String> _protectedSystemProcesses = <String>{
    'system',
    'system idle process',
    'idle',
    'registry',
    'smss.exe',
    'csrss.exe',
    'wininit.exe',
    'services.exe',
    'lsass.exe',
    'winlogon.exe',
    'dwm.exe',
    'svchost.exe',
    'fontdrvhost.exe',
    'memory compression',
    'ntoskrnl.exe',
  };

  static const List<String> _oryvexProcessHints = <String>[
    'oryvex',
    'fox-core',
    'xray',
    'bypass',
    'tor',
  ];

  /// Returns the conflicting TCP port number if [rawMessage] describes a local port conflict,
  /// or `null` if the message is unrelated to a busy port.
  static int? extractBusyPort(String rawMessage, {int fallbackPort = 1819}) {
    final msg = rawMessage.trim();
    if (msg.isEmpty) return null;
    final lower = msg.toLowerCase();

    final isPortConflict = lower.contains('already in use') ||
        lower.contains('already listens there') ||
        lower.contains('address already in use') ||
        lower.contains('os error 10048') ||
        lower.contains('os error 98') ||
        lower.contains('is in use by another app') ||
        (lower.contains('bypass engine stopped before it was ready') &&
            lower.contains('already in use')) ||
        lower.contains('excludedportrange');

    if (!isPortConflict) return null;

    // Match patterns like "127.0.0.1:1819", "[::1]:1819", "0.0.0.0:1819"
    final hostPortMatch = RegExp(
      r'(?:127\.0\.0\.1|0\.0\.0\.0|localhost|\[::1?\]):(\d{1,5})',
      caseSensitive: false,
    ).firstMatch(msg);
    if (hostPortMatch != null) {
      final p = int.tryParse(hostPortMatch.group(1)!);
      if (p != null && p >= 1 && p <= 65535) return p;
    }

    // Match patterns like "SOCKS5 1819 is already in use", "HTTP 1820 is already in use",
    // "Port 1819 is in use", "reserved port 1819"
    final namedPortMatch = RegExp(
      r'(?:socks5|http|tor|port)\s+(\d{1,5})\b',
      caseSensitive: false,
    ).firstMatch(msg);
    if (namedPortMatch != null) {
      final p = int.tryParse(namedPortMatch.group(1)!);
      if (p != null && p >= 1 && p <= 65535) return p;
    }

    // Match "cannot use <addr>:<port>"
    final cannotUseMatch = RegExp(r'cannot use \S*?:(\d{1,5})', caseSensitive: false).firstMatch(msg);
    if (cannotUseMatch != null) {
      final p = int.tryParse(cannotUseMatch.group(1)!);
      if (p != null && p >= 1 && p <= 65535) return p;
    }

    return fallbackPort;
  }

  /// Inspects the OS networking table to identify which process is currently listening on [port].
  static Future<PortConflictInfo> inspect({
    required int port,
    String? address,
    required String rawError,
  }) async {
    final addr = (address != null && address.trim().isNotEmpty) ? address.trim() : '127.0.0.1:$port';

    if (Platform.isWindows) {
      return _inspectWindows(port: port, address: addr, rawError: rawError);
    }
    if (Platform.isLinux || Platform.isMacOS) {
      return _inspectPosix(port: port, address: addr, rawError: rawError);
    }

    return PortConflictInfo(
      port: port,
      address: addr,
      rawError: rawError,
      occupants: const <PortOccupant>[],
    );
  }

  static Future<PortConflictInfo> _inspectWindows({
    required int port,
    required String address,
    required String rawError,
  }) async {
    try {
      final netstat = await Process.run(
        'netstat',
        const <String>['-ano'],
        runInShell: false,
      ).timeout(const Duration(seconds: 5));

      final pidToAddr = <int, String>{};
      final out = netstat.stdout?.toString() ?? '';
      for (final rawLine in out.split(RegExp(r'\r?\n'))) {
        final line = rawLine.trim();
        final upper = line.toUpperCase();
        final isTcp = upper.startsWith('TCP');
        final isUdp = upper.startsWith('UDP');
        if (!isTcp && !isUdp) continue;
        final parts = line.split(RegExp(r'\s+'));
        if (isTcp) {
          if (parts.length < 5) continue;
          final localAddr = parts[1];
          final state = parts[3].toUpperCase();
          final pidVal = int.tryParse(parts[4]);
          if (pidVal == null) continue;
          if (state != 'LISTENING' && state != 'BOUND') continue;
          final parsedPort = _extractPortFromEndpoint(localAddr);
          if (parsedPort == port) {
            pidToAddr.putIfAbsent(pidVal, () => localAddr);
          }
        } else {
          if (parts.length < 4) continue;
          final localAddr = parts[1];
          final pidVal = int.tryParse(parts[3]);
          if (pidVal == null) continue;
          final parsedPort = _extractPortFromEndpoint(localAddr);
          if (parsedPort == port) {
            pidToAddr.putIfAbsent(pidVal, () => localAddr);
          }
        }
      }

      if (pidToAddr.isEmpty) {
        final excluded = await isWindowsExcludedPort(port);
        return PortConflictInfo(
          port: port,
          address: address,
          rawError: rawError,
          occupants: const <PortOccupant>[],
          isWindowsExcludedPort: excluded,
        );
      }

      final details = await _queryWindowsProcessDetails(pidToAddr.keys.toList());
      final occupants = <PortOccupant>[];
      for (final entry in pidToAddr.entries) {
        final procPid = entry.key;
        final localAddr = entry.value;
        final meta = details[procPid];
        final name = (meta?.name != null && meta!.name.isNotEmpty)
            ? meta.name
            : (procPid == 0
                ? 'System Idle Process'
                : (procPid == 4 ? 'System' : 'Process #$procPid'));
        final lowerName = name.toLowerCase();
        final isSys = procPid <= 4 || _protectedSystemProcesses.contains(lowerName);
        final isSelf = procPid == pid;
        final isOryvex = !isSys &&
            !isSelf &&
            (_oryvexProcessHints.any((h) => lowerName.contains(h)) ||
                (meta?.executablePath?.toLowerCase().contains('oryvex') ?? false));

        occupants.add(PortOccupant(
          pid: procPid,
          processName: name,
          localAddress: localAddr,
          port: port,
          executablePath: meta?.executablePath,
          commandLine: meta?.commandLine,
          isSystemProcess: isSys,
          isOryvexRelated: isOryvex,
          isCurrentApp: isSelf,
        ));
      }

      return PortConflictInfo(
        port: port,
        address: address,
        rawError: rawError,
        occupants: occupants,
      );
    } catch (e) {
      return PortConflictInfo(
        port: port,
        address: address,
        rawError: rawError,
        occupants: const <PortOccupant>[],
        lookupError: 'Could not inspect port $port: $e',
      );
    }
  }

  static Future<Map<int, _WinProcMeta>> _queryWindowsProcessDetails(List<int> pids) async {
    final result = <int, _WinProcMeta>{};
    if (pids.isEmpty) return result;

    // 1) Try PowerShell CIM for full Name + ExecutablePath + CommandLine in one fast call.
    try {
      final filter = pids.map((id) => 'ProcessId=$id').join(' OR ');
      final psScript =
          "\$ErrorActionPreference='SilentlyContinue'; "
          "Get-CimInstance Win32_Process -Filter \"$filter\" | "
          "Select-Object ProcessId,Name,ExecutablePath,CommandLine | "
          "ConvertTo-Json -Compress";
      final res = await Process.run(
        'powershell.exe',
        <String>[
          '-NoProfile',
          '-NonInteractive',
          '-WindowStyle',
          'Hidden',
          '-Command',
          psScript,
        ],
        runInShell: false,
      ).timeout(const Duration(seconds: 5));

      final raw = (res.stdout?.toString() ?? '').trim();
      if (res.exitCode == 0 && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        final items = decoded is List ? decoded : <dynamic>[decoded];
        for (final item in items) {
          if (item is! Map) continue;
          final rawPid = item['ProcessId'];
          final id = rawPid is int ? rawPid : int.tryParse('$rawPid');
          if (id == null) continue;
          final name = (item['Name'] ?? '').toString().trim();
          final exe = (item['ExecutablePath'] ?? '').toString().trim();
          final cmd = (item['CommandLine'] ?? '').toString().trim();
          result[id] = _WinProcMeta(
            name: name,
            executablePath: exe.isEmpty ? null : exe,
            commandLine: cmd.isEmpty ? null : cmd,
          );
        }
      }
    } catch (_) {
      // Fall through to tasklist fallback for any missing PIDs.
    }

    // 2) Fallback via tasklist for any PID still unresolved.
    for (final id in pids) {
      if (result.containsKey(id)) continue;
      if (id == 0) {
        result[id] = const _WinProcMeta(name: 'System Idle Process');
        continue;
      }
      if (id == 4) {
        result[id] = const _WinProcMeta(name: 'System');
        continue;
      }
      try {
        final res = await Process.run(
          'tasklist',
          <String>['/FI', 'PID eq $id', '/FO', 'CSV', '/NH'],
          runInShell: false,
        ).timeout(const Duration(seconds: 3));
        final line = (res.stdout?.toString() ?? '').trim();
        if (line.startsWith('"')) {
          final firstEnd = line.indexOf('"', 1);
          if (firstEnd > 1) {
            final name = line.substring(1, firstEnd).trim();
            if (name.isNotEmpty) {
              result[id] = _WinProcMeta(name: name);
            }
          }
        }
      } catch (_) {}
    }

    return result;
  }

  static Future<bool> isWindowsExcludedPort(int port) async {
    try {
      final res = await Process.run(
        'netsh',
        const <String>['interface', 'ipv4', 'show', 'excludedportrange', 'protocol=tcp'],
        runInShell: false,
      ).timeout(const Duration(seconds: 4));
      final out = res.stdout?.toString() ?? '';
      final rangeRe = RegExp(r'^\s*(\d{1,5})\s+(\d{1,5})\b');
      for (final line in out.split(RegExp(r'\r?\n'))) {
        final m = rangeRe.firstMatch(line);
        if (m == null) continue;
        final start = int.tryParse(m.group(1)!);
        final end = int.tryParse(m.group(2)!);
        if (start != null && end != null && port >= start && port <= end) {
          return true;
        }
      }
    } catch (_) {}
    return false;
  }

  static Future<PortConflictInfo> _inspectPosix({
    required int port,
    required String address,
    required String rawError,
  }) async {
    final occupants = <PortOccupant>[];
    try {
      final res = await Process.run(
        'lsof',
        <String>['-nP', '-iTCP:$port', '-sTCP:LISTEN', '-F', 'pc'],
        runInShell: false,
      ).timeout(const Duration(seconds: 4));
      if (res.exitCode == 0) {
        int? currentPid;
        final seen = <int>{};
        for (final raw in (res.stdout?.toString() ?? '').split('\n')) {
          final line = raw.trim();
          if (line.startsWith('p')) {
            currentPid = int.tryParse(line.substring(1));
          } else if (line.startsWith('c') && currentPid != null && seen.add(currentPid)) {
            final name = line.substring(1).trim();
            final lower = name.toLowerCase();
            final isSelf = currentPid == pid;
            occupants.add(PortOccupant(
              pid: currentPid,
              processName: name.isEmpty ? 'Process #$currentPid' : name,
              localAddress: address,
              port: port,
              isSystemProcess: currentPid <= 1,
              isOryvexRelated: !isSelf && _oryvexProcessHints.any((h) => lower.contains(h)),
              isCurrentApp: isSelf,
            ));
          }
        }
      }
    } catch (_) {}

    return PortConflictInfo(
      port: port,
      address: address,
      rawError: rawError,
      occupants: occupants,
    );
  }

  static int? _extractPortFromEndpoint(String endpoint) {
    final lastColon = endpoint.lastIndexOf(':');
    if (lastColon < 0 || lastColon + 1 >= endpoint.length) return null;
    return int.tryParse(endpoint.substring(lastColon + 1));
  }

  /// Terminates [occupant] and waits briefly for its TCP port to be released.
  static Future<PortTerminateResult> terminateOccupant(PortOccupant occupant) async {
    if (occupant.isCurrentApp) {
      return const PortTerminateResult(
        success: false,
        message: 'This port is held by the active OryvexVPN window itself.',
      );
    }
    if (occupant.isSystemProcess) {
      return PortTerminateResult(
        success: false,
        message: '${occupant.processName} is a protected Windows system process and cannot be closed safely. Switch to a free port instead.',
      );
    }

    try {
      if (Platform.isWindows) {
        final res = await Process.run(
          'taskkill',
          <String>['/PID', '${occupant.pid}', '/T', '/F'],
          runInShell: false,
        ).timeout(const Duration(seconds: 5));

        final combined = '${res.stdout ?? ''} ${res.stderr ?? ''}'.toLowerCase();
        if (res.exitCode != 0 && !combined.contains('not found')) {
          final denied = combined.contains('access is denied') || combined.contains('elevation');
          return PortTerminateResult(
            success: false,
            requiresAdmin: denied,
            message: denied
                ? 'Access denied while closing ${occupant.processName} (PID ${occupant.pid}). Run OryvexVPN as Administrator or close it in Task Manager.'
                : 'Could not close ${occupant.processName} (PID ${occupant.pid}).',
          );
        }
      } else {
        Process.killPid(occupant.pid, ProcessSignal.sigterm);
        await Future<void>.delayed(const Duration(milliseconds: 300));
        if (!await isPortFree(occupant.port)) {
          Process.killPid(occupant.pid, ProcessSignal.sigkill);
        }
      }

      // Wait up to 2.5 seconds for the OS to release the TCP socket.
      final deadline = DateTime.now().add(const Duration(milliseconds: 2500));
      while (DateTime.now().isBefore(deadline)) {
        if (await isPortFree(occupant.port)) {
          return PortTerminateResult(
            success: true,
            message: 'Closed ${occupant.processName} (PID ${occupant.pid}) and freed port ${occupant.port}.',
          );
        }
        await Future<void>.delayed(const Duration(milliseconds: 180));
      }

      return PortTerminateResult(
        success: false,
        message: 'Sent close signal to ${occupant.processName} (PID ${occupant.pid}), but port ${occupant.port} is still busy. Try refreshing or switching ports.',
      );
    } catch (e) {
      return PortTerminateResult(
        success: false,
        message: 'Failed to close ${occupant.processName}: $e',
      );
    }
  }

  /// Checks whether [port] can currently be bound on 127.0.0.1.
  static Future<bool> isPortFree(int port, {bool shareLan = false}) async {
    try {
      final host = shareLan ? InternetAddress.anyIPv4 : InternetAddress.loopbackIPv4;
      final s = await ServerSocket.bind(host, port);
      await s.close();
      return true;
    } on SocketException {
      return false;
    } catch (_) {
      return false;
    }
  }

  static const List<String> _staleEngineWindowsImages = <String>[
    'oryvexcore.exe',
    'oryvex-bypass.exe',
    'fox-core.exe',
    'xray.exe',
    'tor.exe',
    'obfs4proxy.exe',
    'snowflake-client.exe',
    'lyrebird.exe',
    'byedpi.exe',
    'spoofdpi.exe',
  ];

  static const List<String> _staleEnginePosixNames = <String>[
    'oryvexcore',
    'oryvex-bypass',
    'fox-core',
    'xray',
    'obfs4proxy',
    'snowflake-client',
    'lyrebird',
    'byedpi',
    'spoofdpi',
  ];

  /// Force-terminates any killable process currently occupying [port] as well as any
  /// leftover Oryvex / VPN engine processes so port switching or retrying always starts clean.
  static Future<int> killAllConflicts({
    required int port,
    List<PortOccupant> occupants = const <PortOccupant>[],
  }) async {
    var killed = 0;
    final killedPids = <int>{};

    // 1) Collect known occupants + a fresh inspection on [port]
    final allOccupants = <PortOccupant>[...occupants];
    try {
      final fresh = await inspect(port: port, rawError: '');
      for (final o in fresh.occupants) {
        if (!allOccupants.any((e) => e.pid == o.pid)) {
          allOccupants.add(o);
        }
      }
    } catch (_) {}

    for (final occ in allOccupants) {
      if (!occ.canTerminate || !killedPids.add(occ.pid)) continue;
      try {
        if (Platform.isWindows) {
          await Process.run(
            'taskkill',
            <String>['/PID', '${occ.pid}', '/T', '/F'],
            runInShell: false,
          ).timeout(const Duration(seconds: 3));
          killed++;
        } else {
          Process.killPid(occ.pid, ProcessSignal.sigkill);
          killed++;
        }
      } catch (_) {}
    }

    // 2) Reclaim any lingering background engine processes (never touching OryvexVPN itself)
    if (Platform.isWindows) {
      for (final img in _staleEngineWindowsImages) {
        try {
          final res = await Process.run(
            'taskkill',
            <String>['/IM', img, '/F', '/T'],
            runInShell: false,
          ).timeout(const Duration(seconds: 2));
          if (res.exitCode == 0) killed++;
        } catch (_) {}
      }
    } else if (Platform.isLinux || Platform.isMacOS) {
      for (final name in _staleEnginePosixNames) {
        try {
          final res = await Process.run(
            'pkill',
            <String>['-9', '-x', name],
            runInShell: false,
          ).timeout(const Duration(seconds: 2));
          if (res.exitCode == 0) killed++;
        } catch (_) {}
      }
    }

    await Future<void>.delayed(const Duration(milliseconds: 280));
    return killed;
  }

  /// Finds the next available local TCP port near [startingFrom], skipping [avoid].
  static Future<int?> findAvailablePort({
    required int startingFrom,
    Set<int> avoid = const <int>{},
    bool shareLan = false,
  }) async {
    final start = startingFrom.clamp(1025, 65000);
    for (var offset = 1; offset <= 120; offset++) {
      final candidate = start + offset;
      if (candidate > 65535 || avoid.contains(candidate)) continue;
      if (await isPortFree(candidate, shareLan: shareLan)) {
        return candidate;
      }
    }
    return null;
  }
}

class _WinProcMeta {
  const _WinProcMeta({
    required this.name,
    this.executablePath,
    this.commandLine,
  });

  final String name;
  final String? executablePath;
  final String? commandLine;
}
