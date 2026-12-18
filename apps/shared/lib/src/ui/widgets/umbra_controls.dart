import 'package:flutter/material.dart';

import '../../core/args.dart';
import '../../core/controller.dart';
import '../../core/settings.dart';
import '../theme.dart';
import 'motion.dart';
import 'section.dart';

/// Inline Umbra (WARP + Tor) connection controls shown inside the Home connection card
/// when Umbra is active. Full Astral-parity controls: outer WARP carrier (Auto / MASQUE /
/// Gool / WireGuard / MIM), chaining mode (WARP → Tor / Tor → WARP / Direct Tor), MASQUE
/// transport (H2 / H3), scan mode, obfuscation (Noize), IP stack, TLS fragmentation,
/// and optional Tor bridges toggle.
class UmbraControls extends StatefulWidget {
  const UmbraControls({super.key, required this.controller});

  final CoreController controller;

  @override
  State<UmbraControls> createState() => _UmbraControlsState();
}

class _UmbraControlsState extends State<UmbraControls> {
  bool _showAdvanced = false;

  static const Map<String, String> _carriers = <String, String>{
    'auto': 'Auto',
    'masque': 'MASQUE',
    'gool': 'Gool',
    'wg': 'WireGuard',
    'mim': 'MIM',
  };

  static const Map<String, String> _modes = <String, String>{
    'chain': 'WARP → Shadow',
    'reverse': 'Shadow → WARP',
    'only': 'Direct Shadow',
  };

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final s = c.settings;
    final mode = s.umbraMode;
    final carrier = s.umbraCarrier;
    final showCarrier = mode != 'only';
    final showMasque = showCarrier && (carrier == 'auto' || usesMasqueCarrier(carrier));

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Ox.field,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Ox.accent.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.blur_circular_rounded, size: 18, color: Ox.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Umbra · Multi-Hop Shadow Tunnel',
                  style: Ox.body(14, weight: FontWeight.w600),
                ),
              ),
              TextButton.icon(
                onPressed: () {
                  c.updateSettings((x) => x.resetUmbraDefaults());
                },
                icon: const Icon(Icons.restart_alt_rounded, size: 15),
                label: Text('Reset', style: Ox.body(12, weight: FontWeight.w500)),
                style: TextButton.styleFrom(
                  foregroundColor: Ox.muted,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            mode == 'chain'
                ? 'Hides your inner shadow relay inside a WARP carrier (MASQUE / Gool / WireGuard / MIM) for stealthy multi-hop routing across 74+ exit countries.'
                : mode == 'reverse'
                    ? 'Routes the outer carrier through the Umbra shadow hop so the edge endpoint never sees your real IP.'
                    : 'Runs the Umbra shadow relay directly with warm-cache instant bootstrap.',
            style: Ox.body(12, color: Ox.muted),
          ),
          const SizedBox(height: 14),
          Text('Tunnel Mode', style: Ox.body(13, weight: FontWeight.w600)),
          const SizedBox(height: 8),
          Segmented(
            options: _modes,
            value: _modes.containsKey(mode) ? mode : 'chain',
            onChanged: (v) => c.updateSettings((x) => x.umbraMode = v),
          ),
          if (showCarrier) ...[
            const SizedBox(height: 14),
            Text('WARP Carrier', style: Ox.body(13, weight: FontWeight.w600)),
            const SizedBox(height: 8),
            ChoicePills(
              options: _carriers,
              value: _carriers.containsKey(carrier) ? carrier : 'auto',
              onChanged: (v) => c.updateSettings((x) => x.umbraCarrier = v),
            ),
          ],
          if (showMasque) ...[
            const SizedBox(height: 14),
            Text('MASQUE Transport', style: Ox.body(13, weight: FontWeight.w600)),
            const SizedBox(height: 8),
            Segmented(
              options: Choices.transports,
              value: s.umbraTransport,
              onChanged: (v) => c.updateSettings((x) => x.umbraTransport = v),
            ),
          ],
          const SizedBox(height: 12),
          InkWell(
            onTap: () => setState(() => _showAdvanced = !_showAdvanced),
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
              child: Row(
                children: [
                  AnimatedRotation(
                    turns: _showAdvanced ? 0.5 : 0.0,
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    child: Icon(
                      Icons.expand_more_rounded,
                      size: 18,
                      color: Ox.accent,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    _showAdvanced ? 'Hide carrier & relay tuning' : 'Show carrier, scan, obfuscation & bridge tuning',
                    style: Ox.body(12.5, weight: FontWeight.w500, color: Ox.accent),
                  ),
                ],
              ),
            ),
          ),
          OxExpand(
            expanded: _showAdvanced,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
            if (showCarrier) ...[
              const SizedBox(height: 12),
              Text('Gateway Scan', style: Ox.body(13, weight: FontWeight.w600)),
              const SizedBox(height: 8),
              ChoicePills(
                options: Choices.scans,
                value: s.umbraScan,
                onChanged: (v) => c.updateSettings((x) => x.umbraScan = v),
              ),
              const SizedBox(height: 12),
              Text('Obfuscation (Noize)', style: Ox.body(13, weight: FontWeight.w600)),
              const SizedBox(height: 8),
              ChoicePills(
                options: Choices.noizes,
                value: s.umbraNoize,
                onChanged: (v) => c.updateSettings((x) => x.umbraNoize = v),
              ),
              const SizedBox(height: 12),
              Text('IP Stack', style: Ox.body(13, weight: FontWeight.w600)),
              const SizedBox(height: 8),
              Segmented(
                options: Choices.ips,
                value: s.umbraIp,
                onChanged: (v) => c.updateSettings((x) => x.umbraIp = v),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Force Bridge Relays inside Umbra', style: Ox.body(13, weight: FontWeight.w500)),
                      const SizedBox(height: 2),
                      Text(
                        'Off by default in WARP → Shadow mode (faster); turn on only if direct shadow relays are filtered.',
                        style: Ox.body(11.5, color: Ox.muted),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: s.umbraUseBridges,
                  onChanged: (v) => c.updateSettings((x) => x.umbraUseBridges = v),
                ),
              ],
            ),
          ],
            ),
          ),
        ],
      ),
    );
  }
}
