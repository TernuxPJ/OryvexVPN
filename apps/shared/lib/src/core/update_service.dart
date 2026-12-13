import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_sync_service.dart';
import 'controller.dart';
import 'desktop_backend.dart';
import 'https_client.dart';
import 'platform_links.dart';
import 'repo_fetch.dart';
import 'version.dart';

enum UpdateStatus { idle, checking, upToDate, available, failed }

enum UpdateDownloadPhase { idle, downloading, paused, downloaded, failed, installing }

class ReleaseAsset {
  const ReleaseAsset({required this.name, required this.url, required this.size});

  final String name;
  final String url;
  final int size;

  Map<String, dynamic> toJson() => {'name': name, 'url': url, 'size': size};

  static ReleaseAsset? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final name = raw['name'];
    final url = _downloadUrl(raw['browser_download_url']) ?? _downloadUrl(raw['url']);
    final size = raw['size'];
    if (name is! String || url == null) return null;
    return ReleaseAsset(name: name, url: url, size: size is int ? size : 0);
  }

  static String? _downloadUrl(Object? raw) {
    if (raw is! String) return null;
    final uri = Uri.tryParse(raw);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.userInfo.isNotEmpty ||
        (uri.hasPort && uri.port != 443)) {
      return null;
    }
    final isSiteDownload = uri.host == 'oryvex.top' && uri.path.startsWith('/download/');
    final isGitHubDownload = uri.host == 'github.com' &&
        (uri.path.startsWith('/$kReleasesRepo/releases/download/') ||
            uri.path.startsWith('/$kMirrorReleasesRepo/releases/download/'));
    if (!isSiteDownload && !isGitHubDownload) return null;
    return uri.toString();
  }
}

/// The newest published release, as returned by `https://oryvex.top/api/release`.
class ReleaseInfo {
  const ReleaseInfo({
    required this.version,
    required this.title,
    required this.notes,
    required this.pageUrl,
    required this.published,
    required this.assets,
    this.checksumUrl,
  });

  /// "1.2.0", without the tag's leading v.
  final String version;
  final String title;
  final String notes;
  final String pageUrl;
  final DateTime? published;
  final List<ReleaseAsset> assets;
  final String? checksumUrl;

  String? get formattedPublishedDate {
    final p = published;
    if (p == null) return null;
    final y = p.year.toString().padLeft(4, '0');
    final m = p.month.toString().padLeft(2, '0');
    final d = p.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  Map<String, dynamic> toJson() => {
        'version': version,
        'title': title,
        'notes': notes,
        'pageUrl': pageUrl,
        'published': published?.millisecondsSinceEpoch,
        'assets': [for (final a in assets) a.toJson()],
        if (checksumUrl != null) 'checksumUrl': checksumUrl,
      };

  static ReleaseInfo? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final version = raw['version'];
    final pageUrl = raw['pageUrl'];
    if (version is! String || version.isEmpty || pageUrl is! String) return null;
    final published = raw['published'];
    final assets = raw['assets'];
    return ReleaseInfo(
      version: version,
      title: raw['title'] is String ? raw['title'] as String : 'OryvexVPN $version',
      notes: raw['notes'] is String ? raw['notes'] as String : '',
      pageUrl: pageUrl,
      published: published is int ? DateTime.fromMillisecondsSinceEpoch(published) : null,
      checksumUrl: raw['checksumUrl'] is String ? raw['checksumUrl'] as String : null,
      assets: [
        if (assets is List)
          for (final a in assets)
            if (ReleaseAsset.fromJson(a) case final asset?) asset,
      ],
    );
  }

  /// Reads `/api/release` (or GitHub-compatible release JSON). Null for drafts, pre-releases or a broken body.
  static ReleaseInfo? fromGitHub(String body) {
    try {
      final j = jsonDecode(body);
      if (j is! Map) return null;
      if (j['draft'] == true || j['prerelease'] == true) return null;
      if (j['prerelease'] is bool && j['prerelease'] != false) return null;
      final rawTagStr = (j['tag_name'] ?? j['tag'] ?? '').toString();
      if (RegExp(r'-(alpha|beta|rc|pre|dev|nightly|canary)', caseSensitive: false).hasMatch(rawTagStr)) return null;
      final tag = j['tag_name'] ?? j['tag'];
      if (tag is! String) return null;
      final version = tag.trim().replaceFirst(RegExp(r'^[vV]'), '');
      if (!RegExp(r'^\d+(\.\d+){0,3}$').hasMatch(version)) return null;
      final name = j['name'];
      final notes = j['body'];
      final page = j['html_url'];
      final published = j['published_at'] ?? j['publishedAt'];
      final assets = j['assets'];
      final parsedAssets = <ReleaseAsset>[];
      String? checksumUrl;
      if (assets is List) {
        for (final a in assets) {
          final asset = ReleaseAsset.fromJson(a);
          if (asset == null) continue;
          if (asset.name == 'SHA256SUMS.txt' || asset.name.endsWith('.sha256')) {
            checksumUrl ??= asset.url;
          } else {
            parsedAssets.add(asset);
          }
        }
      }
      return ReleaseInfo(
        version: version,
        title: name is String && name.trim().isNotEmpty ? name.trim() : 'OryvexVPN $version',
        notes: notes is String ? notes.trim() : '',
        pageUrl: page is String && page.startsWith('https://') ? page : 'https://oryvex.top/downloads',
        published: published is String ? DateTime.tryParse(published)?.toLocal() : null,
        checksumUrl: checksumUrl,
        assets: parsedAssets,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Whether dotted version [latest] is newer than [current]: 1.2.10 beats 1.2.9, and "+build" or
/// "-suffix" parts are ignored.
bool isNewerVersion(String latest, String current) {
  List<int> parts(String v) => v
      .trim()
      .replaceFirst(RegExp(r'^[vV]'), '')
      .split(RegExp(r'[-+ ]'))
      .first
      .split('.')
      .map((p) => int.tryParse(p) ?? 0)
      .toList();
  final a = parts(latest);
  final b = parts(current);
  final n = a.length > b.length ? a.length : b.length;
  for (var i = 0; i < n; i++) {
    final x = i < a.length ? a[i] : 0;
    final y = i < b.length ? b[i] : 0;
    if (x != y) return x > y;
  }
  return false;
}

/// The download that fits this device best, from a release's files.
ReleaseAsset? pickAsset(List<ReleaseAsset> assets, {required String platform, List<String> abis = const []}) {
  ReleaseAsset? first(bool Function(String n) test) {
    for (final a in assets) {
      if (test(a.name.toLowerCase())) return a;
    }
    return null;
  }

  switch (platform) {
    case 'android':
      for (final abi in abis) {
        final hit = first((n) => n.endsWith('.apk') && n.contains(abi.toLowerCase()));
        if (hit != null) return hit;
      }
      return first((n) => n.endsWith('.apk') && n.contains('universal')) ?? first((n) => n.endsWith('.apk'));
    case 'windows':
      return first((n) => n.endsWith('.exe') && n.contains('setup')) ??
          first((n) => n.contains('windows-x64') && n.endsWith('.zip') && !n.contains('legacy'));
    default:
      return null;
  }
}

/// Looks for a newer release on launch and every few hours from `https://oryvex.top/api/release`,
/// and remembers what it found, so the Updates badge shows at once on the next start, even offline.
class UpdateService extends ChangeNotifier {
  UpdateService(this.controller);

  final CoreController controller;

  static const interval = Duration(hours: 1);
  static const _cacheKey = 'oryvexcore.updates.v1';

  UpdateStatus status = UpdateStatus.idle;
  ReleaseInfo? latest;
  DateTime? checkedAt;
  String? error;

  /// The last check went through the tunnel.
  bool checkedViaTunnel = false;

  UpdateDownloadPhase downloadPhase = UpdateDownloadPhase.idle;
  int downloadedBytes = 0;
  int totalBytes = 0;
  double downloadSpeedBps = 0;
  String? downloadedFilePath;
  String? targetFilePath;
  String? downloadFileName;
  String? downloadedVersion;
  String? downloadError;
  String? installNotice;
  int downloadModalRequestSeq = 0;
  int updateModalRequestSeq = 0;
  bool resolvedFromMirror = false;

  HttpClient? _activeDownloadClient;
  int _downloadRunId = 0;
  int _checkSeq = 0;
  bool _pauseRequested = false;
  String? _activePartPath;
  String? _activeFinalPath;
  String? _activeDownloadUrl;

  double? get downloadProgress =>
      totalBytes > 0 ? (downloadedBytes / totalBytes).clamp(0.0, 1.0) : null;

  int? get downloadPercent =>
      downloadProgress != null ? (downloadProgress! * 100).round().clamp(0, 100) : null;

  String get formattedDownloadSpeed => _fmtRate(downloadSpeedBps);

  String get formattedDownloadSize => totalBytes > 0
      ? '${_fmtBytes(downloadedBytes)} / ${_fmtBytes(totalBytes)}'
      : _fmtBytes(downloadedBytes);

  static String _fmtBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  static String _fmtRate(double bps) {
    if (bps <= 0) return '0 KB/s';
    if (bps < 1024 * 1024) return '${(bps / 1024).toStringAsFixed(0)} KB/s';
    return '${(bps / (1024 * 1024)).toStringAsFixed(2)} MB/s';
  }

  void requestDownloadModal() {
    downloadModalRequestSeq++;
    _notify();
  }

  void requestUpdateModal() {
    updateModalRequestSeq++;
    _notify();
  }

  List<String> _abis = const [];
  Timer? _timer;
  CoreState? _lastState;
  bool _disposed = false;

  String get currentVersion => kAppVersion;

  bool get updateAvailable => latest != null && isNewerVersion(latest!.version, currentVersion);

  bool get isSkipped => latest != null && controller.settings.skippedVersion == latest!.version;

  /// A newer release the user has not skipped: drives the badge and the Connect banner.
  bool get shouldNotify => updateAvailable && !isSkipped;

  String get platform => Platform.isAndroid ? 'android' : (Platform.isWindows ? 'windows' : Platform.operatingSystem);

  /// The file to download for this device, when the release has one.
  ReleaseAsset? get bestAsset {
    final r = latest;
    if (r == null) return null;
    return pickAsset(r.assets, platform: platform, abis: _abis);
  }

  Future<void> init() async {
    if (Platform.isWindows) {
      unawaited(DesktopBackend.ensureBackgroundUpdateTask(kAppVersion));
    }
    await _loadCache();
    _abis = await androidAbis();
    _lastState = controller.state;
    controller.addListener(_onController);
    _armTimer();
    if (controller.settings.checkUpdates) {
      unawaited(check(force: true));
    }
    _notify();
  }

  void _armTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(interval, (_) {
      if (!controller.settings.checkUpdates) return;
      final at = checkedAt;
      if (at == null || DateTime.now().difference(at) >= interval) unawaited(check());
    });
  }

  void _onController() {
    final now = controller.state;
    if (now == _lastState) return;
    _lastState = now;
    // A check that failed on the open network gets another go once the tunnel is up.
    if (now == CoreState.connected && controller.settings.checkUpdates && status == UpdateStatus.failed) {
      unawaited(check());
    }
  }

  Future<void> check({bool force = false, bool manual = false}) async {
    if (_disposed) return;
    if (status == UpdateStatus.checking && !manual) return;
    final seq = ++_checkSeq;
    if (force || manual) {
      PrimarySiteHealth.markHealthy();
      if (manual) AppSyncService.clearCache();
    }
    status = UpdateStatus.checking;
    error = null;
    _notify();

    final viaTunnel = controller.state == CoreState.connected;
    ReleaseInfo? found;
    String? problem;
    var fromMirror = false;

    try {
      // 1. Unified single-request /api/app-sync endpoint (shared with Maintenance & Notice)
      final snap = await AppSyncService.fetch(
        socksPort: viaTunnel ? controller.settings.socksPort : null,
        forceRefresh: force || manual,
        bypassCache: manual,
      ).timeout(const Duration(seconds: 9), onTimeout: () => null);
      if (snap?.release != null) {
        found = snap!.release;
        fromMirror = false;
      }

      // On manual check, if app-sync returned no newer release, also query live GitHub mirror
      // so a brand-new release is detected immediately even before static pages rebuild.
      final shouldQueryLiveMirror =
          found == null || (manual && !isNewerVersion(found.version, currentVersion));

    final sources = <(String, String, Map<String, String>)>[
      (
        'api.github.com', // OryvexVirtualVP public mirror
        '/repos/TernuxPJ/OryvexVirtualVP/releases/latest',
        const {'Accept': 'application/vnd.github+json', 'User-Agent': 'OryvexVPN-update-check'},
      ),
      (
        'cdn.jsdelivr.net', // OryvexVirtualVP public mirror
        '/gh/TernuxPJ/OryvexVirtualVP@main/mirror/latest-release.json',
        const {'Accept': 'application/json', 'User-Agent': 'OryvexVPN-update-check'},
      ),
      (
        'raw.githubusercontent.com', // OryvexVirtualVP public mirror
        '/TernuxPJ/OryvexVirtualVP/main/mirror/latest-release.json',
        const {'Accept': 'application/json', 'User-Agent': 'OryvexVPN-update-check'},
      ),
    ];

    final portsToTry = <int?>[if (viaTunnel) controller.settings.socksPort, null];
    if (shouldQueryLiveMirror) {
      outer:
      for (final (host, reqPath, hdrs) in sources) {
      final isPrimary = host == 'oryvex.top';
      for (final port in portsToTry) {
        if (_disposed) return;
        try {
          final reply = await HttpsGet.fetch(
            host,
            reqPath,
            socksPort: port,
            headers: hdrs,
            timeout: isPrimary ? const Duration(seconds: 6) : const Duration(seconds: 9),
          );
          if (RepoFetch.isUnavailableResponse(reply.statusCode, reply.body)) {
            if (isPrimary) PrimarySiteHealth.markDegraded();
            problem = 'Update service is temporarily unavailable. Please try again later.';
            continue;
          }
          if (reply.ok) {
            final parsed = ReleaseInfo.fromGitHub(reply.body);
            if (parsed != null) {
              if (isPrimary) PrimarySiteHealth.markHealthy();
              if (found == null || isNewerVersion(parsed.version, found.version)) {
                found = parsed;
                fromMirror = !isPrimary;
              }
              problem = null;
              break outer;
            }
          }
          if (isPrimary && reply.statusCode >= 500) {
            PrimarySiteHealth.markDegraded();
          }
          problem = reply.statusCode == 404
              ? 'No release has been published yet.'
              : 'Update service is temporarily unavailable. Please try again later.';
        } on TimeoutException {
          if (isPrimary) PrimarySiteHealth.markDegraded();
          problem = 'Update service is temporarily unavailable. Please try again later.';
        } on Object {
          if (isPrimary) PrimarySiteHealth.markDegraded();
          problem = 'Update service is temporarily unavailable. Please try again later.';
        }
        }
      }
    }
    } on Object {
      problem ??= 'Update check timed out. Try again or connect VPN.';
    }
    if (_disposed || seq != _checkSeq) return;

    checkedViaTunnel = viaTunnel;
    if (found != null) {
      resolvedFromMirror = fromMirror;
      latest = found;
      checkedAt = DateTime.now();
      status = updateAvailable ? UpdateStatus.available : UpdateStatus.upToDate;
      if (updateAvailable) unawaited(_notifyUpdate(found));
      unawaited(_saveCache());
    } else {
      error = problem ?? 'Update service is temporarily unavailable. Please try again later.';
      status = UpdateStatus.failed;
    }
    _notify();
  }


  Future<void> _notifyUpdate(ReleaseInfo rel) async {
    if (!controller.backend.isAndroid) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final last = prefs.getString('oryvex.notified_update') ?? '';
      if (last == rel.version) return;
      await prefs.setString('oryvex.notified_update', rel.version);
      await controller.backend.showNotification(
        id: 2042,
        title: 'OryvexVPN v${rel.version} Available',
        body: rel.notes.isNotEmpty
            ? rel.notes.split('\n').first.trim()
            : 'A new version of OryvexVPN is ready to download.',
        url: rel.pageUrl,
      );
    } catch (_) {}
  }

  Future<void> skipLatest() async {
    final r = latest;
    if (r == null) return;
    await controller.updateSettings((s) => s.skippedVersion = r.version);
    _notify();
  }

  Future<void> unskip() async {
    await controller.updateSettings((s) => s.skippedVersion = '');
    _notify();
  }

  Future<void> setAutoCheck(bool on) async {
    await controller.updateSettings((s) => s.checkUpdates = on);
    if (on && checkedAt == null) unawaited(check());
    _notify();
  }

  String get formattedAssetSize {
    final sz = bestAsset?.size ?? 0;
    return sz > 0 ? _fmtBytes(sz) : '';
  }

  String get directDownloadUrl => bestAsset?.url ?? latest?.pageUrl ?? 'https://oryvex.top/downloads';

  Future<bool> openDownload() => openExternal(directDownloadUrl);

  Future<bool> openReleasePage() => openExternal(latest?.pageUrl ?? 'https://oryvex.top/downloads');

  Future<bool> openChecksumPage() => openExternal(latest?.checksumUrl ?? latest?.pageUrl ?? 'https://oryvex.top/downloads');

  String? _mirrorDownloadFallbackUrl(String fileName, String version) {
    final ver = version.trim().replaceFirst(RegExp(r'^[vV]'), '');
    if (ver.isEmpty || ver == 'latest') return null;
    if (fileName.isNotEmpty && (fileName.endsWith('.exe') || fileName.endsWith('.apk') || fileName.endsWith('.zip'))) {
      return 'https://github.com/$kMirrorReleasesRepo/releases/download/v$ver/$fileName';
    }
    if (Platform.isWindows) {
      return 'https://github.com/$kMirrorReleasesRepo/releases/download/v$ver/OryvexVPN-Setup-$ver-x64.exe';
    }
    if (Platform.isAndroid) {
      return 'https://github.com/$kMirrorReleasesRepo/releases/download/v$ver/OryvexVPN-android-universal.apk';
    }
    return null;
  }

  String _resolvedDownloadUrl() {
    final assetUrl = bestAsset?.url;
    if (assetUrl != null && assetUrl.isNotEmpty) {
      if (PrimarySiteHealth.isDegraded && assetUrl.startsWith('https://oryvex.top/')) {
        final fallback = _mirrorDownloadFallbackUrl(bestAsset!.name, latest?.version ?? '');
        if (fallback != null) return fallback;
      }
      return assetUrl;
    }
    if (resolvedFromMirror || PrimarySiteHealth.isDegraded) {
      final fallback = _mirrorDownloadFallbackUrl('', latest?.version ?? '');
      if (fallback != null) return fallback;
    }
    if (Platform.isWindows) return 'https://oryvex.top/download/latest/windows-setup.exe';
    if (Platform.isAndroid) return 'https://oryvex.top/download/latest/android-universal.apk';
    return latest?.pageUrl ?? 'https://github.com/$kMirrorReleasesRepo/releases/latest';
  }

  String _resolvedFileName(String url) {
    final assetName = bestAsset?.name;
    if (assetName != null && assetName.trim().isNotEmpty) {
      return assetName.trim().replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    }
    final uri = Uri.tryParse(url);
    final seg = (uri != null && uri.pathSegments.isNotEmpty) ? uri.pathSegments.last : '';
    if (seg.contains('.')) return seg.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final ver = latest?.version ?? 'latest';
    return Platform.isAndroid ? 'OryvexVPN-$ver.apk' : 'OryvexVPN-$ver-setup.exe';
  }

  Future<String> _resolveUpdateDirPath() async {
    if (Platform.isAndroid) {
      return (await androidUpdateDir()) ??
          '${Directory.systemTemp.path}${Platform.pathSeparator}oryvex_updates';
    }
    if (Platform.isWindows) {
      final home = Platform.environment['USERPROFILE'];
      if (home != null && home.trim().isNotEmpty) {
        final dlDir = Directory('$home${Platform.pathSeparator}Downloads');
        if (dlDir.existsSync()) {
          return '${dlDir.path}${Platform.pathSeparator}OryvexVPN_Updates';
        }
      }
    }
    return '${Directory.systemTemp.path}${Platform.pathSeparator}OryvexVPN_Updates';
  }

  /// Downloads (or resumes) the platform installer in-app with real-time progress % and speed.
  Future<void> startDownload({bool forceRestart = false, bool resume = false}) async {
    if (_disposed) return;
    final targetVer = latest?.version ?? 'latest';
    if (!forceRestart && !resume) {
      if (downloadPhase == UpdateDownloadPhase.downloading) return;
      if (downloadPhase == UpdateDownloadPhase.paused &&
          downloadedVersion == targetVer &&
          _activePartPath != null &&
          File(_activePartPath!).existsSync()) {
        return;
      }
      if (downloadPhase == UpdateDownloadPhase.downloaded &&
          downloadedVersion == targetVer &&
          downloadedFilePath != null &&
          File(downloadedFilePath!).existsSync()) {
        return;
      }
    }

    _pauseRequested = false;
    final bool isResuming = resume &&
        _activePartPath != null &&
        _activeFinalPath != null &&
        _activeDownloadUrl != null &&
        File(_activePartPath!).existsSync();

    if (!isResuming) {
      cancelDownload(silent: true);
    } else {
      try {
        _activeDownloadClient?.close(force: true);
      } catch (_) {}
      _activeDownloadClient = null;
    }

    final runId = ++_downloadRunId;
    final url = isResuming ? _activeDownloadUrl! : _resolvedDownloadUrl();
    final fileName = _resolvedFileName(url);

    final baseDirPath = await _resolveUpdateDirPath();
    if (_disposed || runId != _downloadRunId) return;
    final dir = Directory(baseDirPath);
    if (!dir.existsSync()) dir.createSync(recursive: true);

    final finalFile = File(isResuming ? _activeFinalPath! : '$baseDirPath${Platform.pathSeparator}$fileName');
    final partFile = File(isResuming ? _activePartPath! : '${finalFile.path}.part');

    int existingBytes = 0;
    if (isResuming && partFile.existsSync()) {
      existingBytes = partFile.lengthSync();
    } else if (partFile.existsSync()) {
      try {
        partFile.deleteSync();
      } catch (_) {}
    }

    _activeDownloadUrl = url;
    _activeFinalPath = finalFile.path;
    _activePartPath = partFile.path;

    downloadPhase = UpdateDownloadPhase.downloading;
    downloadedBytes = existingBytes;
    if (!isResuming) {
      totalBytes = bestAsset?.size ?? 0;
    }
    downloadSpeedBps = 0;
    downloadedFilePath = null;
    targetFilePath = finalFile.path;
    downloadFileName = fileName;
    downloadedVersion = targetVer;
    downloadError = null;
    installNotice = null;
    _notify();

    IOSink? sink;
    try {
      HttpClientResponse? response;
      final useLocalProxyFirst = !Platform.isAndroid && controller.state == CoreState.connected;
      final attempts = useLocalProxyFirst ? <bool>[true, false] : <bool>[false];
      final mirrorUrl = _mirrorDownloadFallbackUrl(fileName, targetVer);
      final candidateUrls = <String>[
        url,
        if (mirrorUrl != null && mirrorUrl != url) mirrorUrl,
      ];
      Object? lastErr;

      urlLoop:
      for (final candidateUrl in candidateUrls) {
        final isPrimaryUrl = candidateUrl.startsWith('https://oryvex.top/');
        for (final viaProxy in attempts) {
          if (_disposed || runId != _downloadRunId) return;
          final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
          if (viaProxy) {
            final httpPort = controller.settings.httpPort;
            client.findProxy = (_) => 'PROXY 127.0.0.1:$httpPort';
          }
          _activeDownloadClient = client;
          try {
            final req = await client.getUrl(Uri.parse(candidateUrl));
            req.followRedirects = true;
            req.maxRedirects = 8;
            req.headers.set(HttpHeaders.userAgentHeader, 'OryvexVPN/$kAppVersion');
            if (existingBytes > 0) {
              req.headers.set(HttpHeaders.rangeHeader, 'bytes=$existingBytes-');
            }
            final resp = await req.close();
            final contentType = (resp.headers.contentType?.mimeType ?? '').toLowerCase();
            final isHtmlError = contentType.contains('text/html');
            if (!isHtmlError && (resp.statusCode == 206 || (resp.statusCode >= 200 && resp.statusCode < 300))) {
              if (isPrimaryUrl) PrimarySiteHealth.markHealthy();
              _activeDownloadUrl = candidateUrl;
              response = resp;
              break urlLoop;
            }
            if (resp.statusCode == 416 && existingBytes > 0) {
              // Range not satisfiable (already complete or size changed): restart cleanly.
              existingBytes = 0;
              downloadedBytes = 0;
              client.close(force: true);
              continue;
            }
            if (isPrimaryUrl) PrimarySiteHealth.markDegraded();
            lastErr = isHtmlError ? 'Primary server returned HTML error page' : 'Server returned HTTP ${resp.statusCode}';
            client.close(force: true);
          } on Object catch (e) {
            if (isPrimaryUrl) PrimarySiteHealth.markDegraded();
            lastErr = e;
            client.close(force: true);
          }
        }
      }

      if (response == null) {
        throw Exception(lastErr?.toString() ?? 'Could not connect to download server.');
      }

      final bool appendMode = existingBytes > 0 && response.statusCode == 206;
      if (!appendMode) {
        existingBytes = 0;
        downloadedBytes = 0;
      }

      if (response.contentLength > 0) {
        totalBytes = appendMode ? (existingBytes + response.contentLength) : response.contentLength;
      }

      final activeSink = partFile.openWrite(mode: appendMode ? FileMode.append : FileMode.write);
      sink = activeSink;
      final sw = Stopwatch()..start();
      var lastSampleMs = 0;
      var lastSampleBytes = downloadedBytes;

      await for (final chunk in response) {
        if (_disposed || runId != _downloadRunId) {
          await activeSink.flush();
          await activeSink.close();
          sink = null;
          if (!_pauseRequested) {
            try {
              if (partFile.existsSync()) partFile.deleteSync();
            } catch (_) {}
          }
          return;
        }
        activeSink.add(chunk);
        downloadedBytes += chunk.length;

        final nowMs = sw.elapsedMilliseconds;
        final dtMs = nowMs - lastSampleMs;
        if (dtMs >= 180) {
          final deltaBytes = downloadedBytes - lastSampleBytes;
          final instantBps = deltaBytes * 1000.0 / dtMs;
          downloadSpeedBps = downloadSpeedBps <= 0
              ? instantBps
              : (downloadSpeedBps * 0.45 + instantBps * 0.55);
          lastSampleMs = nowMs;
          lastSampleBytes = downloadedBytes;
          _notify();
        }
      }

      await activeSink.flush();
      await activeSink.close();
      sink = null;
      _activeDownloadClient?.close();
      _activeDownloadClient = null;

      if (_disposed || runId != _downloadRunId) return;

      if (downloadedBytes <= 0) {
        throw Exception('Downloaded file was empty.');
      }
      if (finalFile.existsSync()) {
        try {
          finalFile.deleteSync();
        } catch (_) {}
      }
      partFile.renameSync(finalFile.path);
      _activePartPath = null;

      if (totalBytes < downloadedBytes) totalBytes = downloadedBytes;
      downloadedFilePath = finalFile.path;
      targetFilePath = finalFile.path;
      downloadSpeedBps = 0;
      downloadPhase = UpdateDownloadPhase.downloaded;
      _notify();
    } on Object catch (e) {
      try {
        await sink?.flush();
        await sink?.close();
      } catch (_) {}
      _activeDownloadClient?.close(force: true);
      _activeDownloadClient = null;
      if (_pauseRequested && downloadPhase == UpdateDownloadPhase.paused) {
        return;
      }
      try {
        if (partFile.existsSync()) partFile.deleteSync();
      } catch (_) {}
      if (_disposed || runId != _downloadRunId) return;
      downloadPhase = UpdateDownloadPhase.failed;
      downloadSpeedBps = 0;
      downloadError = e.toString().replaceFirst(RegExp(r'^Exception:\s*'), '');
      _notify();
    }
  }

  /// Pauses the active download without deleting the partial file so it can be resumed.
  void pauseDownload() {
    if (downloadPhase != UpdateDownloadPhase.downloading) return;
    _pauseRequested = true;
    _downloadRunId++;
    try {
      _activeDownloadClient?.close(force: true);
    } catch (_) {}
    _activeDownloadClient = null;
    downloadSpeedBps = 0;
    downloadPhase = UpdateDownloadPhase.paused;
    _notify();
  }

  /// Resumes a paused download from the last written byte via HTTP Range.
  Future<void> resumeDownload() async {
    if (downloadPhase != UpdateDownloadPhase.paused) return;
    await startDownload(resume: true);
  }

  void cancelDownload({bool silent = false}) {
    _pauseRequested = false;
    _downloadRunId++;
    try {
      _activeDownloadClient?.close(force: true);
    } catch (_) {}
    _activeDownloadClient = null;
    final p = _activePartPath;
    _activePartPath = null;
    if (p != null) {
      try {
        final f = File(p);
        if (f.existsSync()) f.deleteSync();
      } catch (_) {}
    }
    if (!silent) {
      downloadPhase = UpdateDownloadPhase.idle;
      downloadedBytes = 0;
      totalBytes = 0;
      downloadSpeedBps = 0;
      downloadError = null;
      installNotice = null;
      _notify();
    }
  }

  /// Opens the folder containing the downloaded installer (highlighting the file on Windows/macOS).
  Future<void> openDownloadedFolder() async {
    final path = downloadedFilePath ?? targetFilePath;
    if (path == null || path.isEmpty) return;
    try {
      if (Platform.isWindows) {
        if (File(path).existsSync()) {
          await Process.start('explorer.exe', <String>['/select,$path'], mode: ProcessStartMode.detached);
        } else {
          await Process.start('explorer.exe', <String>[File(path).parent.path], mode: ProcessStartMode.detached);
        }
      } else if (Platform.isMacOS) {
        await Process.start('open', <String>['-R', path], mode: ProcessStartMode.detached);
      } else if (Platform.isLinux) {
        await Process.start('xdg-open', <String>[File(path).parent.path], mode: ProcessStartMode.detached);
      }
    } catch (_) {}
  }

  /// Validates a downloaded Windows installer file before attempting launch.
  String? _validateWindowsInstaller(String winPath) {
    final f = File(winPath);
    if (!f.existsSync()) return 'Installer file not found. Please download again.';
    final size = f.lengthSync();
    if (size < 65536) {
      return 'Downloaded installer is incomplete (${(size / 1024).toStringAsFixed(0)} KB). Please download again.';
    }
    if (winPath.toLowerCase().endsWith('.exe')) {
      RandomAccessFile? raf;
      try {
        raf = f.openSync(mode: FileMode.read);
        final head = raf.readSync(2);
        if (head.length < 2 || head[0] != 0x4D || head[1] != 0x5A) {
          return 'Downloaded file is not a valid Windows executable. Please download again.';
        }
      } catch (_) {
        // Ignore read lock errors and proceed to OS launch.
      } finally {
        try {
          raf?.closeSync();
        } catch (_) {}
      }
    }
    return null;
  }

  /// Launches a Windows installer FIRST and waits until the setup process is confirmed running
  /// on screen BEFORE OryvexVPN exits — avoiding `.bat` / `cmd.exe` race conditions, space-in-path
  /// issues, and premature app shutdown.
  ///
  /// Returns `'launched'` once the installer is up, `'cancelled'` if the user declined UAC,
  /// or `'failed'` if launching failed.
  static String _toPowerShellEncodedCommand(String script) {
    final units = script.codeUnits;
    final bytes = <int>[];
    for (final u in units) {
      bytes.add(u & 0xFF);
      bytes.add((u >> 8) & 0xFF);
    }
    return base64Encode(bytes);
  }

  Future<String> _launchWindowsInstaller(String rawPath) async {
    final winPath = rawPath.replaceAll('/', '\\');
    final winDir = File(winPath).parent.path.replaceAll('/', '\\');
    final psPath = winPath.replaceAll("'", "''");
    final psDir = winDir.replaceAll("'", "''");

    // Mode 1 (Primary): Launch via a one-shot Interactive Windows Scheduled Task.
    // Task Scheduler (svchost.exe) spawns the installer in the user's interactive
    // desktop session completely OUTSIDE OryvexVPN's KILL_ON_JOB_CLOSE Job Object,
    // so the installer wizard can never be terminated when OryvexVPN closes.
    final taskName = 'OryvexVPN_Update_${DateTime.now().millisecondsSinceEpoch}';
    try {
      final schedScript =
          "\$ErrorActionPreference = 'Stop'; "
          "try { Unblock-File -LiteralPath '$psPath' -ErrorAction SilentlyContinue } catch {}; "
          "\$action = New-ScheduledTaskAction -Execute '$psPath' -WorkingDirectory '$psDir'; "
          "\$principal = New-ScheduledTaskPrincipal -UserId ([System.Security.Principal.WindowsIdentity]::GetCurrent().Name) -LogonType Interactive -RunLevel Highest; "
          "\$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Hours 1); "
          "Register-ScheduledTask -TaskName '$taskName' -Action \$action -Principal \$principal -Settings \$settings -Force | Out-Null; "
          "Start-ScheduledTask -TaskName '$taskName'; "
          "Start-Sleep -Milliseconds 1200; "
          "try { Unregister-ScheduledTask -TaskName '$taskName' -Confirm:\$false -ErrorAction SilentlyContinue } catch {}; "
          "Write-Output 'SCHED_STARTED';";
      final encodedSched = _toPowerShellEncodedCommand(schedScript);
      final schedRes = await Process.run(
        'powershell.exe',
        <String>[
          '-NoProfile',
          '-NonInteractive',
          '-WindowStyle',
          'Hidden',
          '-ExecutionPolicy',
          'Bypass',
          '-EncodedCommand',
          encodedSched,
        ],
      ).timeout(const Duration(seconds: 25));
      final schedOut = (schedRes.stdout ?? '').toString();
      if (schedRes.exitCode == 0 && schedOut.contains('SCHED_STARTED')) {
        return 'launched';
      }
    } catch (_) {
      try {
        await Process.run('schtasks.exe', <String>['/Delete', '/TN', taskName, '/F']);
      } catch (_) {}
    }

    // Mode 2 (Fallback): Break away from OryvexVPN's Windows Job Object
    // (main.cpp sets JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE | JOB_OBJECT_LIMIT_BREAKAWAY_OK).
    // Any child started directly inside the Job Object gets terminated the instant
    // OryvexVPN exits. Spawning a hidden PowerShell broker with CREATE_BREAKAWAY_FROM_JOB
    // (0x01000000) moves both the broker and the installer it starts via Start-Process
    // completely outside the Job Object, while preserving full UAC elevation support.
    final statusFile = File(
      '${Directory.systemTemp.path}\\oryvex_upd_${DateTime.now().millisecondsSinceEpoch}.txt',
    );
    final psStatus = statusFile.path.replaceAll("'", "''");
    try {
      final innerScript = "\$ErrorActionPreference = 'Stop'; "
          "try { Unblock-File -LiteralPath '$psPath' -ErrorAction SilentlyContinue } catch {}; "
          "try { "
          "  \$p = Start-Process -FilePath '$psPath' -WorkingDirectory '$psDir' -PassThru; "
          "  if (\$p -and \$p.Id) { "
          "    try { \$null = \$p.WaitForInputIdle(3000) } catch {}; "
          "    Start-Sleep -Milliseconds 900; "
          "    if (-not \$p.HasExited) { Set-Content -LiteralPath '$psStatus' -Value ('STARTED:' + \$p.Id) -Encoding UTF8 } "
          "    else { Set-Content -LiteralPath '$psStatus' -Value ('EXITED:' + \$p.ExitCode) -Encoding UTF8 } "
          "  } else { Set-Content -LiteralPath '$psStatus' -Value 'FAILED:NOPID' -Encoding UTF8 } "
          "} catch { "
          "  \$msg = \$_.Exception.Message; "
          "  if (\$msg -match 'cancel|1223') { Set-Content -LiteralPath '$psStatus' -Value 'CANCELLED' -Encoding UTF8 } "
          "  else { Set-Content -LiteralPath '$psStatus' -Value ('ERROR:' + \$msg) -Encoding UTF8 } "
          "}";
      final encodedInner = _toPowerShellEncodedCommand(innerScript);

      final brokerCmd = 'powershell.exe -NoProfile -NonInteractive -WindowStyle Hidden '
          '-ExecutionPolicy Bypass -EncodedCommand $encodedInner';
      final psBrokerCmd = brokerCmd.replaceAll("'", "''");

      const breakawayHelper = r'''
$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using System.Text;

public static class OxJobBreakaway {
  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
  public struct STARTUPINFO {
    public int cb;
    public string lpReserved;
    public string lpDesktop;
    public string lpTitle;
    public int dwX;
    public int dwY;
    public int dwXSize;
    public int dwYSize;
    public int dwXCountChars;
    public int dwYCountChars;
    public int dwFillAttribute;
    public int dwFlags;
    public short wShowWindow;
    public short cbReserved2;
    public IntPtr lpReserved2;
    public IntPtr hStdInput;
    public IntPtr hStdOutput;
    public IntPtr hStdError;
  }

  [StructLayout(LayoutKind.Sequential)]
  public struct PROCESS_INFORMATION {
    public IntPtr hProcess;
    public IntPtr hThread;
    public int dwProcessId;
    public int dwThreadId;
  }

  [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
  public static extern bool CreateProcessW(
    string lpApplicationName,
    StringBuilder lpCommandLine,
    IntPtr lpProcessAttributes,
    IntPtr lpThreadAttributes,
    bool bInheritHandles,
    uint dwCreationFlags,
    IntPtr lpEnvironment,
    string lpCurrentDirectory,
    ref STARTUPINFO lpStartupInfo,
    out PROCESS_INFORMATION lpProcessInformation
  );

  [DllImport("kernel32.dll", SetLastError = true)]
  public static extern bool CloseHandle(IntPtr hObject);

  public static int LaunchDetached(string commandLine) {
    STARTUPINFO si = new STARTUPINFO();
    si.cb = Marshal.SizeOf(typeof(STARTUPINFO));
    si.dwFlags = 0x00000001;
    si.wShowWindow = 0;
    PROCESS_INFORMATION pi = new PROCESS_INFORMATION();
    StringBuilder sb = new StringBuilder(commandLine);
    const uint flags = 0x01000000u | 0x08000000u;
    bool ok = CreateProcessW(null, sb, IntPtr.Zero, IntPtr.Zero, false, flags, IntPtr.Zero, null, ref si, out pi);
    if (!ok) return 0;
    int pid = pi.dwProcessId;
    CloseHandle(pi.hThread);
    CloseHandle(pi.hProcess);
    return pid;
  }
}
"@
''';

      final outerScript = '$breakawayHelper\n'
          "\$brokerPid = [OxJobBreakaway]::LaunchDetached('$psBrokerCmd'); "
          "if (\$brokerPid -le 0) { Write-Output 'BREAKAWAY_FAILED'; exit 1 } "
          "\$deadline = (Get-Date).AddSeconds(80); "
          "while ((Get-Date) -lt \$deadline) { "
          "  if (Test-Path -LiteralPath '$psStatus') { "
          "    \$txt = (Get-Content -LiteralPath '$psStatus' -Raw -ErrorAction SilentlyContinue); "
          "    if (\$txt) { Write-Output \$txt.Trim(); exit 0 } "
          "  } "
          "  Start-Sleep -Milliseconds 150; "
          "} "
          "Write-Output 'TIMEOUT';";

      final encodedOuter = _toPowerShellEncodedCommand(outerScript);
      final res = await Process.run(
        'powershell.exe',
        <String>[
          '-NoProfile',
          '-NonInteractive',
          '-WindowStyle',
          'Hidden',
          '-ExecutionPolicy',
          'Bypass',
          '-EncodedCommand',
          encodedOuter,
        ],
      ).timeout(const Duration(seconds: 90));

      final out = (res.stdout ?? '').toString();
      final err = (res.stderr ?? '').toString().toLowerCase();
      if (out.contains('STARTED:')) {
        return 'launched';
      }
      if (out.contains('CANCELLED') ||
          err.contains('canceled') ||
          err.contains('cancelled') ||
          err.contains('1223')) {
        return 'cancelled';
      }
    } catch (_) {
    } finally {
      try {
        if (await statusFile.exists()) await statusFile.delete();
      } catch (_) {}
    }

    // If both Mode 1 & Mode 2 fail, fall back safely to opening Explorer folder without exiting.

    return 'failed';
  }

  /// Opens the downloaded installer:
  /// - Windows: validates file integrity, cleanly stops VPN/proxy, launches setup via
  ///   multi-strategy detached launcher (PowerShell -> cmd -> direct -> Explorer folder fallback),
  ///   and only exits OryvexVPN once launch is confirmed.
  /// - Android: opens the standard Android Package Installer via FileProvider.
  Future<void> openDownloadedInstaller({Future<void> Function()? beforeExit}) async {
    final path = downloadedFilePath;
    if (path == null || !File(path).existsSync()) {
      downloadError = 'Installer file not found. Please download again.';
      downloadPhase = UpdateDownloadPhase.failed;
      _notify();
      return;
    }

    installNotice = null;
    if (Platform.isAndroid) {
      downloadPhase = UpdateDownloadPhase.installing;
      _notify();
      final outcome = await installAndroidApk(path);
      if (_disposed) return;
      if (outcome == 'permission_required') {
        installNotice = 'Allow "Install unknown apps" for OryvexVPN in Android settings, then tap Install again.';
        downloadPhase = UpdateDownloadPhase.downloaded;
        _notify();
        return;
      }
      if (outcome == 'launched') {
        downloadPhase = UpdateDownloadPhase.downloaded;
        _notify();
        return;
      }
      if (outcome.startsWith('error:') && outcome.length > 6) {
        downloadError = 'Could not open Android Package Installer: ${outcome.substring(6)}';
      } else {
        downloadError = 'Could not open Android Package Installer.';
      }
      downloadPhase = UpdateDownloadPhase.failed;
      _notify();
      return;
    }

    if (Platform.isWindows) {
      final validationErr = _validateWindowsInstaller(path.replaceAll('/', '\\'));
      if (validationErr != null) {
        downloadError = validationErr;
        downloadPhase = UpdateDownloadPhase.failed;
        _notify();
        return;
      }
    }

    downloadPhase = UpdateDownloadPhase.installing;
    _notify();
    try {
      await controller.shutdown().timeout(const Duration(seconds: 3));
    } catch (_) {}

    try {
      var launched = false;
      if (Platform.isWindows) {
        final outcome = await _launchWindowsInstaller(path);
        if (outcome == 'cancelled') {
          if (_disposed) return;
          installNotice = 'Installer launch was cancelled. Click Open whenever you are ready to update.';
          downloadPhase = UpdateDownloadPhase.downloaded;
          _notify();
          return;
        }
        launched = outcome == 'launched';
        if (!launched) {
          // Safe Fallback: Never close the app silently — highlight the installer in Explorer!
          await openDownloadedFolder();
          if (_disposed) return;
          installNotice = 'Opened the installer folder — double-click the setup file to finish updating.';
          downloadPhase = UpdateDownloadPhase.downloaded;
          _notify();
          return;
        }
      } else if (Platform.isLinux) {
        await Process.start('xdg-open', <String>[path], mode: ProcessStartMode.detached);
        launched = true;
      } else if (Platform.isMacOS) {
        await Process.start('open', <String>[path], mode: ProcessStartMode.detached);
        launched = true;
      }

      if (!launched) {
        if (_disposed) return;
        downloadPhase = UpdateDownloadPhase.downloaded;
        installNotice = 'Could not auto-launch installer. Click Open Folder to run it manually.';
        _notify();
        return;
      }

      if (Platform.isWindows) {
        if (_disposed) return;
        downloadPhase = UpdateDownloadPhase.downloaded;
        installNotice = 'Installer opened — follow the setup wizard to complete the update.';
        _notify();
        return;
      }

      await Future<void>.delayed(const Duration(milliseconds: 650));
      if (beforeExit != null) {
        await beforeExit().timeout(const Duration(seconds: 3));
        return;
      }
      exit(0);
    } on Object catch (e) {
      if (_disposed) return;
      downloadPhase = UpdateDownloadPhase.failed;
      downloadError = 'Could not launch installer: $e';
      _notify();
    }
  }

  Future<void> _loadCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey);
      if (raw == null) return;
      final j = jsonDecode(raw);
      if (j is! Map) return;
      latest = ReleaseInfo.fromJson(j['release']);
      final at = j['checkedAt'];
      checkedAt = at is int ? DateTime.fromMillisecondsSinceEpoch(at) : null;
      if (latest != null) status = updateAvailable ? UpdateStatus.available : UpdateStatus.upToDate;
    } catch (_) {}
  }

  Future<void> _saveCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cacheKey, jsonEncode({
        'checkedAt': checkedAt?.millisecondsSinceEpoch,
        'release': latest?.toJson(),
      }));
    } catch (_) {}
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    cancelDownload(silent: true);
    _timer?.cancel();
    controller.removeListener(_onController);
    super.dispose();
  }
}
