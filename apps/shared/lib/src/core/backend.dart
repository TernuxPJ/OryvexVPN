import 'settings.dart';

/// Something the running core (or its host) reports. [run] names the session it belongs to, so
/// late events from a session that was already stopped can be told apart and dropped.
sealed class BackendEvent {
  const BackendEvent(this.run);
  final int run;
}

class StartEvent extends BackendEvent {
  const StartEvent(super.run);
}

class LineEvent extends BackendEvent {
  const LineEvent(super.run, this.line);
  final String line;
}

class StoppingEvent extends BackendEvent {
  const StoppingEvent([super.run = 0]);
}

class ExitEvent extends BackendEvent {
  const ExitEvent(super.run, this.code, {this.userStopped = false});
  final int? code;
  final bool userStopped;
}

class VpnEvent extends BackendEvent {
  const VpnEvent(super.run, this.up, [this.error]);
  final bool up;
  final String? error;
}

class BackendStatus {
  const BackendStatus({
    required this.running,
    this.run = 0,
    this.lines = const [],
    this.vpnUp = false,
  });
  final bool running;
  final int run;
  final List<String> lines;
  final bool vpnUp;
}


/// Cross-platform snapshot of runtime permissions and privileges (Play-Protect & Anti-AV safe).
class AppPermissionsStatus {
  const AppPermissionsStatus({
    this.platform = 'unknown',
    this.vpnGranted = false,
    this.notificationsGranted = false,
    this.batteryUnrestricted = false,
    this.elevatedOrRoot = false,
    this.sniSpoofNativeReady = false,
    this.detail = '',
  });

  final String platform;
  final bool vpnGranted;
  final bool notificationsGranted;
  final bool batteryUnrestricted;
  final bool elevatedOrRoot;
  final bool sniSpoofNativeReady;
  final String detail;
}

class BackendException implements Exception {
  BackendException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Where the core runs: a child process on desktop, a foreground VpnService on Android.
abstract class CoreBackend {
  Stream<BackendEvent> get events;

  bool get isAndroid;
  bool get supportsVpn;
  bool get supportsSystemProxy;
  bool get supportsWinTun => false;
  String get platformLabel;

  Future<BackendStatus> status();

  /// Starts session [run]. Returns once the core process has been launched (not connected).
  Future<void> start(CoreSettings settings, int run);

  /// Stops whatever runs. Completes once the core is confirmed gone, or after a hard timeout.
  Future<void> stop();

  /// Talks to the local Fox service. Its token never leaves the host backend.
  Future<Map<String, dynamic>> foxRequest(String method, String path, [Map<String, dynamic>? body]);

  /// Shows a native OS notification (Android: Updates & Notices; Desktop: no-op).
  Future<void> showNotification({required int id, required String title, required String body, String? url}) async {}

  /// Lists installed apps on Android for Veylo Per-App Firewall (empty on Desktop).
  Future<List<Map<Object?, Object?>>> listInstalledApps() async => const <Map<Object?, Object?>>[];

  /// Clears cached WARP / MASQUE / Gool identity files so a fresh WARP key
  /// is automatically provisioned on the next connection.
  Future<int> resetWarpIdentity() async => 0;

  /// Returns live OS permission & elevation status without triggering risky manifest flags.
  Future<AppPermissionsStatus> checkPermissions() async => const AppPermissionsStatus();

  /// Requests OS VPN permission (Android VpnService consent dialog; always true on desktop).
  Future<bool> requestVpnPermission() async => false;

  /// Requests OS notification permission (Android 13+ POST_NOTIFICATIONS or system settings).
  Future<bool> requestNotificationPermission() async => false;

  /// Opens OS battery optimization settings (zero restricted manifest permission required).
  Future<bool> openBatteryOptimizationSettings() async => false;

  /// Requests elevation on Windows (UAC) or optional root check on Android (only on explicit tap).
  Future<bool> requestElevatedOrRoot() async => false;

  /// Called when the app is closing; must leave nothing running behind on desktop.
  Future<void> shutdown();
}
