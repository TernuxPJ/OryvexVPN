import 'https_client.dart';
import 'update_service.dart';
import 'version.dart';

export 'version.dart' show kMirrorReleasesRepo, kReleasesRepo;

class UpdateInfo {
  const UpdateInfo({required this.currentVersion, required this.latestVersion, required this.releaseUrl, required this.updateAvailable});
  final String currentVersion;
  final String latestVersion;
  final String releaseUrl;
  final bool updateAvailable;
}

/// Checks the latest release from `https://oryvex.top/api/release`, falling back
/// to the public `TernuxPJ/OryvexVirtualVP` mirror when the main site is unavailable.
Future<UpdateInfo?> checkForUpdate(String currentVersion, {int? socksPort}) async {
  const endpoints = <(String, String, Map<String, String>)>[
    ('oryvex.top', '/api/release', {'Accept': 'application/json', 'User-Agent': 'OryvexVPN-update-check'}),
    (
      'api.github.com', // OryvexVirtualVP public mirror
      '/repos/$kMirrorReleasesRepo/releases/latest',
      {'Accept': 'application/vnd.github+json', 'User-Agent': 'OryvexVPN-update-check'},
    ),
  ];
  for (final (host, reqPath, hdrs) in endpoints) {
    try {
      final reply = await HttpsGet.fetch(host, reqPath, socksPort: socksPort, headers: hdrs);
      if (!reply.ok) continue;
      final r = ReleaseInfo.fromGitHub(reply.body);
      if (r == null) continue;
      return UpdateInfo(
        currentVersion: currentVersion,
        latestVersion: r.version,
        releaseUrl: r.pageUrl,
        updateAvailable: isNewerVersion(r.version, currentVersion),
      );
    } on Object {
      continue;
    }
  }
  return null;
}
