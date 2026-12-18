import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../../core/cloudflare_ip_ranges.dart';
import '../../core/controller.dart';
import '../../core/https_client.dart';
import '../../core/network_config_service.dart';
import '../../core/repo_fetch.dart';
import '../theme.dart';
import 'motion.dart';
import 'ox_toast.dart';

/// Opens the flat-matte Mirror Diagnostics modal that probes every remote
/// mirror resource (network-config, Astral countries, Towix exits, notices,
/// changelogs, and MyIP API) and reports live reachability + built-in fallback.
Future<void> showMirrorTestModal(BuildContext context, CoreController controller) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Mirror Test',
    barrierColor: Colors.black.withValues(alpha: 0.72),
    transitionDuration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 220),
    pageBuilder: (dialogCtx, _, __) => _MirrorTestDialog(controller: controller),
    transitionBuilder: (ctx, animation, _, child) {
      if (ctx.reduceMotion) return child;
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.95, end: 1).animate(curved),
          child: child,
        ),
      );
    },
  );
}

enum _ProbeState { pending, ok, failed }

class _MirrorProbeItem {
  const _MirrorProbeItem({
    required this.id,
    required this.title,
    required this.target,
    required this.state,
    required this.detail,
    this.latencyMs,
  });

  final String id;
  final String title;
  final String target;
  final _ProbeState state;
  final String detail;
  final int? latencyMs;
}

class _MirrorTestDialog extends StatefulWidget {
  const _MirrorTestDialog({required this.controller});

  final CoreController controller;

  @override
  State<_MirrorTestDialog> createState() => _MirrorTestDialogState();
}

class _MirrorTestDialogState extends State<_MirrorTestDialog> {
  bool _running = false;
  bool _syncing = false;
  List<_MirrorProbeItem> _items = const <_MirrorProbeItem>[];

  int? get _activeSocksPort {
    final c = widget.controller;
    if (c.state == CoreState.connected && !c.settings.bypassOnly && !c.settings.veyloOnly) {
      return c.settings.socksPort;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    unawaited(_runAllProbes());
  }

  Future<void> _runAllProbes() async {
    if (_running) return;
    final socks = _activeSocksPort;
    setState(() {
      _running = true;
      _items = const <_MirrorProbeItem>[
        _MirrorProbeItem(
          id: 'network_config',
          title: 'Network Config (Core, Astral, Umbra & Xray SpeedTest) (Endpoints & DNS)',
          target: 'mirror/network-config.json',
          state: _ProbeState.pending,
          detail: 'Testing primary & mirror failover…',
        ),
        _MirrorProbeItem(
          id: 'astral',
          title: 'Astral Exit Directory',
          target: 'mirror/astral-countries.json',
          state: _ProbeState.pending,
          detail: 'Testing primary & mirror failover…',
        ),
        _MirrorProbeItem(
          id: 'towix',
          title: 'Towix / Tor Exit Cities',
          target: 'mirror/tor-exits-cities.json',
          state: _ProbeState.pending,
          detail: 'Testing primary & mirror failover…',
        ),
        _MirrorProbeItem(
          id: 'shard_nodes',
          title: 'SHARD Node Pool',
          target: 'mirror/shard-nodes.txt',
          state: _ProbeState.pending,
          detail: 'Testing primary & mirror failover…',
        ),
        _MirrorProbeItem(
          id: 'shard_policy',
          title: 'SHARD Cloudflare Edges',
          target: 'mirror/shard-policy.json',
          state: _ProbeState.pending,
          detail: 'Testing primary & mirror failover…',
        ),
        _MirrorProbeItem(
          id: 'mitm_config',
          title: 'MITM Fronting & DoH Config',
          target: 'mirror/mitm-config.json',
          state: _ProbeState.pending,
          detail: 'Testing primary & mirror failover…',
        ),
        _MirrorProbeItem(
          id: 'discord_rpc',
          title: 'Discord RPC Realtime Config',
          target: 'mirror/discord-rpc.json',
          state: _ProbeState.pending,
          detail: 'Testing primary & mirror failover…',
        ),
        _MirrorProbeItem(
          id: 'cf_ip_ranges',
          title: 'Cloudflare IP Scanner Ranges',
          target: 'mirror/cloudflare-ip-ranges.json',
          state: _ProbeState.pending,
          detail: 'Testing primary & mirror failover…',
        ),
        _MirrorProbeItem(
          id: 'astral_servers',
          title: 'Astral Server Pool',
          target: 'mirror/astral-servers.dat',
          state: _ProbeState.pending,
          detail: 'Testing primary & mirror failover…',
        ),
        _MirrorProbeItem(
          id: 'maintenance',
          title: 'Maintenance Status',
          target: 'maintenance/maintenance.txt',
          state: _ProbeState.pending,
          detail: 'Testing primary & mirror failover…',
        ),
        _MirrorProbeItem(
          id: 'notices',
          title: 'Live Notices',
          target: 'notice/info.txt',
          state: _ProbeState.pending,
          detail: 'Testing primary & mirror failover…',
        ),
        _MirrorProbeItem(
          id: 'changelog',
          title: 'Release Changelog',
          target: 'changelogs/changelog.txt',
          state: _ProbeState.pending,
          detail: 'Testing primary & mirror failover…',
        ),
        _MirrorProbeItem(
          id: 'myip',
          title: 'WhatIsMyIPAddress (GitHub Pages)',
          target: 'oryvex.top/myip/api/providers.json',
          state: _ProbeState.pending,
          detail: 'Testing GitHub Pages /myip/ catalog…',
        ),
      ];
    });

    final results = await Future.wait<_MirrorProbeItem>(<Future<_MirrorProbeItem>>[
      _probeRepoFile(
        id: 'network_config',
        title: 'Network Config (Endpoints & DNS)',
        path: 'mirror/network-config.json',
        socksPort: socks,
        expectJson: true,
      ),
      _probeRepoFile(
        id: 'astral',
        title: 'Astral Exit Directory',
        path: 'mirror/astral-countries.json',
        socksPort: socks,
        expectJson: true,
      ),
      _probeRepoFile(
        id: 'towix',
        title: 'Towix / Tor Exit Cities',
        path: 'mirror/tor-exits-cities.json',
        socksPort: socks,
        expectJson: true,
      ),
      _probeRepoFile(
        id: 'shard_nodes',
        title: 'SHARD Node Pool',
        path: 'mirror/shard-nodes.txt',
        socksPort: socks,
        expectJson: false,
      ),
      _probeRepoFile(
        id: 'shard_policy',
        title: 'SHARD Cloudflare Edges',
        path: 'mirror/shard-policy.json',
        socksPort: socks,
        expectJson: true,
      ),
      _probeRepoFile(
        id: 'mitm_config',
        title: 'MITM Fronting & DoH Config',
        path: 'mirror/mitm-config.json',
        socksPort: socks,
        expectJson: true,
      ),
      _probeRepoFile(
        id: 'discord_rpc',
        title: 'Discord RPC Realtime Config',
        path: 'mirror/discord-rpc.json',
        socksPort: socks,
        expectJson: true,
      ),
      _probeRepoFile(
        id: 'cf_ip_ranges',
        title: 'Cloudflare IP Scanner Ranges',
        path: 'mirror/cloudflare-ip-ranges.json',
        socksPort: socks,
        expectJson: true,
      ),
      _probeRepoFile(
        id: 'astral_servers',
        title: 'Astral Server Pool',
        path: 'mirror/astral-servers.dat',
        socksPort: socks,
        expectJson: false,
      ),
      _probeRepoFile(
        id: 'maintenance',
        title: 'Maintenance Status',
        path: 'maintenance/maintenance.txt',
        socksPort: socks,
        expectJson: false,
      ),
      _probeRepoFile(
        id: 'notices',
        title: 'Live Notices',
        path: 'notice/info.txt',
        socksPort: socks,
        expectJson: false,
      ),
      _probeRepoFile(
        id: 'changelog',
        title: 'Release Changelog',
        path: 'changelogs/changelog.txt',
        socksPort: socks,
        expectJson: false,
      ),
      _probeMyIp(socksPort: socks),
    ]);

    if (!mounted) return;
    setState(() {
      _items = results;
      _running = false;
    });
  }

  Future<_MirrorProbeItem> _probeRepoFile({
    required String id,
    required String title,
    required String path,
    required int? socksPort,
    required bool expectJson,
  }) async {
    final sw = Stopwatch()..start();
    try {
      final reply = await RepoFetch.fetchFile(
        path,
        ref: 'live',
        bust: DateTime.now().millisecondsSinceEpoch,
        socksPort: socksPort,
      ).timeout(const Duration(seconds: 10), onTimeout: () => null);
      sw.stop();
      if (reply == null || reply.statusCode != 200 || reply.bodyBytes.isEmpty) {
        return _MirrorProbeItem(
          id: id,
          title: title,
          target: path,
          state: _ProbeState.failed,
          detail: 'Unreachable — built-in fallback active',
          latencyMs: sw.elapsedMilliseconds,
        );
      }
      if (expectJson) {
        try {
          final decoded = jsonDecode(utf8.decode(reply.bodyBytes, allowMalformed: true));
          String extra = '';
          if (id == 'network_config' && decoded is Map<String, dynamic>) {
            final schema = decoded['schema'] ?? 1;
            final masque = decoded['masque'];
            final sniCount = masque is Map && masque['sni_list'] is List ? (masque['sni_list'] as List).length : 0;
            extra = sniCount > 0 ? ' · schema v$schema · $sniCount SNIs' : ' · schema v$schema';
          } else if (id == 'discord_rpc' && decoded is Map<String, dynamic>) {
            final r = decoded['retry_seconds'] ?? 3;
            final k = decoded['keepalive_seconds'] ?? 4;
            final s = decoded['presence_sync_seconds'] ?? 5;
            final h = decoded['mirror_refresh_hours'] ?? 2;
            extra = ' · ${r}s/${k}s/${s}s · ${h}h sync';
          } else if (id == 'cf_ip_ranges' && decoded is Map<String, dynamic>) {
            final v4 = decoded['ipv4_cidrs'] is List ? (decoded['ipv4_cidrs'] as List).length : 0;
            final v6 = decoded['ipv6_cidrs'] is List ? (decoded['ipv6_cidrs'] as List).length : 0;
            extra = ' · $v4 IPv4 / $v6 IPv6 CIDRs';
          }
          final kb = (reply.bodyBytes.length / 1024).toStringAsFixed(1);
          return _MirrorProbeItem(
            id: id,
            title: title,
            target: path,
            state: _ProbeState.ok,
            detail: 'HTTP 200 · $kb KB$extra',
            latencyMs: sw.elapsedMilliseconds,
          );
        } on Object {
          return _MirrorProbeItem(
            id: id,
            title: title,
            target: path,
            state: _ProbeState.failed,
            detail: 'Invalid JSON — built-in fallback active',
            latencyMs: sw.elapsedMilliseconds,
          );
        }
      }
      final kb = (reply.bodyBytes.length / 1024).toStringAsFixed(1);
      return _MirrorProbeItem(
        id: id,
        title: title,
        target: path,
        state: _ProbeState.ok,
        detail: 'HTTP 200 · $kb KB',
        latencyMs: sw.elapsedMilliseconds,
      );
    } on Object {
      sw.stop();
      return _MirrorProbeItem(
        id: id,
        title: title,
        target: path,
        state: _ProbeState.failed,
        detail: 'Timeout / blocked — built-in fallback active',
        latencyMs: sw.elapsedMilliseconds,
      );
    }
  }

  Future<_MirrorProbeItem> _probeMyIp({required int? socksPort}) async {
    final sw = Stopwatch()..start();
    try {
      final reply = await HttpsGet.fetchBytes(
        'oryvex.top',
        '/myip/api/providers.json',
        socksPort: socksPort,
        headers: const <String, String>{'Accept': 'application/json'},
        timeout: const Duration(seconds: 8),
      );
      sw.stop();
      if (reply.ok && reply.bodyBytes.isNotEmpty) {
        final decoded = jsonDecode(reply.body);
        final count = decoded is Map && decoded['providers'] is List
            ? (decoded['providers'] as List).length
            : 0;
        return _MirrorProbeItem(
          id: 'myip',
          title: 'WhatIsMyIPAddress (GitHub Pages)',
          target: 'oryvex.top/myip/api/providers.json',
          state: _ProbeState.ok,
          detail: count > 0
              ? 'HTTP ${reply.statusCode} · $count GeoIP providers (GitHub Pages)'
              : 'HTTP ${reply.statusCode} OK (GitHub Pages)',
          latencyMs: sw.elapsedMilliseconds,
        );
      }
      return _MirrorProbeItem(
        id: 'myip',
        title: 'WhatIsMyIPAddress (GitHub Pages)',
        target: 'oryvex.top/myip/api/providers.json',
        state: _ProbeState.failed,
        detail: 'HTTP ${reply.statusCode} — built-in GeoIP list active',
        latencyMs: sw.elapsedMilliseconds,
      );
    } on Object {
      sw.stop();
      return _MirrorProbeItem(
        id: 'myip',
        title: 'WhatIsMyIPAddress (GitHub Pages)',
        target: 'oryvex.top/myip/api/providers.json',
        state: _ProbeState.failed,
        detail: 'Unreachable — built-in GeoIP list active',
        latencyMs: sw.elapsedMilliseconds,
      );
    }
  }

  Future<void> _syncMirrorNow() async {
    if (_syncing) return;
    setState(() => _syncing = true);
    try {
      final results = await Future.wait<bool>(<Future<bool>>[
        NetworkConfigService.refreshInBackground(
          socksPort: _activeSocksPort,
          force: true,
        ),
        widget.controller.discordRpc.refreshMirrorConfig(force: true),
        CloudflareIpRangesService.refreshInBackground(socksPort: _activeSocksPort, force: true),
      ]);
      final ok = results[0] || results[1] || results[2];
      if (!mounted) return;
      if (ok) {
        OxToast.show(
          context,
          'Mirror config synced (v${NetworkConfigService.current.schemaVersion}).',
          kind: OxToastKind.success,
        );
      } else {
        OxToast.show(
          context,
          'Mirror unreachable — using built-in / cached config.',
          kind: OxToastKind.warn,
        );
      }
      setState(() {});
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final okCount = _items.where((e) => e.state == _ProbeState.ok).length;
    final total = _items.length;
    final srcLabel = switch (NetworkConfigService.source) {
      NetworkConfigSource.mirror => 'Active: Mirror (v${NetworkConfigService.current.schemaVersion})',
      NetworkConfigSource.cache => 'Active: Disk Cache (v${NetworkConfigService.current.schemaVersion})',
      NetworkConfigSource.builtin => 'Active: Built-in Fallback',
    };
    final srcColor = switch (NetworkConfigService.source) {
      NetworkConfigSource.mirror => Ox.ok,
      NetworkConfigSource.cache => Ox.link,
      NetworkConfigSource.builtin => Ox.warn,
    };
    final viaLabel = _activeSocksPort != null ? 'Via VPN (:${_activeSocksPort!})' : 'Direct Network';

    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540, maxHeight: 620),
            child: Material(
              color: Ox.card,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: Ox.hairline),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 16, 14),
                    child: Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: Ox.link.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(color: Ox.link.withValues(alpha: 0.32)),
                          ),
                          child: Icon(Icons.cloud_sync_rounded, color: Ox.link, size: 20),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Mirror Test', style: Ox.headline(18, weight: FontWeight.w700)),
                              const SizedBox(height: 2),
                              Text(
                                _running
                                    ? 'Probing $total mirror endpoints ($viaLabel)…'
                                    : '$okCount / $total reachable · $viaLabel',
                                style: Ox.body(12.5, color: Ox.muted),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close',
                          onPressed: () => Navigator.of(context).pop(),
                          icon: Icon(Icons.close_rounded, color: Ox.muted, size: 20),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: srcColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: srcColor.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.verified_outlined, size: 15, color: srcColor),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              srcLabel,
                              style: Ox.body(12.5, weight: FontWeight.w600, color: srcColor),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Divider(height: 1, color: Ox.hairlineSoft),
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
                      itemCount: _items.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (ctx, i) {
                        final item = _items[i];
                        final color = switch (item.state) {
                          _ProbeState.pending => Ox.muted,
                          _ProbeState.ok => Ox.ok,
                          _ProbeState.failed => Ox.warn,
                        };
                        final icon = switch (item.state) {
                          _ProbeState.pending => Icons.hourglass_top_rounded,
                          _ProbeState.ok => Icons.check_circle_outline_rounded,
                          _ProbeState.failed => Icons.warning_amber_rounded,
                        };
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: Ox.field,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Ox.hairlineSoft),
                          ),
                          child: Row(
                            children: [
                              if (item.state == _ProbeState.pending)
                                SizedBox(
                                  width: 17,
                                  height: 17,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Ox.link,
                                  ),
                                )
                              else
                                Icon(icon, size: 18, color: color),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.title,
                                      style: Ox.body(13, weight: FontWeight.w600, color: Ox.text),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${item.target}  ·  ${item.detail}',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: Ox.code(11, color: Ox.muted),
                                    ),
                                  ],
                                ),
                              ),
                              if (item.latencyMs != null) ...[
                                const SizedBox(width: 8),
                                Text(
                                  '${item.latencyMs} ms',
                                  style: Ox.code(11.5, color: color),
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  Divider(height: 1, color: Ox.hairlineSoft),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                    child: Row(
                      children: [
                        Expanded(
                          child: Pressable(
                            onTap: _running ? null : () => unawaited(_runAllProbes()),
                            semanticLabel: 'Re-test all mirror endpoints',
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              decoration: BoxDecoration(
                                color: Ox.field,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Ox.hairline),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.refresh_rounded, size: 16, color: Ox.text),
                                  const SizedBox(width: 6),
                                  Text('Re-test All', style: Ox.body(13, weight: FontWeight.w600)),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Pressable(
                            onTap: _syncing ? null : () => unawaited(_syncMirrorNow()),
                            semanticLabel: 'Force sync mirror configuration now',
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              decoration: BoxDecoration(
                                color: Ox.link,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.cloud_download_outlined, size: 16, color: Colors.white),
                                  const SizedBox(width: 6),
                                  Text(
                                    _syncing ? 'Syncing…' : 'Sync Mirror',
                                    style: Ox.body(13, weight: FontWeight.w600, color: Colors.white),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
