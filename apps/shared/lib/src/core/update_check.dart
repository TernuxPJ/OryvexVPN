import 'app_sync_service.dart';
import 'https_client.dart';
import 'repo_fetch.dart';
import 'update_service.dart';

export 'version.dart' show kMirrorReleasesRepo, kReleasesRepo;

class UpdateInfo {
  const UpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.releaseUrl,
    required this.updateAvailable,
    this.fromMirror = false,
  });
  final String currentVersion;
  final String latestVersion;
  final String releaseUrl;
  final bool updateAvailable;
  final bool fromMirror;
}

/// Checks the latest release from `https://oryvex.top/api/release`, falling back
/// across the public `TernuxPJ/OryvexVirtualVP` mirror (GitHub API, jsDelivr CDN,
/// and GitHub Raw) when the main site is unavailable.
Future<UpdateInfo?> checkForUpdate(String currentVersion, {int? socksPort, bool force = false}) async {
  if (force) PrimarySiteHealth.markHealthy();
  final snap = await AppSyncService.fetch(socksPort: socksPort, forceRefresh: force);
  if (snap?.release != null) {
    final r = snap!.release!;
    return UpdateInfo(
      currentVersion: currentVersion,
      latestVersion: r.version,
      releaseUrl: r.pageUrl,
      updateAvailable: isNewerVersion(r.version, currentVersion),
      fromMirror: false,
    );
  }
  final endpoints = <(String, String, Map<String, String>)>[
    (
      'cdn.jsdelivr.net', // OryvexVirtualVP public mirror (jsDelivr primary)
      '/gh/TernuxPJ/OryvexVirtualVP@main/mirror/latest-release.json',
      const {'Accept': 'application/json', 'User-Agent': 'OryvexVPN-update-check'},
    ),
    (
      'fastly.jsdelivr.net', // OryvexVirtualVP public mirror (jsDelivr Fastly)
      '/gh/TernuxPJ/OryvexVirtualVP@main/mirror/latest-release.json',
      const {'Accept': 'application/json', 'User-Agent': 'OryvexVPN-update-check'},
    ),
    (
      'api.github.com', // OryvexVirtualVP live GitHub API fallback
      '/repos/TernuxPJ/OryvexVirtualVP/releases/latest',
      const {'Accept': 'application/vnd.github+json', 'User-Agent': 'OryvexVPN-update-check'},
    ),
    (
      'raw.githubusercontent.com', // OryvexVirtualVP raw fallback
      '/TernuxPJ/OryvexVirtualVP/main/mirror/latest-release.json',
      const {'Accept': 'application/json', 'User-Agent': 'OryvexVPN-update-check'},
    ),
  ];
  for (final (host, reqPath, hdrs) in endpoints) {
    final isPrimary = host == 'oryvex.top';
    try {
      final reply = await HttpsGet.fetch(
        host,
        reqPath,
        socksPort: socksPort,
        headers: hdrs,
        timeout: isPrimary ? const Duration(seconds: 6) : const Duration(seconds: 8),
      );
      if (RepoFetch.isUnavailableResponse(reply.statusCode, reply.body)) {
        if (isPrimary) PrimarySiteHealth.markDegraded();
        continue;
      }
      if (!reply.ok) {
        if (isPrimary) PrimarySiteHealth.markDegraded();
        continue;
      }
      final r = ReleaseInfo.fromGitHub(reply.body);
      if (r == null) continue;
      if (isPrimary) PrimarySiteHealth.markHealthy();
      return UpdateInfo(
        currentVersion: currentVersion,
        latestVersion: r.version,
        releaseUrl: r.pageUrl,
        updateAvailable: isNewerVersion(r.version, currentVersion),
        fromMirror: !isPrimary,
      );
    } on Object {
      if (isPrimary) PrimarySiteHealth.markDegraded();
      continue;
    }
  }
  return null;
}
