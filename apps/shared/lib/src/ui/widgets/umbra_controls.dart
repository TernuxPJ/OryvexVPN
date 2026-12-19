import 'package:flutter/material.dart';

import '../../core/args.dart';
import '../../core/controller.dart';
import '../../core/settings.dart';
import '../theme.dart';
import 'motion.dart';
import 'section.dart';

/// Inline Umbra connection controls shown inside the Home connection card and Settings
/// when Umbra is active: outer carrier (Auto / MASQUE / Gool / WireGuard / MIM), MASQUE
/// transport (H2 / H3), gateway scan mode, obfuscation (Noize), IP stack, and optional
/// bridge relays toggle.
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

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final s = c.settings;
    final carrier = s.umbraCarrier;
    final showMasque = carrier == 'auto' || usesMasqueCarrier(carrier);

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
            'Encapsulates an encrypted multi-hop shadow circuit inside your selected outer carrier (MASQUE / Gool / WireGuard / MIM) across 74+ exit countries.',
            style: Ox.body(12, color: Ox.muted),
          ),
          const SizedBox(height: 14),
          Text('Outer Carrier', style: Ox.body(13, weight: FontWeight.w600)),
          const SizedBox(height: 8),
          ChoicePills(
            options: _carriers,
            value: _carriers.containsKey(carrier) ? carrier : 'auto',
            onChanged: (v) => c.updateSettings((x) => x.umbraCarrier = v),
          ),
          OxExpand(
            expanded: showMasque,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 14),
                Text('MASQUE Transport', style: Ox.body(13, weight: FontWeight.w600)),
                const SizedBox(height: 8),
                Segmented(
                  options: Choices.transports,
                  value: s.umbraTransport,
                  onChanged: (v) => c.updateSettings((x) => x.umbraTransport = v),
                ),
              ],
            ),
          ),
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
                    duration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 220),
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
                        'Off by default for maximum speed; turn on only if direct shadow relays are filtered.',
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
