import 'dart:io';

import 'port_conflict.dart';

/// The ports of [ports] something else is still listening on. Binding and closing at once is
/// the only portable way to ask; an old core that is still shutting down shows up here too.
Future<List<String>> busyPorts(Map<String, int> ports, {required bool shareLan}) async {
  final host = shareLan ? InternetAddress.anyIPv4 : InternetAddress.loopbackIPv4;
  final busy = <String>[];
  for (final e in ports.entries) {
    try {
      final s = await ServerSocket.bind(host, e.value);
      await s.close();
    } on SocketException {
      if (Platform.isWindows && await PortConflictInspector.isWindowsExcludedPort(e.value)) {
        busy.add('${e.key} ${e.value} (excludedportrange)');
      } else {
        busy.add('${e.key} ${e.value}');
      }
    } catch (_) {
      // Anything else (sandboxing, odd stacks) is the core's to report.
    }
  }
  return busy;
}

/// Waits up to [within] for every port to come free. Returns the ones still busy.
Future<List<String>> waitForPorts(Map<String, int> ports,
    {required bool shareLan, Duration within = const Duration(seconds: 4)}) async {
  final until = DateTime.now().add(within);
  var busy = await busyPorts(ports, shareLan: shareLan);
  // If every blocked port is a Windows excludedportrange, waiting will not free it.
  if (busy.isNotEmpty && busy.every((b) => b.contains('excludedportrange'))) {
    return busy;
  }
  while (busy.isNotEmpty && DateTime.now().isBefore(until)) {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    busy = await busyPorts(ports, shareLan: shareLan);
  }
  return busy;
}

/// Asks the OS kernel for a guaranteed-free port outside Windows Hyper-V/WSL excluded ranges.
Future<int?> pickFreePort({required bool shareLan, Set<int> avoid = const <int>{}}) async {
  final host = shareLan ? InternetAddress.anyIPv4 : InternetAddress.loopbackIPv4;
  for (var i = 0; i < 32; i++) {
    try {
      final s = await ServerSocket.bind(host, 0);
      final p = s.port;
      await s.close();
      if (p >= 1024 && !avoid.contains(p)) return p;
    } catch (_) {}
  }
  return null;
}
