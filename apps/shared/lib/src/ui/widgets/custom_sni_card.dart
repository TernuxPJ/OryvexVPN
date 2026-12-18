import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/controller.dart';
import '../../core/network_config_service.dart';
import '../theme.dart';

/// Compact, theme-harmonized Custom SNI card embedded directly in the Home route card.
/// Works seamlessly for MASQUE/Auto/Gool/MIM (`masqueSni`), Astral (`astralMasqueSni`),
/// SHARD (`shardCustomSni`), and SNI Spoofing (`sniSpoofFakeSni`).
class CustomSniCard extends StatefulWidget {
  const CustomSniCard({super.key, required this.controller});

  final CoreController controller;

  @override
  State<CustomSniCard> createState() => _CustomSniCardState();
}

class _CustomSniCardState extends State<CustomSniCard> {
  late final TextEditingController _sniCtrl;
  String _lastProtocol = '';
  bool _testing = false;
  String? _testResult;
  bool? _testOk;

  @override
  void initState() {
    super.initState();
    _lastProtocol = widget.controller.settings.protocol;
    _sniCtrl = TextEditingController(text: _readCurrentSni());
  }

  @override
  void didUpdateWidget(covariant CustomSniCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final proto = widget.controller.settings.protocol;
    if (proto != _lastProtocol) {
      _lastProtocol = proto;
      final current = _readCurrentSni();
      if (_sniCtrl.text != current) {
        _sniCtrl.text = current;
      }
      _testResult = null;
      _testOk = null;
    }
  }

  @override
  void dispose() {
    _sniCtrl.dispose();
    super.dispose();
  }

  String _readCurrentSni() {
    final s = widget.controller.settings;
    if (s.astralOnly) return s.astralMasqueSni.trim();
    if (s.umbraOnly) return s.umbraMasqueSni.trim();
    if (s.shardOnly) return s.shardCustomSni.trim();
    if (s.mitmOnly) return s.mitmGoogleSni.trim();
    if (s.sniSpoofOnly) return s.sniSpoofAutoSelectSni ? '' : s.sniSpoofFakeSni.trim();
    final v = s.masqueSni.trim();
    return v == 'auto' ? '' : v;
  }

  bool get _isAutoMode {
    final s = widget.controller.settings;
    if (s.astralOnly) return s.astralMasqueSni.trim().isEmpty || s.astralMasqueSni.trim() == 'auto';
    if (s.umbraOnly) return s.umbraMasqueSni.trim().isEmpty || s.umbraMasqueSni.trim() == 'auto';
    if (s.shardOnly) return s.shardCustomSni.trim().isEmpty;
    if (s.mitmOnly) return s.mitmGoogleSni.trim().isEmpty;
    if (s.sniSpoofOnly) return s.sniSpoofAutoSelectSni;
    return s.masqueSni.trim().isEmpty || s.masqueSni.trim() == 'auto';
  }

  void _applySni(String raw) {
    final clean = raw.trim().toLowerCase();
    final c = widget.controller;
    c.updateSettings((x) {
      if (x.astralOnly) {
        x.astralMasqueSni = clean.isEmpty ? 'auto' : clean;
      } else if (x.umbraOnly) {
        x.umbraMasqueSni = clean.isEmpty ? 'chatgpt.com' : clean;
      } else if (x.shardOnly) {
        x.shardCustomSni = clean;
      } else if (x.mitmOnly) {
        x.mitmGoogleSni = clean.isEmpty ? 'www.google.com' : clean;
      } else if (x.sniSpoofOnly) {
        if (clean.isEmpty) {
          x.sniSpoofAutoSelectSni = true;
        } else {
          x.sniSpoofAutoSelectSni = false;
          x.sniSpoofFakeSni = clean;
        }
      } else {
        x.masqueSni = clean.isEmpty ? 'auto' : clean;
      }
    });
    if (_sniCtrl.text != clean) {
      _sniCtrl.text = clean;
    }
    setState(() {
      _testResult = null;
      _testOk = null;
    });
  }

  Future<void> _testTlsSni() async {
    if (_testing) return;
    final snap = NetworkConfigService.current;
    var host = _sniCtrl.text.trim();
    if (host.isEmpty || host == 'auto') {
      host = snap.masqueSniList.isNotEmpty ? snap.masqueSniList.first : snap.masqueDefaultSni;
    }
    setState(() {
      _testing = true;
      _testResult = 'Testing TLS 443 on $host…';
      _testOk = null;
    });

    final sw = Stopwatch()..start();
    SecureSocket? sock;
    try {
      sock = await SecureSocket.connect(
        host,
        443,
        timeout: const Duration(milliseconds: 3500),
        onBadCertificate: (_) => true,
      );
      sw.stop();
      if (!mounted) return;
      setState(() {
        _testing = false;
        _testOk = true;
        _testResult = 'TLS 443 OK · $host · ${sw.elapsedMilliseconds} ms';
      });
    } catch (_) {
      sw.stop();
      if (!mounted) return;
      setState(() {
        _testing = false;
        _testOk = false;
        _testResult = 'Blocked or timed out on $host (${sw.elapsedMilliseconds} ms)';
      });
    } finally {
      try {
        sock?.destroy();
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.controller.settings;
    final snap = NetworkConfigService.current;
    final pool = s.sniSpoofOnly
        ? snap.sniSpoofScanSnis.take(8).toList()
        : snap.masqueSniList.take(8).toList();
    final activeText = _isAutoMode
        ? (s.shardOnly ? 'Auto (Node SNI)' : 'Auto (Mirror Pool)')
        : _readCurrentSni();

    return Container(
      padding: const EdgeInsets.all(13),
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
              Icon(Icons.dns_outlined, size: 16, color: Ox.accentHi),
              const SizedBox(width: 7),
              Expanded(
                child: Text('Custom SNI', style: Ox.body(13.5, weight: FontWeight.w600)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Ox.surfaceBottom,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: Ox.border),
                ),
                child: Text(
                  activeText,
                  style: Ox.code(11, color: _isAutoMode ? Ox.secondary : Ox.accentHi),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _sniCtrl,
                  style: Ox.code(12.5, color: Ox.text),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'Enter custom SNI (e.g. chatgpt.com) or leave blank for Auto',
                    hintStyle: Ox.body(11.5, color: Ox.tertiary),
                    filled: true,
                    fillColor: Ox.field,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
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
                  onSubmitted: _applySni,
                ),
              ),
              const SizedBox(width: 6),
              FilledButton(
                onPressed: () => _applySni(_sniCtrl.text),
                style: FilledButton.styleFrom(
                  backgroundColor: Ox.accent,
                  foregroundColor: Ox.onAccent,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                  minimumSize: Size.zero,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                child: Text('Apply', style: Ox.body(12, weight: FontWeight.w600, color: Ox.onAccent)),
              ),
              const SizedBox(width: 6),
              OutlinedButton(
                onPressed: _testing ? null : _testTlsSni,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
                  minimumSize: Size.zero,
                  side: BorderSide(color: Ox.border),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                child: _testing
                    ? SizedBox(
                        width: 13,
                        height: 13,
                        child: CircularProgressIndicator(strokeWidth: 1.8, color: Ox.accentHi),
                      )
                    : Text('Test', style: Ox.body(12, weight: FontWeight.w600, color: Ox.text)),
              ),
            ],
          ),
          if (_testResult != null) ...[
            const SizedBox(height: 6),
            Text(
              _testResult!,
              style: Ox.body(
                11.5,
                color: _testOk == true
                    ? Ox.ok
                    : (_testOk == false ? Ox.danger : Ox.secondary),
              ),
            ),
          ],
          const SizedBox(height: 9),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _SniChip(
                label: 'Auto',
                selected: _isAutoMode,
                onTap: () => _applySni(''),
              ),
              for (final host in pool)
                _SniChip(
                  label: host,
                  selected: !_isAutoMode && _readCurrentSni().toLowerCase() == host.toLowerCase(),
                  onTap: () => _applySni(host),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SniChip extends StatelessWidget {
  const _SniChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? Ox.accent : Ox.surfaceBottom,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: selected ? Ox.accentHi : Ox.border),
        ),
        child: Text(
          label,
          style: Ox.body(
            11.5,
            weight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? Ox.onAccent : Ox.secondary,
          ),
        ),
      ),
    );
  }
}
