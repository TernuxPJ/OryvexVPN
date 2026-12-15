import 'package:flutter/material.dart';

import '../../core/controller.dart';
import '../../core/settings.dart';
import '../theme.dart';
import 'ox_toast.dart';
import 'section.dart';

/// Interactive controls and live anti-poisoning telemetry
/// shown on the Connect screen when the Bypass connection route is selected.
class BypassControls extends StatelessWidget {
  const BypassControls({super.key, required this.controller});

  final CoreController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final s = c.settings;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Bypass profile', style: Ox.body(15, weight: FontWeight.w500)),
        const SizedBox(height: 10),
        Segmented(
          options: Choices.bypassProfiles,
          value: s.bypassProfile,
          onChanged: (v) => c.updateSettings((x) => x.bypassProfile = v),
        ),
        const SizedBox(height: 8),
        Text(
          Choices.bypassProfileHints[s.bypassProfile] ?? '',
          style: Ox.body(12.5, color: Ox.secondary),
        ),
        const SizedBox(height: 16),
        Text('QUIC / UDP handling', style: Ox.body(15, weight: FontWeight.w500)),
        const SizedBox(height: 10),
        Segmented(
          options: Choices.bypassQuicModes,
          value: s.bypassQuicMode,
          onChanged: (v) => c.updateSettings((x) {
            x.bypassQuicMode = v;
            x.bypassDropQuic = v == 'drop';
          }),
        ),
        const SizedBox(height: 8),
        Text(
          Choices.bypassQuicModeHints[s.bypassQuicMode] ?? '',
          style: Ox.body(12.5, color: Ox.secondary),
        ),
        const SizedBox(height: 12),
        SwitchRow(
          title: 'Strict encrypted DNS',
          subtitle: 'DoH forwarder only — zero plaintext DNS fallback.',
          value: s.bypassDnsStrict,
          onChanged: (v) => c.updateSettings((x) => x.bypassDnsStrict = v),
        ),
        const SizedBox(height: 12),
        // Live Anti-Poisoning & Strategy Cache Telemetry Card
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Ox.tileHi,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Ox.hairline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.shield_outlined, size: 16, color: Ox.link),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Bypass telemetry',
                      style: Ox.body(13.5, weight: FontWeight.w600),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  TextButton(
                    onPressed: () async {
                      await c.resetBypassCache();
                      if (context.mounted) {
                        OxToast.show(context, 'Learned strategy cache cleared.');
                      }
                    },
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      'Reset cache',
                      style: Ox.body(12, color: Ox.link, weight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  _StatChip(
                    label: 'Poisoned DNS blocked',
                    value: '${c.bypassPoisonedBlocked}',
                    accent: c.bypassPoisonedBlocked > 0 ? Ox.ok : Ox.secondary,
                  ),
                  _StatChip(
                    label: 'Cached strategies',
                    value: '${c.bypassCachedStrategies}',
                    accent: Ox.link,
                  ),
                  if (c.bypassDohMs > 0)
                    _StatChip(
                      label: 'DoH race',
                      value: '${c.bypassDohMs} ms',
                      accent: Ox.ok,
                    ),
                  if (s.bypassStrategy.isNotEmpty)
                    _StatChip(
                      label: 'Strategy',
                      value: s.bypassStrategy,
                      accent: Ox.link,
                    ),
                  if (s.bypassUpstreamProxy.isNotEmpty)
                    _StatChip(
                      label: 'Upstream',
                      value: 'On',
                      accent: Ox.ok,
                    ),
                  if (s.bypassFallbackProxy.isNotEmpty)
                    _StatChip(
                      label: 'Fallback',
                      value: 'Ready',
                      accent: Ox.ok,
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StatChip extends StatelessWidget {
  const _StatChip({
    required this.label,
    required this.value,
    required this.accent,
  });

  final String label;
  final String value;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Ox.field,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Ox.hairlineSoft),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$label: ',
            style: Ox.body(12, color: Ox.secondary),
          ),
          Text(
            value,
            style: TextStyle(
              fontFamily: Ox.mono,
              fontFamilyFallback: Ox.monoFallback,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: accent,
            ),
          ),
        ],
      ),
    );
  }
}
