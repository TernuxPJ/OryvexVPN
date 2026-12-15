import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/controller.dart';
import '../../core/network_config_service.dart';
import '../../core/shard_engine.dart';
import '../theme.dart';
import 'section.dart';

/// Inline SHARD connection controls shown inside the Home connection card when Shard is active.
class ShardControls extends StatefulWidget {
  const ShardControls({super.key, required this.controller});

  final CoreController controller;

  @override
  State<ShardControls> createState() => _ShardControlsState();
}

class _ShardControlsState extends State<ShardControls> {
  late final TextEditingController _cfIpCtrl;
  ShardPoolInfo _info = ShardEngine.currentInfo;
  bool _syncing = false;
  String? _statusMsg;

  static const Map<String, String> _raceModes = <String, String>{
    '12': 'Fast (12)',
    '24': 'Balanced (24)',
    '36': 'Deep (36)',
  };

  @override
  void initState() {
    super.initState();
    _cfIpCtrl = TextEditingController(text: widget.controller.settings.shardCustomCfIp);
    unawaited(_syncPool(force: false));
  }

  @override
  void dispose() {
    _cfIpCtrl.dispose();
    super.dispose();
  }

  Future<String> _cacheDir() async {
    final base = Directory.systemTemp.path;
    return '$base${Platform.pathSeparator}oryvex_shard_cache';
  }

  Future<void> _syncPool({required bool force}) async {
    if (_syncing) return;
    setState(() {
      _syncing = true;
      if (force) _statusMsg = null;
    });
    final c = widget.controller;
    final socks = c.state == CoreState.connected ? c.settings.socksPort : null;
    final info = await ShardEngine.syncMirrorPool(
      cacheDir: await _cacheDir(),
      customCfIp: c.settings.shardCustomCfIp,
      socksPort: socks,
      force: force,
    );
    if (!mounted) return;
    setState(() {
      _info = info;
      _syncing = false;
      if (force) {
        _statusMsg = info.nodeCount > 0
            ? 'Synced ${info.nodeCount} nodes · ${info.pathCount} routes'
            : 'Using built-in edge pool — mirror will sync on next cycle';
      }
    });
  }

  Future<void> _rotateRoute() async {
    ShardEngine.advanceRotation();
    final c = widget.controller;
    setState(() {
      _statusMsg = 'Rotated to candidate offset #${ShardEngine.rotationOffset}';
    });
    if (c.state == CoreState.connected || c.state == CoreState.connecting) {
      await c.reconnect();
    }
  }

  void _setCfIp(String ip) {
    final clean = ip.trim();
    _cfIpCtrl.text = clean;
    widget.controller.updateSettings((x) => x.shardCustomCfIp = clean);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final s = c.settings;
    final poolLabel = _info.nodeCount > 0
        ? '${_info.nodeCount} nodes · ${_info.pathCount} routes'
        : 'Mirror + Built-in pool ready';
    final winner = ShardEngine.lastWinnerSummary;
    final quickEdges = NetworkConfigService.current.shardDefaultEdges.take(5).toList();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Ox.surfaceTop,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Ox.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.hub_rounded, size: 17, color: Ox.accentHi),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('SHARD · Auto Xray + Cloudflare Edge', style: Ox.body(13.5, weight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(
                      winner.isNotEmpty ? '$poolLabel · $winner' : poolLabel,
                      style: Ox.body(11.5, color: Ox.secondary),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: _syncing ? null : () => _syncPool(force: true),
                icon: _syncing
                    ? SizedBox(
                        width: 13,
                        height: 13,
                        child: CircularProgressIndicator(strokeWidth: 1.8, color: Ox.accentHi),
                      )
                    : Icon(Icons.sync_rounded, size: 15, color: Ox.accentHi),
                label: Text(_syncing ? 'Syncing' : 'Sync Pool', style: Ox.body(12, weight: FontWeight.w600, color: Ox.accentHi)),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
          if (_statusMsg != null) ...[
            const SizedBox(height: 6),
            Text(_statusMsg!, style: Ox.body(11.5, color: Ox.accentHi)),
          ],
          const SizedBox(height: 12),
          Text('Parallel Race Width', style: Ox.body(12.5, weight: FontWeight.w600)),
          const SizedBox(height: 6),
          Segmented(
            options: _raceModes,
            value: _raceModes.containsKey('${s.shardRaceWidth}') ? '${s.shardRaceWidth}' : '24',
            onChanged: (v) => c.updateSettings((x) => x.shardRaceWidth = int.tryParse(v) ?? 24),
          ),
          const SizedBox(height: 10),
          _ShardSwitchRow(
            title: 'Smart Split + TLS Fragment',
            subtitle: 'Direct Iran (.ir / geoip:ir), proxy blocked sites, TLS fragment other HTTPS',
            value: s.shardSmartSplit,
            onChanged: (v) => c.updateSettings((x) => x.shardSmartSplit = v),
          ),
          const SizedBox(height: 8),
          _ShardSwitchRow(
            title: 'Rotate Edge IP on Reconnect',
            subtitle: 'Cycle through fresh Cloudflare edge routes automatically',
            value: s.shardRotateIp,
            onChanged: (v) => c.updateSettings((x) => x.shardRotateIp = v),
          ),
          const SizedBox(height: 8),
          _ShardSwitchRow(
            title: 'VLESS Mux (XUDP)',
            subtitle: 'Multiplex concurrent streams over one TLS connection for lower handshake overhead',
            value: s.shardMux,
            onChanged: (v) => c.updateSettings((x) => x.shardMux = v),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _cfIpCtrl,
                  style: Ox.code(12.5, color: Ox.text),
                  decoration: InputDecoration(
                    isDense: true,
                    labelText: 'Custom Cloudflare IP / Host (optional)',
                    labelStyle: Ox.body(11.5, color: Ox.secondary),
                    hintText: 'e.g. 104.21.70.21',
                    hintStyle: Ox.code(12, color: Ox.tertiary),
                    filled: true,
                    fillColor: Ox.field,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: Ox.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: Ox.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: Ox.accentHi),
                    ),
                  ),
                  onChanged: (val) => c.updateSettings((x) => x.shardCustomCfIp = val.trim()),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: _rotateRoute,
                icon: Icon(Icons.shuffle_rounded, size: 15, color: Ox.accentHi),
                label: Text('Rotate', style: Ox.body(12.5, weight: FontWeight.w600, color: Ox.text)),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  side: BorderSide(color: Ox.border),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _EdgeChip(
                label: 'Auto Pool',
                selected: s.shardCustomCfIp.trim().isEmpty,
                onTap: () => _setCfIp(''),
              ),
              for (final ip in quickEdges)
                _EdgeChip(
                  label: ip,
                  selected: s.shardCustomCfIp.trim() == ip,
                  onTap: () => _setCfIp(ip),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EdgeChip extends StatelessWidget {
  const _EdgeChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? Ox.accent : Ox.surfaceBottom,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: selected ? Ox.accentHi : Ox.border),
        ),
        child: Text(
          label,
          style: Ox.code(11, color: selected ? Ox.onAccent : Ox.secondary),
        ),
      ),
    );
  }
}

class _ShardSwitchRow extends StatelessWidget {
  const _ShardSwitchRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: Ox.surfaceBottom,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Ox.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Ox.body(12.5, weight: FontWeight.w600)),
                const SizedBox(height: 1),
                Text(subtitle, style: Ox.body(11, color: Ox.secondary)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Switch.adaptive(
            value: value,
            activeColor: Ox.accent,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}
