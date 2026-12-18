import 'dart:async';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/android_backend.dart';
import '../core/backend.dart';
import '../core/controller.dart';
import '../core/remote_share_controller.dart';
import '../core/remote_share_settings.dart';
import '../core/dns_engine.dart';
import '../core/xray_engine.dart';
import '../core/astral_engine.dart';
import '../core/network_config_service.dart';
import '../core/platform_links.dart';
import '../core/settings.dart';
import '../core/update_check.dart';
import '../core/update_service.dart';
import 'theme.dart';
import 'widgets/brand.dart';
import '../core/veylo_engine.dart';
import 'widgets/veylo_controls.dart';
import 'widgets/astral_controls.dart';
import 'widgets/umbra_controls.dart';
import 'widgets/mitm_controls.dart';
import 'widgets/changelogs_dialog.dart';
import 'widgets/cloudflare_relay_setup.dart';
import 'widgets/oryvex_relay_modal.dart';
import 'widgets/motion.dart';
import 'widgets/ox_toast.dart';
import 'widgets/rich_markdown_text.dart';
import 'widgets/route_about.dart';
import 'widgets/section.dart';
import 'widgets/tor_exit_picker.dart';

enum _SettingsCategory {
  all('All', 'Every setting organized by topic', Icons.grid_view_rounded),
  general('General', 'Appearance, launch & window behavior', Icons.widgets_outlined),
  permissions('Permissions', 'VPN, notifications, battery & admin/root access', Icons.verified_user_outlined),
  whitelist('Whitelist', 'Direct .ir & custom domain/IP bypass for all connections', Icons.alt_route_rounded),
  oryvexRelay('OryvexVPN Relay', 'Optional global relay for heavily filtered networks', Icons.cell_tower_rounded),
  towix('Towix', 'Exit location, Strict mode, fastest exit & personal relay', Icons.public_rounded),
  tunnel('Tunnel', 'WG · MASQUE · Gool protocol, carrier, scan & obfuscation', Icons.bolt_rounded),
  bypass('DPI Bypass', 'Encrypted DNS, bypass profile, QUIC & strategy cache', Icons.shield_outlined),
  fox('Fox', 'Fox connection & personal Cloudflare relay', Icons.cloud_outlined),
  xray('Xray', 'VLESS/VMess/Trojan routing, DoH, MTU, Mux & Fragment', Icons.hub_rounded),
  astral('Astral', 'Astral Core carrier (WG/MASQUE/Gool/MIM), SNI, fragment & countries', Icons.auto_awesome_rounded),
  umbra('Umbra', 'Multi-hop shadow carrier, transport, custom SNI, bridges & exit tuning', Icons.blur_on_rounded),
  remoteShare('Remote Share', 'Auto-Stop timer (5m–11h 45m), max users, bandwidth, quota & tunnel protocol', Icons.cast_connected_rounded),
  mitm('MITM', 'Domain Fronting Root CA certificate, DoH, clean Google IPs & fronting SNIs', Icons.shield_rounded),
  sniSpoof('SNI Spoofing', 'Fake TLS ClientHello injection, SNI pool, timing & Xray chain', Icons.security_rounded),
  proxyVpn('Proxy & VPN', 'Local ports, Android VPN & system proxy', Icons.lan_rounded),
  discordRpc('Discord RPC', 'Rich Presence status, reconnect & activity privacy', Icons.headset_mic_rounded),
  advanced('Advanced', 'Peer override, tunnel DNS & logs', Icons.code_rounded),
  system('System', 'Changelogs, updates & about OryvexVPN', Icons.info_outline_rounded);

  const _SettingsCategory(this.label, this.subtitle, this.icon);
  final String label;
  final String subtitle;
  final IconData icon;
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.controller, this.updates, this.remoteShare});

  final CoreController controller;
  final UpdateService? updates;
  final RemoteShareController? remoteShare;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  _SettingsCategory _category = _SettingsCategory.all;
  double _categoryDir = 1.0;
  final ScrollController _scroll = ScrollController();

  void _selectCategory(_SettingsCategory next) {
    if (next == _category) return;
    setState(() {
      _categoryDir = next.index >= _category.index ? 1.0 : -1.0;
      _category = next;
    });
    if (_scroll.hasClients && _scroll.offset > 60) {
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final c = widget.controller;
        final s = c.settings;
        void set(void Function(CoreSettings x) edit) => c.updateSettings(edit);
        int port(String v, int fallback) {
          final p = int.tryParse(v.trim());
          return p != null && p > 0 && p < 65536 ? p : fallback;
        }

        int boundedInt(String v, int fallback, int minV, int maxV) {
          final n = int.tryParse(v.trim());
          return n != null ? n.clamp(minV, maxV) : fallback;
        }

        bool show(_SettingsCategory cat) => _category == _SettingsCategory.all || _category == cat;

        final activeThemePreset = Ox.presetById(s.accentTheme);
        final appearanceSection = OxSection(
          title: 'Appearance & Dark Themes',
          icon: Icons.palette_outlined,
          footer: 'Always Dark Obsidian canvas with 20 selectable accent color palettes (${activeThemePreset.name}).',
          children: [
            SwitchRow(
              title: 'Reduce animations (Low CPU / GPU)',
              subtitle: s.reduceAnimations
                  ? 'Instant page switches with zero animation overhead for older GPUs and CPUs.'
                  : 'Lightweight 2D slide & fade transitions active; enable for instant zero-GPU mode.',
              value: s.reduceAnimations,
              onChanged: (v) {
                Ox.reducedMotionOverride = v;
                set((x) => x.reduceAnimations = v);
              },
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final compact = constraints.maxWidth < 460;
                  final cols = compact ? 2 : (constraints.maxWidth < 720 ? 3 : 4);
                  final tileW = ((constraints.maxWidth - (cols - 1) * 8) / cols).floorToDouble();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final p in Ox.accentPresets)
                            InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () {
                                Ox.applyAccentTheme(p.id);
                                c.updateSettings((x) => x.accentTheme = p.id);
                              },
                              child: Container(
                                width: tileW,
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                                decoration: BoxDecoration(
                                  color: activeThemePreset.id == p.id
                                      ? p.primary.withValues(alpha: 0.16)
                                      : Ox.field,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: activeThemePreset.id == p.id ? p.primary : Ox.hairlineSoft,
                                    width: activeThemePreset.id == p.id ? 1.5 : 1.0,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 18,
                                      height: 18,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        gradient: LinearGradient(colors: [p.hi, p.primary]),
                                        border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
                                      ),
                                      child: activeThemePreset.id == p.id
                                          ? Icon(Icons.check_rounded, size: 12, color: Colors.white)
                                          : null,
                                    ),
                                    const SizedBox(width: 7),
                                    Expanded(
                                      child: Text(
                                        p.name.replaceAll(' & Black', ''),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Ox.body(12, weight: FontWeight.w600, color: Ox.text),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton.icon(
                          onPressed: () => c.updateSettings((x) => x.onboardingDone = false),
                          icon: Icon(Icons.auto_awesome_rounded, size: 16, color: activeThemePreset.hi),
                          label: Text(
                            'Run Initial Setup Wizard',
                            style: Ox.body(13, weight: FontWeight.w600, color: activeThemePreset.hi),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: activeThemePreset.primary.withValues(alpha: 0.5)),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        );

        final generalSection = OxSection(
          title: 'App behavior',
          icon: Icons.widgets_outlined,
          children: [
            SwitchRow(
              title: 'Connect on launch',
              subtitle: 'Connect automatically when OryvexVPN starts.',
              value: s.autoConnect,
              onChanged: (v) => set((x) => x.autoConnect = v),
            ),
            SwitchRow(
              title: 'Automatic reconnect',
              subtitle: 'Retry the connection up to five times if the tunnel drops.',
              value: s.autoReconnect,
              onChanged: (v) => set((x) => x.autoReconnect = v),
            ),
            if (Platform.isWindows) ...[
              SwitchRow(
                title: 'Launch at Windows sign-in',
                subtitle: 'Start OryvexVPN when you sign in to Windows.',
                value: s.launchAtStartup,
                onChanged: (v) => set((x) => x.launchAtStartup = v),
              ),
              if (s.launchAtStartup)
                SwitchRow(
                  title: 'Start minimized to the system tray',
                  subtitle: 'Keep the window hidden when OryvexVPN starts at sign-in.',
                  value: s.startInTray,
                  onChanged: (v) => set((x) => x.startInTray = v),
                ),
              ChoiceRow(
                label: 'When closing the window',
                options: Choices.closeActions,
                value: s.closeAction,
                hint: Choices.closeActionHints[s.closeAction],
                onChanged: (v) => set((x) => x.closeAction = v),
              ),
            ],
          ],
        );

        final connectionSection = OxSection(
          title: 'Route & protocol',
          icon: Icons.alt_route_rounded,
          footer: 'Connection changes take effect the next time you connect.',
          children: [
            ChoiceRow(
              label: 'Protocol',
              icons: protocolIcons,
              options: Choices.protocols,
              value: s.protocol,
              hint: Choices.protocolHints[s.protocol],
              onChanged: (v) => set((x) => x.protocol = v),
            ),
            NavRow(
              title: 'About this connection',
              value: 'How ${Choices.protocols[s.protocol] ?? 'it'} works',
              icon: Icons.info_outline_rounded,
              onTap: () => showRouteAbout(context, s.protocol),
            ),
          ],
        );

        final tunnelEnginesSection = OxSection(
          title: 'Tunnel engines (WG · MASQUE · Gool)',
          icon: Icons.tune_rounded,
          footer: 'Applies to Auto, WireGuard, MASQUE, MASQUE², and Gool connections (Nearest Cloudflare Anycast).',
          children: [
            ChoiceRow(
              label: 'MASQUE carrier',
              segmented: true,
              options: Choices.transports,
              value: s.transport,
              hint: Choices.transportHints[s.transport],
              onChanged: (v) => set((x) => x.transport = v),
            ),
            ChoiceRow(
              label: 'UDP opener (HTTP/3)',
              segmented: true,
              options: Choices.openers,
              value: s.masqueOpener,
              hint: Choices.openerHints[s.masqueOpener],
              onChanged: (v) => set((x) => x.masqueOpener = v),
            ),
            FieldRow(
              label: 'MASQUE SNI (auto = Mirror pool)',
              hint: 'auto (or comma-separated list e.g. www.cloudflare.com)',
              value: s.masqueSni,
              mono: true,
              onChanged: (v) => set((x) => x.masqueSni = v.trim().isEmpty ? 'auto' : v.trim()),
            ),
            _MasqueSniPresetRow(
              selected: s.masqueSni.trim().toLowerCase(),
              controller: c,
              includeAuto: true,
              onSelected: (host) {
                FocusScope.of(context).unfocus();
                set((x) => x.masqueSni = host);
              },
            ),
            ChoiceRow(
              label: 'Endpoint scan',
              options: Choices.scans,
              value: s.scan,
              hint: Choices.scanHints[s.scan],
              onChanged: (v) => set((x) => x.scan = v),
            ),
            ChoiceRow(
              label: 'Obfuscation',
              options: Choices.noizes,
              value: s.noize,
              hint: 'Try GFW or Aggressive when the default route is blocked or unreliable.',
              onChanged: (v) => set((x) => x.noize = v),
            ),
            ChoiceRow(
              label: 'IP version',
              segmented: true,
              options: Choices.ips,
              value: s.ip,
              onChanged: (v) => set((x) => x.ip = v),
            ),
            SwitchRow(
              title: 'Fragment the TLS ClientHello',
              subtitle: 'Splits initial ClientHello bytes on HTTP/2 and WARP API calls to defeat SNI resets.',
              value: s.fragment,
              onChanged: (v) => set((x) => x.fragment = v),
            ),
            if (s.fragment) ...[
              FieldRow(
                label: 'TLS fragment chunk size (bytes)',
                hint: '8-16 (default)',
                value: s.fragmentSize,
                mono: true,
                onChanged: (v) => set((x) => x.fragmentSize = v.trim().isEmpty ? '8-16' : v.trim()),
              ),
              FieldRow(
                label: 'TLS fragment delay (ms)',
                hint: '2-10 (default)',
                value: s.fragmentDelay,
                mono: true,
                onChanged: (v) => set((x) => x.fragmentDelay = v.trim().isEmpty ? '2-10' : v.trim()),
              ),
            ],
            SwitchRow(
              title: 'Prefer the last working gateway',
              subtitle: 'Try the most recently successful gateway, SNI, and opener first.',
              value: s.quickReconnect,
              onChanged: (v) => set((x) => x.quickReconnect = v),
            ),
            FieldRow(
              label: 'WireGuard keepalive (seconds)',
              hint: '5 (default, 1–120)',
              value: '${s.wgKeepalive}',
              number: true,
              onChanged: (v) => set((x) => x.wgKeepalive = boundedInt(v, 5, 1, 120)),
            ),
            SwitchRow(
              title: 'Auto-retry obfuscation profiles',
              subtitle: 'Automatically try alternative noise profiles during WireGuard/Gool endpoint scans.',
              value: s.wgProfileRetry,
              onChanged: (v) => set((x) => x.wgProfileRetry = v),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('WARP Key (Auto + Manual)', style: Ox.body(14, weight: FontWeight.w600)),
                        const SizedBox(height: 2),
                        Text(
                          'Auto-generated for every WARP connection. Use this to manually generate a fresh WARP key.',
                          style: Ox.body(12, color: Ox.secondary),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final msg = await c.regenerateWarpKey();
                      if (!context.mounted) return;
                      OxToast.show(context, msg);
                    },
                    icon: const Icon(Icons.key_rounded, size: 16),
                    label: const Text('Regenerate'),
                  ),
                ],
              ),
            ),
          ],
        );

        final tlsEchSection = OxSection(
          title: 'TLS Fingerprint & ECH (Chrome Emulation)',
          icon: Icons.enhanced_encryption_outlined,
          footer: 'BoringSSL Chrome TLS fingerprint tuning for MASQUE handshakes and WARP API calls. Defaults match modern Chrome.',
          children: [
            ChoiceRow(
              label: 'Encrypted Client Hello (ECH)',
              segmented: true,
              options: Choices.echModes,
              value: s.echMode,
              hint: Choices.echModeHints[s.echMode],
              onChanged: (v) => set((x) => x.echMode = v),
            ),
            if (s.echMode == 'custom')
              FieldRow(
                label: 'Custom ECH Config (Base64)',
                hint: 'Base64-encoded ECHConfigList',
                value: s.echConfigBase64,
                mono: true,
                onChanged: (v) => set((x) => x.echConfigBase64 = v.trim()),
              ),
            if (s.echMode == 'auto') ...[
              FieldRow(
                label: 'ECH domain (optional)',
                hint: 'cloudflare-ech.com (default)',
                value: s.echDomain,
                mono: true,
                onChanged: (v) => set((x) => x.echDomain = v.trim()),
              ),
              FieldRow(
                label: 'ECH resolver / DoH URL (optional)',
                hint: 'udp://1.1.1.1 or https://dns.google/dns-query',
                value: s.echDns,
                mono: true,
                onChanged: (v) => set((x) => x.echDns = v.trim()),
              ),
            ],
            SwitchRow(
              title: 'Send GREASE ECH extension',
              subtitle: 'Offer a GREASE ECH extension when no ECH key is active (Chrome/Firefox style).',
              value: s.echGrease,
              onChanged: (v) => set((x) => x.echGrease = v),
            ),
            ChoiceRow(
              label: 'Certificate compression',
              options: Choices.tlsCertCompressions,
              value: s.tlsCertCompression,
              onChanged: (v) => set((x) => x.tlsCertCompression = v),
            ),
            ChoiceRow(
              label: 'ALPS extension (h2 / h3)',
              segmented: true,
              options: Choices.tlsAlpsModes,
              value: s.tlsAlps,
              onChanged: (v) => set((x) => x.tlsAlps = v),
            ),
            SwitchRow(
              title: 'TLS GREASE values (RFC 8701)',
              subtitle: 'Recommended ON: mimics Chrome GREASE in ciphers, extensions, and key shares.',
              value: s.tlsGrease,
              onChanged: (v) => set((x) => x.tlsGrease = v),
            ),
            SwitchRow(
              title: 'GREASE signature algorithms',
              subtitle: 'Place a GREASE entry first among signature algorithms.',
              value: s.tlsGreaseSigalgs,
              onChanged: (v) => set((x) => x.tlsGreaseSigalgs = v),
            ),
            SwitchRow(
              title: 'TLS extension permutation',
              subtitle: 'Recommended ON: randomize TLS extension order per handshake like Chrome.',
              value: s.tlsExtPermutation,
              onChanged: (v) => set((x) => x.tlsExtPermutation = v),
            ),
            SwitchRow(
              title: 'OCSP stapling (status_request)',
              subtitle: 'Recommended ON: matches Chrome ClientHello extensions.',
              value: s.tlsOcspStapling,
              onChanged: (v) => set((x) => x.tlsOcspStapling = v),
            ),
            SwitchRow(
              title: 'Signed Certificate Timestamp (SCT)',
              subtitle: 'Recommended ON: matches Chrome ClientHello extensions.',
              value: s.tlsSct,
              onChanged: (v) => set((x) => x.tlsSct = v),
            ),
            SwitchRow(
              title: 'TLS session ticket',
              subtitle: 'Recommended ON: enables session resumption like Chrome.',
              value: s.tlsSessionTicket,
              onChanged: (v) => set((x) => x.tlsSessionTicket = v),
            ),
            FieldRow(
              label: 'TLS groups override (optional)',
              hint: 'P-256:X25519:P-384 (default)',
              value: s.tlsGroups,
              mono: true,
              onChanged: (v) => set((x) => x.tlsGroups = v.trim()),
            ),
            FieldRow(
              label: 'TLS 1.3 ciphers override (optional)',
              hint: 'TLS_AES_128_GCM_SHA256:TLS_CHACHA20_POLY1305_SHA256',
              value: s.tls13Ciphers,
              mono: true,
              onChanged: (v) => set((x) => x.tls13Ciphers = v.trim()),
            ),
            FieldRow(
              label: 'TLS 1.2 ciphers override (optional)',
              hint: 'Chrome default when empty',
              value: s.tlsCiphers,
              mono: true,
              onChanged: (v) => set((x) => x.tlsCiphers = v.trim()),
            ),
            FieldRow(
              label: 'TLS server padding bytes (0 = off)',
              hint: '0 (default; Chrome uses 6000)',
              value: '${s.tlsServerPadding}',
              number: true,
              onChanged: (v) => set((x) => x.tlsServerPadding = boundedInt(v, 0, 0, 65535)),
            ),
          ],
        );

        final tunnelRoutingSection = OxSection(
          title: 'Validation, Multi-Hop & Upstream',
          icon: Icons.hub_outlined,
          footer: 'Fine-tune tunnel health verification, timeouts, upstream proxy chaining, and custom Gool/MASQUE² hop endpoints.',
          children: [
            SwitchRow(
              title: 'End-to-end data-plane validation',
              subtitle: 'Recommended ON: verifies real traffic flows through the tunnel before marking Ready.',
              value: s.dataCheck,
              onChanged: (v) => set((x) => x.dataCheck = v),
            ),
            FieldRow(
              label: 'Validation timeout (seconds)',
              hint: '10 (default, 3–60)',
              value: '${s.validateSecs}',
              number: true,
              onChanged: (v) => set((x) => x.validateSecs = boundedInt(v, 10, 3, 60)),
            ),
            FieldRow(
              label: 'Startup deadline (seconds)',
              hint: '30 (default, 10–180)',
              value: '${s.startupSecs}',
              number: true,
              onChanged: (v) => set((x) => x.startupSecs = boundedInt(v, 30, 10, 180)),
            ),
            FieldRow(
              label: 'Reconnect delay (seconds)',
              hint: '2 (default, 1–30)',
              value: '${s.reconnectSecs}',
              number: true,
              onChanged: (v) => set((x) => x.reconnectSecs = boundedInt(v, 2, 1, 30)),
            ),
            FieldRow(
              label: 'Upstream proxy URL (optional)',
              hint: 'socks5://127.0.0.1:1080 or http://user:pass@host:8080',
              value: s.upstreamProxy,
              mono: true,
              onChanged: (v) => set((x) => x.upstreamProxy = v.trim()),
            ),
            FieldRow(
              label: 'HTTP/2 peer override (ip:port)',
              hint: 'Optional forced peer for HTTP/2 MASQUE',
              value: s.h2Peer,
              mono: true,
              onChanged: (v) => set((x) => x.h2Peer = v.trim()),
            ),
            SwitchRow(
              title: 'Classic Gool (WireGuard-in-WireGuard)',
              subtitle: 'Off by default (uses WireGuard-in-MASQUE). Turn on for legacy nested WireGuard.',
              value: s.goolClassic,
              onChanged: (v) => set((x) => x.goolClassic = v),
            ),
            FieldRow(
              label: 'Gool inner peer (ip:port)',
              hint: 'Optional inner WireGuard endpoint',
              value: s.goolPeer,
              mono: true,
              onChanged: (v) => set((x) => x.goolPeer = v.trim()),
            ),
            FieldRow(
              label: 'Classic Gool outer hop (ip:port)',
              hint: 'Optional --wiw-outer endpoint',
              value: s.wiwOuter,
              mono: true,
              onChanged: (v) => set((x) => x.wiwOuter = v.trim()),
            ),
            FieldRow(
              label: 'Classic Gool inner hop (ip:port)',
              hint: 'Optional --wiw-inner endpoint',
              value: s.wiwInner,
              mono: true,
              onChanged: (v) => set((x) => x.wiwInner = v.trim()),
            ),
            FieldRow(
              label: 'MASQUE² outer hop (ip:port)',
              hint: 'Optional --mim-outer endpoint',
              value: s.mimOuter,
              mono: true,
              onChanged: (v) => set((x) => x.mimOuter = v.trim()),
            ),
            FieldRow(
              label: 'MASQUE² inner hop (ip:port)',
              hint: 'Optional --mim-inner endpoint',
              value: s.mimInner,
              mono: true,
              onChanged: (v) => set((x) => x.mimInner = v.trim()),
            ),
          ],
        );

        final bypassSection = OxSection(
          title: 'DPI Bypass',
          icon: Icons.shield_outlined,
          footer: 'Controls zero-hop DPI Bypass strategy, encrypted DNS, and QUIC handling.',
          children: [
            SwitchRow(
              title: 'Own DNS resolver',
              subtitle: 'Look names up through encrypted DNS, so a blocked or poisoned answer cannot send you astray.',
              value: s.bypassDoh,
              onChanged: (v) => set((x) => x.bypassDoh = v),
            ),
            ChoiceRow(
              label: 'Bypass profile',
              segmented: true,
              options: Choices.bypassProfiles,
              value: s.bypassProfile,
              onChanged: (v) => set((x) => x.bypassProfile = v),
            ),
            ChoiceRow(
              label: 'QUIC handling',
              segmented: true,
              options: Choices.bypassQuicModes,
              value: s.bypassQuicMode,
              onChanged: (v) => set((x) {
                x.bypassQuicMode = v;
                x.bypassDropQuic = v == 'drop';
              }),
            ),
            SwitchRow(
              title: 'Strict encrypted DNS',
              subtitle: 'Only answer from the encrypted DoH forwarder — never fall back to plaintext or system DNS.',
              value: s.bypassDnsStrict,
              onChanged: (v) => set((x) => x.bypassDnsStrict = v),
            ),
            ChoiceRow(
              label: 'Strategy preset',
              options: Choices.bypassStrategyPresets,
              value: Choices.bypassStrategyPresets.containsKey(s.bypassStrategy) ? s.bypassStrategy : '',
              onChanged: (v) => set((x) => x.bypassStrategy = v),
            ),
            FieldRow(
              label: 'Custom strategy spec (optional)',
              hint: 'Leave blank for Auto, or e.g. tlsrec(sni_mid),split(sni)',
              value: s.bypassStrategy,
              mono: true,
              onChanged: (v) => set((x) => x.bypassStrategy = v.trim()),
            ),
            FieldRow(
              label: 'Custom DoH URLs (optional)',
              hint: 'https://cloudflare-dns.com/dns-query',
              value: s.bypassDohUrls,
              mono: true,
              onChanged: (v) => set((x) => x.bypassDohUrls = v.trim()),
            ),
            FieldRow(
              label: 'Allowed decoy domains (up to 8)',
              hint: 'www.google.com,www.cloudflare.com',
              value: s.bypassDecoyNames,
              mono: true,
              onChanged: (v) => set((x) => x.bypassDecoyNames = v.trim()),
            ),
            FieldRow(
              label: 'ISP block-page IPs to refuse',
              hint: '10.10.34.34,10.10.34.35',
              value: s.bypassBlockIps,
              mono: true,
              onChanged: (v) => set((x) => x.bypassBlockIps = v.trim()),
            ),
            FieldRow(
              label: 'Stand-in fail-fast CIDRs',
              hint: '198.18.0.0/15',
              value: s.bypassFakeNets,
              mono: true,
              onChanged: (v) => set((x) => x.bypassFakeNets = v.trim()),
            ),
            FieldRow(
              label: 'Watch domains (call detection)',
              hint: 'discord.media',
              value: s.bypassWatchDomains,
              mono: true,
              onChanged: (v) => set((x) => x.bypassWatchDomains = v.trim()),
            ),
            FieldRow(
              label: 'Upstream proxy (TCP + UDP)',
              hint: 'socks5://user:pass@host:port or http://host:port',
              value: s.bypassUpstreamProxy,
              mono: true,
              onChanged: (v) => set((x) => x.bypassUpstreamProxy = v.trim()),
            ),
            FieldRow(
              label: 'Fallback proxy (when bypass fails)',
              hint: 'socks5://user:pass@host:port or http://host:port',
              value: s.bypassFallbackProxy,
              mono: true,
              onChanged: (v) => set((x) => x.bypassFallbackProxy = v.trim()),
            ),
            FieldRow(
              label: 'Allowlist domains (skip adblock)',
              hint: 'example.com,api.example.org',
              value: s.bypassAllowDomains,
              mono: true,
              onChanged: (v) => set((x) => x.bypassAllowDomains = v.trim()),
            ),
            SwitchRow(
              title: 'Allow HTTP proxy on LAN',
              subtitle: 'Accept HTTP CONNECT and plain http:// proxy requests when listening on non-loopback addresses.',
              value: s.bypassHttpOpen,
              onChanged: (v) => set((x) => x.bypassHttpOpen = v),
            ),
            FieldRow(
              label: 'Extra engine flags (advanced)',
              hint: 'e.g. --raw-local',
              value: s.bypassExtraArgs,
              mono: true,
              onChanged: (v) => set((x) => x.bypassExtraArgs = v.trim()),
            ),
            NavRow(
              title: 'Reset learned strategy cache',
              value: '${c.bypassCachedStrategies} cached',
              icon: Icons.restart_alt_rounded,
              onTap: () async {
                await c.resetBypassCache();
                if (context.mounted) {
                  OxToast.show(context, 'Learned Bypass strategy cache cleared.');
                }
              },
            ),
          ],
        );

        final veyloSection = OxSection(
          title: 'Veylo (Serverless Shield)',
          icon: Icons.verified_user_outlined,
          footer: 'Per-App Firewall, Live Network Monitor, Encrypted DNS (DoH · DoT · ODoH · DNSCrypt), and curated Pi-hole style offline blocklists. Zero remote server required.',
          children: [
            SwitchRow(
              title: 'Enable Per-App Firewall',
              subtitle: 'Control app-level routing & blocking rules for Veylo.',
              value: s.veyloFirewallEnabled,
              onChanged: (v) => set((x) => x.veyloFirewallEnabled = v),
            ),
            if (s.veyloFirewallEnabled) ...[
              SwitchRow(
                title: 'Block on metered networks',
                subtitle: 'Restrict background/metered traffic while Veylo Firewall is active.',
                value: s.veyloBlockMetered,
                onChanged: (v) => set((x) => x.veyloBlockMetered = v),
              ),
              SwitchRow(
                title: 'Block background app traffic',
                subtitle: 'Deny internet access to backgrounded apps under Veylo Firewall.',
                value: s.veyloBlockBackground,
                onChanged: (v) => set((x) => x.veyloBlockBackground = v),
              ),
              SwitchRow(
                title: 'Block when screen is off',
                subtitle: 'Pause non-essential app connections while the screen is locked.',
                value: s.veyloBlockScreenOff,
                onChanged: (v) => set((x) => x.veyloBlockScreenOff = v),
              ),
              NavRow(
                title: 'Manage per-app rules',
                value: '${s.veyloBypassApps.length} bypass',
                icon: Icons.apps_rounded,
                onTap: () => showVeyloFirewallModal(context, c),
              ),
            ],
            SwitchRow(
              title: 'Enable Live Network Monitor',
              subtitle: 'Record real-time DNS queries and connections with 1-click domain blocking.',
              value: s.veyloMonitorEnabled,
              onChanged: (v) => set((x) => x.veyloMonitorEnabled = v),
            ),
            NavRow(
              title: 'Open Live Network Monitor',
              value: '${c.veyloMonitor.totalCount} events (${c.veyloMonitor.blockedCount} blocked)',
              icon: Icons.monitor_heart_outlined,
              onTap: () => showVeyloMonitorModal(context, c),
            ),
            ChoiceRow(
              label: 'Encrypted DNS protocol',
              segmented: true,
              options: VeyloCatalog.dnsProtocols,
              value: s.veyloDnsProtocol,
              hint: VeyloCatalog.dnsProtocolHints[s.veyloDnsProtocol],
              onChanged: (v) => set((x) => x.veyloDnsProtocol = v),
            ),
            FieldRow(
              label: 'Custom DNS endpoint / stamp (optional)',
              hint: VeyloCatalog.defaultDnsEndpoints[s.veyloDnsProtocol] ?? '',
              value: s.veyloDnsEndpoint,
              mono: true,
              onChanged: (v) => set((x) => x.veyloDnsEndpoint = v.trim()),
            ),
            if (s.veyloDnsProtocol == 'odoh')
              FieldRow(
                label: 'ODoH Oblivious Relay URL (optional)',
                hint: VeyloCatalog.defaultOdohRelay,
                value: s.veyloOdohRelay,
                mono: true,
                onChanged: (v) => set((x) => x.veyloOdohRelay = v.trim()),
              ),
            SwitchRow(
              title: 'Local DPI packet desync',
              subtitle: 'Reshape initial TLS/HTTP packets locally to bypass SNI censorship without a VPN server.',
              value: s.veyloDesyncEnabled,
              onChanged: (v) => set((x) => x.veyloDesyncEnabled = v),
            ),
            for (final pack in VeyloCatalog.blocklistPacks)
              SwitchRow(
                title: pack.name,
                subtitle: pack.subtitle,
                value: s.veyloBlocklists.contains(pack.id),
                onChanged: (enabled) => set((x) {
                  final next = List<String>.from(x.veyloBlocklists);
                  if (enabled) {
                    if (!next.contains(pack.id)) next.add(pack.id);
                  } else {
                    next.remove(pack.id);
                  }
                  x.veyloBlocklists = next;
                }),
              ),
            NavRow(
              title: 'Update offline blocklists',
              value: '${VeyloCatalog.buildEffectiveBlockRules(s, cachedPackDomains: c.veyloMonitor.cachedPacks).length} active rules',
              icon: Icons.sync_rounded,
              onTap: () async {
                final count = await c.veyloMonitor.refreshBlocklists(s.veyloBlocklists);
                if (context.mounted) {
                  OxToast.show(
                    context,
                    count > 0
                        ? 'Updated $count fresh Veylo blocklist rules.'
                        : 'Using built-in offline Veylo blocklists.',
                  );
                }
              },
            ),
            FieldRow(
              label: 'Veylo custom denylist (domains / IPs)',
              hint: 'ads.example.com, tracker.net',
              value: s.veyloCustomDenylist,
              mono: true,
              onChanged: (v) => set((x) => x.veyloCustomDenylist = v.trim()),
            ),
            FieldRow(
              label: 'Veylo custom allowlist (exceptions)',
              hint: 'trusted.example.com',
              value: s.veyloCustomAllowlist,
              mono: true,
              onChanged: (v) => set((x) => x.veyloCustomAllowlist = v.trim()),
            ),
          ],
        );

        const wildcardPresets = <String>[
          '*.ir',
          '*.shaparak.ir',
          '*.gov.ir',
          '*.bank*',
          '*.digikala.com',
          '*.snapp.ir',
          '*.local',
        ];
        final currentDirectLower = s.parsedRouteDirectEntries.map((e) => e.toLowerCase()).toSet();

        final whitelistSection = OxSection(
          title: 'Global Whitelist & Direct Routing (All Connections)',
          icon: Icons.alt_route_rounded,
          footer: 'Applies across every mode (Towix, WG, MASQUE, Gool, Bypass, Fox, SHARD & Xray). Supports *.domain.com (all subdomains), *keyword*, full:exact.com, pasted URLs & IP/CIDR. Reconnect to apply.',
          children: [
            SwitchRow(
              title: 'Keep Iran domestic traffic direct (.ir & LAN)',
              subtitle: 'Bypass the VPN for all .ir websites and private local networks across every connection.',
              value: s.routeIranDirect,
              onChanged: (v) => set((x) {
                x.routeIranDirect = v;
                x.xrayIranDirect = v;
              }),
            ),
            FieldRow(
              label: 'Whitelisted domains, wildcards (*.) & IPs (direct)',
              hint: '*.digikala.com, *.ir, api.*.bank.ir, 192.168.0.0/16',
              value: s.routeDirectList,
              mono: true,
              onChanged: (v) => set((x) => x.routeDirectList = v.trim()),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Quick wildcard presets (tap to toggle — *. matches root & all subdomains):',
                    style: Ox.body(11.5, color: Ox.secondary),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final preset in wildcardPresets)
                        ChoiceChip(
                          label: Text(preset, style: Ox.code(11)),
                          selected: currentDirectLower.contains(preset.toLowerCase()),
                          onSelected: (_) {
                            FocusScope.of(context).unfocus();
                            set((x) {
                              final items = List<String>.from(x.parsedRouteDirectEntries);
                              final idx = items.indexWhere((e) => e.toLowerCase() == preset.toLowerCase());
                              if (idx >= 0) {
                                items.removeAt(idx);
                              } else {
                                items.add(preset);
                              }
                              x.routeDirectList = items.join(', ');
                            });
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ),
            FieldRow(
              label: 'Blocked domains, wildcards (*.) & IPs (optional)',
              hint: '*.ads.example.com, *tracker*, 10.10.34.0/24',
              value: s.routeBlockList,
              mono: true,
              onChanged: (v) => set((x) => x.routeBlockList = v.trim()),
            ),
            NavRow(
              title: 'Reset whitelist & routing rules',
              value: s.routeDirectList.isEmpty && s.routeBlockList.isEmpty
                  ? (s.routeIranDirect ? '.ir direct' : 'Default')
                  : '${s.parsedRouteDirectEntries.length + s.parsedRouteBlockEntries.length} custom',
              icon: Icons.restart_alt_rounded,
              onTap: () {
                set((x) {
                  x.routeIranDirect = true;
                  x.xrayIranDirect = true;
                  x.routeDirectList = '';
                  x.routeBlockList = '';
                });
                OxToast.show(context, 'Global whitelist & routing rules reset.');
              },
            ),
          ],
        );

        final torExitSection = OxSection(
          title: 'Towix Core & Exit Location',
          icon: Icons.public_rounded,
          footer: 'Configure Towix exit location (Auto or Country), strict country matching, fastest-exit probing, and your personal Cloudflare Towix Relay.',
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 12),
              child: TorExitPicker(controller: c),
            ),
            SwitchRow(
              title: 'Strict exit country',
              subtitle: 'Fail instead of falling back to another country if the chosen exit country does not answer.',
              value: s.torExitStrict,
              onChanged: (v) => set((x) => x.torExitStrict = v),
            ),
            SwitchRow(
              title: 'Pick fastest exit automatically',
              subtitle: 'Probe multiple circuits in the chosen country and select the lowest-latency exit.',
              value: s.torExitBest,
              onChanged: (v) => set((x) => x.torExitBest = v),
            ),
            SwitchRow(
              title: 'Use personal Towix Relay',
              subtitle: 'Route bridge discovery, WebTunnel bootstrap, and exit GeoIP through your own Cloudflare Worker.',
              value: s.towixRelayEnabled,
              onChanged: (v) => set((x) => x.towixRelayEnabled = v),
            ),
            FieldRow(
              label: 'Towix Relay URL',
              hint: 'https://oryvex-towix-xxxx.workers.dev/?secret=...',
              value: s.towixRelayUrl,
              mono: true,
              onChanged: (v) => set((x) => x.towixRelayUrl = v.trim()),
            ),
            SwitchRow(
              title: 'Use personal Astral Relay (Optional)',
              subtitle: 'Route Astral ECH DoH (--ech-dns) and signed server list sync through your own Cloudflare Worker.',
              value: s.astralRelayEnabled,
              onChanged: (v) => set((x) => x.astralRelayEnabled = v),
            ),
            FieldRow(
              label: 'Astral Relay URL',
              hint: 'https://oryvex-astral-xxxx.workers.dev/?secret=...',
              value: s.astralRelayUrl,
              mono: true,
              onChanged: (v) => set((x) => x.astralRelayUrl = v.trim()),
            ),
          ],
        );

        final oryvexRelaySection = OxSection(
          title: 'OryvexVPN Relay (Optional)',
          icon: Icons.cell_tower_rounded,
          footer: 'Completely optional. Turn this on only if your network heavily filters direct connections — it acts as a unified fallback relay across Towix, Astral, and Fox whenever a route-specific relay is not set.',
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
              child: Text(
                'Use a single personal Cloudflare Worker relay across all OryvexVPN routes when your ISP aggressively blocks direct handshakes or mirrors.',
                style: Ox.body(13.5, color: Ox.secondary),
              ),
            ),
            SwitchRow(
              title: 'Enable OryvexVPN Relay (Optional)',
              subtitle: 'Route fallback relay traffic through your personal OryvexVPN Relay URL.',
              value: s.globalRelayEnabled,
              onChanged: (v) => set((x) => x.globalRelayEnabled = v),
            ),
            FieldRow(
              label: 'OryvexVPN Relay URL',
              hint: 'https://oryvex-relay-xxxx.workers.dev/?secret=...',
              value: s.globalRelayUrl,
              mono: true,
              onChanged: (v) => set((x) => x.globalRelayUrl = v.trim()),
            ),
            NavRow(
              title: 'Setup / Deploy OryvexVPN Relay',
              value: 'Cloudflare token or worker.js',
              icon: Icons.cloud_upload_outlined,
              onTap: () => showOryvexRelaySetup(context, controller: c),
            ),
          ],
        );

        final foxSection = OxSection(
          title: 'Fox Connection',
          icon: Icons.bolt_rounded,
          footer: 'A personal relay carries Fox control-plane requests only. It does not carry general VPN traffic.',
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
              child: Text(
                'If Mozilla is blocked on your network, deploy a restricted Cloudflare Worker you control. The relay can see Fox sign-in and account requests, so use only your own Cloudflare account.',
                style: Ox.body(14, color: Ox.secondary),
              ),
            ),
            NavRow(
              title: 'Deploy Cloudflare relay',
              value: 'Cloudflare token',
              icon: Icons.cloud_upload_outlined,
              onTap: () => showCloudflareRelaySetup(context, backend: c.backend),
            ),
          ],
        );

        final xrayRoutingSection = OxSection(
          title: 'Xray routing & DNS',
          icon: Icons.hub_rounded,
          footer: 'Controls how Xray resolves domains, routes domestic Iran traffic, and blocks ads/QUIC.',
          children: [
            SwitchRow(
              title: 'Keep Iran domestic traffic direct',
              subtitle: 'Route .ir domains and private local networks directly without the proxy.',
              value: s.xrayIranDirect,
              onChanged: (v) => set((x) => x.xrayIranDirect = v),
            ),
            SwitchRow(
              title: 'Block ads',
              subtitle: 'Drop ad domains using geosite:category-ads-all.',
              value: s.xrayBlockAds,
              onChanged: (v) => set((x) => x.xrayBlockAds = v),
            ),
            SwitchRow(
              title: 'Block QUIC (UDP 443)',
              subtitle: 'Force browsers onto TCP/TLS for smoother Xray routing.',
              value: s.xrayBlockQuic,
              onChanged: (v) => set((x) => x.xrayBlockQuic = v),
            ),
            SwitchRow(
              title: 'Traffic sniffing',
              subtitle: 'Detect HTTP, TLS, and QUIC hostnames for accurate domain routing.',
              value: s.xraySniffing,
              onChanged: (v) => set((x) => x.xraySniffing = v),
            ),
            ChoiceRow(
              label: 'Domain strategy',
              options: XrayEngine.domainStrategies,
              value: s.xrayDomainStrategy,
              onChanged: (v) => set((x) => x.xrayDomainStrategy = v),
            ),
            ChoiceRow(
              label: 'Xray DoH resolver',
              options: XrayEngine.dohPresets,
              value: XrayEngine.dohPresets.containsKey(s.xrayDohUrl)
                  ? s.xrayDohUrl
                  : 'https://cloudflare-dns.com/dns-query',
              onChanged: (v) => set((x) => x.xrayDohUrl = v),
            ),
            FieldRow(
              label: 'Custom DoH URL',
              hint: 'https://cloudflare-dns.com/dns-query',
              value: s.xrayDohUrl,
              mono: true,
              onChanged: (v) => set((x) => x.xrayDohUrl = v.trim().isEmpty ? 'https://cloudflare-dns.com/dns-query' : v.trim()),
            ),
          ],
        );

        final xrayTransportSection = OxSection(
          title: 'Xray speed, fragment & subscriptions',
          icon: Icons.bolt_rounded,
          children: [
            ChoiceRow(
              label: 'TUN MTU',
              options: XrayEngine.mtuChoices,
              value: XrayEngine.mtuChoices.containsKey('${s.xrayTunMtu}') ? '${s.xrayTunMtu}' : '1280',
              onChanged: (v) => set((x) => x.xrayTunMtu = int.tryParse(v) ?? 1280),
            ),
            SwitchRow(
              title: 'TCP Fast Open',
              subtitle: 'Reduce handshake latency on supported networks.',
              value: s.xrayTcpFastOpen,
              onChanged: (v) => set((x) => x.xrayTcpFastOpen = v),
            ),
            SwitchRow(
              title: 'Big socket buffers',
              subtitle: 'Increase transfer buffers for high-bandwidth streaming.',
              value: s.xrayBigBuffers,
              onChanged: (v) => set((x) => x.xrayBigBuffers = v),
            ),
            SwitchRow(
              title: 'Enable Mux multiplexing',
              subtitle: 'Share one TCP connection across multiple requests (skipped for XTLS Vision).',
              value: s.xrayMuxEnabled,
              onChanged: (v) => set((x) => x.xrayMuxEnabled = v),
            ),
            if (s.xrayMuxEnabled)
              FieldRow(
                label: 'Mux concurrency (1–64)',
                value: '${s.xrayMuxConcurrency}',
                number: true,
                onChanged: (v) => set((x) => x.xrayMuxConcurrency = boundedInt(v, 8, 1, 64)),
              ),
            SwitchRow(
              title: 'Enable TLS / packet fragmentation',
              subtitle: 'Split initial TLS ClientHello packets through fragment-out to bypass DPI.',
              value: s.xrayFragmentEnabled,
              onChanged: (v) => set((x) => x.xrayFragmentEnabled = v),
            ),
            if (s.xrayFragmentEnabled) ...[
              ChoiceRow(
                label: 'Fragment packets',
                segmented: true,
                options: XrayEngine.fragmentPacketModes,
                value: s.xrayFragmentPackets,
                onChanged: (v) => set((x) => x.xrayFragmentPackets = v),
              ),
              FieldRow(
                label: 'Fragment length',
                hint: '10-20',
                value: s.xrayFragmentLength,
                mono: true,
                onChanged: (v) => set((x) => x.xrayFragmentLength = DirectDnsEngine.cleanRangeList(v, '10-20')),
              ),
              FieldRow(
                label: 'Fragment interval (ms)',
                hint: '10-20',
                value: s.xrayFragmentInterval,
                mono: true,
                onChanged: (v) => set((x) => x.xrayFragmentInterval = DirectDnsEngine.cleanRangeList(v, '10-20')),
              ),
            ],
            SwitchRow(
              title: 'Allow insecure TLS globally',
              subtitle: 'Skip TLS certificate verification for self-signed servers.',
              value: s.xrayAllowInsecure,
              onChanged: (v) => set((x) => x.xrayAllowInsecure = v),
            ),
            SwitchRow(
              title: 'Auto-update subscriptions on launch',
              subtitle: 'Refresh saved subscription URLs automatically when OryvexVPN opens.',
              value: s.xrayAutoUpdateSubs,
              onChanged: (v) => set((x) => x.xrayAutoUpdateSubs = v),
            ),
            SwitchRow(
              title: 'Real Delay Ping (via Xray Core)',
              subtitle: 'Tests actual end-to-end latency through each config to the target URL instead of raw TCP.',
              value: s.xrayRealPing,
              onChanged: (v) => set((x) => x.xrayRealPing = v),
            ),
            if (s.xrayRealPing) ...[
              FieldRow(
                label: 'Real Ping Test URL',
                hint: 'https://www.google.com/generate_204',
                value: s.xrayPingUrl,
                mono: true,
                onChanged: (v) => set((x) => x.xrayPingUrl = v.trim().isEmpty
                    ? 'https://www.google.com/generate_204'
                    : v.trim()),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final preset in const <(String, String)>[
                      ('Google 204', 'https://www.google.com/generate_204'),
                      ('Cloudflare', 'https://cp.cloudflare.com/generate_204'),
                      ('GStatic', 'https://www.gstatic.com/generate_204'),
                    ])
                      Pressable(
                        onTap: () => set((x) => x.xrayPingUrl = preset.$2),
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: s.xrayPingUrl == preset.$2
                                ? Ox.accent.withValues(alpha: 0.20)
                                : Ox.field,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: s.xrayPingUrl == preset.$2
                                  ? Ox.accent
                                  : Ox.hairline,
                            ),
                          ),
                          child: Text(
                            preset.$1,
                            style: Ox.body(
                              11.5,
                              weight: FontWeight.w600,
                              color: s.xrayPingUrl == preset.$2 ? Colors.white : Ox.secondary,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              ChoiceRow(
                label: 'Real Ping Timeout',
                hint: 'Maximum wait per server before marking Fail.',
                value: s.xrayPingTimeoutMs.toString(),
                options: const <String, String>{
                  '2500': '2.5s',
                  '4500': '4.5s',
                  '7000': '7s',
                  '10000': '10s',
                },
                onChanged: (v) => set((x) => x.xrayPingTimeoutMs = int.tryParse(v) ?? 4500),
              ),
              ChoiceRow(
                label: 'Parallel Ping Workers',
                hint: 'How many Xray configs to test at the same time in Batch mode.',
                value: s.xrayPingConcurrency.toString(),
                options: const <String, String>{
                  '2': '2',
                  '4': '4',
                  '6': '6',
                  '8': '8',
                },
                onChanged: (v) => set((x) => x.xrayPingConcurrency = int.tryParse(v) ?? 4),
              ),
              SwitchRow(
                title: 'Ordered 1-by-1 Ping by Default',
                subtitle: 'Test Xray servers strictly one after another (v2rayN sequential order) instead of parallel batches.',
                value: s.xrayPingSequential,
                onChanged: (v) => set((x) => x.xrayPingSequential = v),
              ),
              ChoiceRow(
                label: 'Batch Page Size',
                hint: 'Max configs packed into a single temporary Xray test process (auto-halves on broken configs).',
                value: s.xraySpeedtestPageSize.toString(),
                options: const <String, String>{
                  '16': '16',
                  '32': '32',
                  '64': '64',
                  '128': '128',
                  '256': '256',
                },
                onChanged: (v) => set((x) => x.xraySpeedtestPageSize = int.tryParse(v) ?? 64),
              ),
            ],
            FieldRow(
              label: 'SpeedTest Download URL',
              hint: 'https://speed.cloudflare.com/__down?bytes=15000000',
              value: s.xraySpeedtestUrl,
              mono: true,
              onChanged: (v) => set((x) => x.xraySpeedtestUrl = v.trim().isEmpty
                  ? 'https://speed.cloudflare.com/__down?bytes=15000000'
                  : v.trim()),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final preset in const <(String, String)>[
                    ('Cloudflare 15 MB', 'https://speed.cloudflare.com/__down?bytes=15000000'),
                    ('Cloudflare 50 MB', 'https://speed.cloudflare.com/__down?bytes=50000000'),
                    ('CacheFly 10 MB', 'https://cachefly.cachefly.net/10mb.test'),
                    ('CacheFly 50 MB', 'https://cachefly.cachefly.net/50mb.test'),
                  ])
                    Pressable(
                      onTap: () => set((x) => x.xraySpeedtestUrl = preset.$2),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: s.xraySpeedtestUrl == preset.$2
                              ? Ox.accent.withValues(alpha: 0.20)
                              : Ox.field,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: s.xraySpeedtestUrl == preset.$2 ? Ox.accent : Ox.hairline,
                          ),
                        ),
                        child: Text(
                          preset.$1,
                          style: Ox.body(
                            11.5,
                            weight: FontWeight.w600,
                            color: s.xraySpeedtestUrl == preset.$2 ? Colors.white : Ox.secondary,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            ChoiceRow(
              label: 'SpeedTest Timeout',
              hint: 'Maximum streaming download duration per server.',
              value: s.xraySpeedtestTimeoutSecs.toString(),
              options: const <String, String>{
                '5': '5s',
                '10': '10s',
                '15': '15s',
                '20': '20s',
              },
              onChanged: (v) => set((x) => x.xraySpeedtestTimeoutSecs = int.tryParse(v) ?? 10),
            ),
            ChoiceRow(
              label: 'MixedTest Concurrency',
              hint: 'Parallel servers tested during MixedTest (Real Ping + Download Speed).',
              value: s.xrayMixedConcurrency.toString(),
              options: const <String, String>{
                '2': '2',
                '4': '4',
                '6': '6',
              },
              onChanged: (v) => set((x) => x.xrayMixedConcurrency = int.tryParse(v) ?? 4),
            ),
            NavRow(
              title: 'Reset Xray settings',
              value: 'Keep saved servers',
              icon: Icons.restart_alt_rounded,
              onTap: () {
                set((x) => x.resetXrayDefaults());
                OxToast.show(context, 'Xray settings reset to defaults');
              },
            ),
          ],
        );

        final androidVpnSection = c.backend.supportsVpn
            ? OxSection(
                title: 'Android VPN',
                icon: Icons.phone_android_rounded,
                children: [
                  SwitchRow(
                    title: 'Whole-device VPN',
                    subtitle: s.dnsOnly
                        ? 'DNS-only VPN: routes only port-53 lookups so game traffic stays direct.'
                        : s.towixOnly
                            ? 'Route every app through Towix Core. DNS is answered locally.'
                            : s.torOnly
                                ? 'Route every app through Tor. DNS is answered locally.'
                                : s.bypassOnly
                                    ? 'Route every app through the bypass engine, with its first packets reshaped.'
                                    : 'When off, only apps configured to use the proxy are routed.',
                    value: s.vpnMode,
                    onChanged: (v) => set((x) => x.vpnMode = v),
                  ),
                  SwitchRow(
                    title: 'Fake DNS',
                    subtitle: 'Resolve domain names through the tunnel without UDP.',
                    value: s.fakeDns,
                    enabled: s.vpnMode && !s.dnsOnly,
                    onChanged: (v) => set((x) => x.fakeDns = v),
                  ),
                  SwitchRow(
                    title: 'Tunnel IPv6',
                    subtitle: 'Prevent IPv6 traffic from bypassing the VPN.',
                    value: s.vpnIpv6,
                    enabled: s.vpnMode && !s.dnsOnly,
                    onChanged: (v) => set((x) => x.vpnIpv6 = v),
                  ),
                  if (Platform.isAndroid && c.backend is AndroidBackend)
                    NavRow(
                      title: 'Quick Settings tile',
                      value: 'Add to panel',
                      icon: Icons.dashboard_customize_outlined,
                      onTap: () => _addQuickSettingsTile(context, c.backend as AndroidBackend),
                    ),
                ],
              )
            : null;


        final localProxySection = OxSection(
          title: 'Local proxy',
          icon: Icons.lan_rounded,
          children: [
            FieldRow(
              label: 'SOCKS5 port',
              value: '${s.socksPort}',
              number: true,
              onChanged: (v) => set((x) => x.socksPort = port(v, 1819)),
            ),
            if (!s.foxOnly && !s.dnsOnly)
              SwitchRow(
                title: 'HTTP proxy',
                subtitle: 'Provide an HTTP CONNECT proxy alongside SOCKS5.',
                value: s.httpProxy,
                onChanged: (v) => set((x) => x.httpProxy = v),
              ),
            if (!s.foxOnly &&
                !s.dnsOnly &&
                (s.httpProxy || (c.backend.supportsSystemProxy && (s.systemProxy || s.directOnly))))
              FieldRow(
                label: 'HTTP port',
                value: '${s.httpPort}',
                number: true,
                onChanged: (v) => set((x) => x.httpPort = port(v, 1820)),
              ),
            if (c.backend.supportsSystemProxy && !s.foxOnly && !s.dnsOnly)
              SwitchRow(
                title: '${c.backend.platformLabel} system proxy',
                subtitle: s.directOnly
                    ? 'Automatically on for Bypass. Apps that use ${c.backend.platformLabel} proxy settings follow it; your previous setting is restored when disconnected.'
                    : 'Apply while connected and restore your previous setting when disconnected.',
                value: s.systemProxy || s.directOnly,
                enabled: !s.directOnly,
                onChanged: (v) => set((x) => x.systemProxy = v),
              ),
            SwitchRow(
              title: 'Share the proxy on your local network',
              subtitle: 'Listens on all network interfaces without a password. Use only on trusted networks.',
              value: s.shareLan,
              onChanged: (v) => set((x) => x.shareLan = v),
            ),
          ],
        );

        final advancedSection = OxSection(
          title: 'Core overrides & diagnostics',
          icon: Icons.code_rounded,
          children: [
            ChoiceRow(
              label: 'Performance profile',
              segmented: true,
              options: Choices.perfProfiles,
              value: s.perfProfile,
              hint: Choices.perfProfileHints[s.perfProfile],
              onChanged: (v) => set((x) => x.perfProfile = v),
            ),
            ChoiceRow(
              label: 'Log level',
              segmented: true,
              options: Choices.logLevels,
              value: s.logLevel,
              onChanged: (v) => set((x) => x.logLevel = v),
            ),
            FieldRow(
              label: 'Force peer (IP:port)',
              hint: 'Skip the scan, e.g. 162.159.198.1:443',
              value: s.peer,
              mono: true,
              onChanged: (v) => set((x) => x.peer = v),
            ),
            FieldRow(
              label: 'DNS servers inside the tunnel',
              hint: '1.1.1.1,1.0.0.1',
              value: s.dns,
              mono: true,
              onChanged: (v) => set((x) => x.dns = v),
            ),
            FieldRow(
              label: 'Extra core arguments',
              hint: '--masque-sni www.cloudflare.com',
              value: s.extraArgs,
              mono: true,
              onChanged: (v) => set((x) => x.extraArgs = v),
            ),
            SwitchRow(
              title: 'Verbose logs',
              subtitle: 'Shortcut for debug log level in Activity to troubleshoot connections.',
              value: s.verbose,
              onChanged: (v) => set((x) => x.verbose = v),
            ),
            NavRow(
              title: 'Reset all OryvexCore tuning defaults',
              value: 'Recommended defaults',
              icon: Icons.restart_alt_rounded,
              onTap: () {
                set((x) => x.resetCoreTuningDefaults());
                OxToast.show(context, 'OryvexCore tunnel, TLS/ECH & API settings reset to defaults.');
              },
            ),
          ],
        );

        final mitmSection = OxSection(
          title: 'MITM Domain Fronting & Root CA',
          icon: Icons.shield_rounded,
          footer: 'Serverless local TLS-repack Domain Fronting powered by Xray v26. The Root CA is generated locally on your device and never leaves it.',
          children: [
            MitmCertManagerPanel(controller: c),
            FieldRow(
              label: 'DoH server URL',
              hint: 'https://1.1.1.1/dns-query',
              value: s.mitmDohUrl,
              onChanged: (v) => set((x) => x.mitmDohUrl = v.trim().isEmpty ? 'https://1.1.1.1/dns-query' : v.trim()),
            ),
            FieldRow(
              label: 'Clean Google IP (empty = Auto)',
              hint: '216.239.38.120',
              value: s.mitmGoogleIp,
              onChanged: (v) => set((x) => x.mitmGoogleIp = v.trim()),
            ),
            FieldRow(
              label: 'Google / YouTube fronting SNI',
              hint: 'www.google.com',
              value: s.mitmGoogleSni,
              onChanged: (v) => set((x) => x.mitmGoogleSni = v.trim().isEmpty ? 'www.google.com' : v.trim()),
            ),
            FieldRow(
              label: 'Meta / Instagram fronting SNI',
              hint: 'www.microsoft.com',
              value: s.mitmMetaSni,
              onChanged: (v) => set((x) => x.mitmMetaSni = v.trim().isEmpty ? 'www.microsoft.com' : v.trim()),
            ),
            FieldRow(
              label: 'Fastly / GitHub fronting SNI',
              hint: 'github.githubassets.com',
              value: s.mitmFastlySni,
              onChanged: (v) => set((x) => x.mitmFastlySni = v.trim().isEmpty ? 'github.githubassets.com' : v.trim()),
            ),
            FieldRow(
              label: 'DoH fronting SNI',
              hint: 'www.microsoft.com',
              value: s.mitmDnsSni,
              onChanged: (v) => set((x) => x.mitmDnsSni = v.trim().isEmpty ? 'www.microsoft.com' : v.trim()),
            ),
            SwitchRow(
              title: 'Block ads & trackers in MITM',
              subtitle: 'Drops ad networks (DoubleClick, Google Ads, Taboola, etc.) locally inside Xray.',
              value: s.mitmAdBlock,
              onChanged: (v) => set((x) => x.mitmAdBlock = v),
            ),
            SwitchRow(
              title: 'TLS ClientHello fragmentation',
              subtitle: 'Splits outbound TLS ClientHello packets (10-20 bytes) to defeat deep packet inspection.',
              value: s.mitmFragmentEnabled,
              onChanged: (v) => set((x) => x.mitmFragmentEnabled = v),
            ),
          ],
        );

        final sniSpoofSection = OxSection(
          title: 'SNI Spoofing',
          icon: Icons.security_rounded,
          footer: 'Packet-level fake TLS ClientHello injection with Mirror + Built-in SNI pool and Xray chaining (smart defaults included).',
          children: [
            ChoiceRow(
              label: 'SNI Spoofing mode',
              segmented: true,
              options: Choices.sniSpoofModes,
              value: s.sniSpoofMode,
              hint: s.sniSpoofMode == 'xray'
                  ? 'Chains Xray (VLESS/VMess/Trojan) through the local SNI Spoofing listener.'
                  : 'Runs the local TCP SNI Spoofing proxy directly to your upstream target.',
              onChanged: (v) => set((x) => x.sniSpoofMode = v),
            ),
            SwitchRow(
              title: 'Auto-pick clean SNI (Mirror + Built-in)',
              subtitle: 'Automatically selects a verified clean SNI from Mirror (or Built-in offline list when Mirror is unreachable).',
              value: s.sniSpoofAutoSelectSni,
              onChanged: (v) => set((x) => x.sniSpoofAutoSelectSni = v),
            ),
            FieldRow(
              label: 'Fake SNI hostname',
              hint: 'security.vercel.com (default)',
              value: s.sniSpoofFakeSni,
              mono: true,
              onChanged: (v) => set((x) => x.sniSpoofFakeSni = v.trim().isEmpty ? 'security.vercel.com' : v.trim()),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final host in NetworkConfigService.current.sniSpoofScanSnis.take(12))
                    ChoiceChip(
                      label: Text(host, style: Ox.code(11)),
                      selected: s.sniSpoofFakeSni.trim().toLowerCase() == host,
                      onSelected: (_) {
                        FocusScope.of(context).unfocus();
                        set((x) {
                          x.sniSpoofAutoSelectSni = false;
                          x.sniSpoofFakeSni = host;
                        });
                      },
                    ),
                ],
              ),
            ),
            FieldRow(
              label: 'Upstream target (IP:Port)',
              hint: '172.67.139.236:443 (default)',
              value: s.sniSpoofTarget,
              mono: true,
              onChanged: (v) => set((x) => x.sniSpoofTarget = v.trim().isEmpty ? '172.67.139.236:443' : v.trim()),
            ),
            FieldRow(
              label: 'Local listen port',
              hint: '40443 (default, 1024–65535)',
              value: s.sniSpoofListenPort.toString(),
              mono: true,
              onChanged: (v) {
                final n = int.tryParse(v.trim());
                if (n != null && n >= 1024 && n <= 65535) set((x) => x.sniSpoofListenPort = n);
              },
            ),
            if (s.sniSpoofMode == 'xray')
              FieldRow(
                label: 'Xray chain URI (VLESS / VMess / Trojan)',
                hint: 'Optional — leave empty to use active Xray profile',
                value: s.sniSpoofXrayUri,
                mono: true,
                onChanged: (v) => set((x) => x.sniSpoofXrayUri = v.trim()),
              ),
            FieldRow(
              label: 'Relay buffer size (KB)',
              hint: '8 (default, 1–256)',
              value: s.sniSpoofBufferSize.toString(),
              mono: true,
              onChanged: (v) {
                final n = int.tryParse(v.trim());
                if (n != null && n >= 1 && n <= 256) set((x) => x.sniSpoofBufferSize = n);
              },
            ),
            FieldRow(
              label: 'Connect timeout (seconds)',
              hint: '5 (default, 1–60)',
              value: s.sniSpoofConnTimeoutSec.toString(),
              mono: true,
              onChanged: (v) {
                final n = int.tryParse(v.trim());
                if (n != null && n >= 1 && n <= 60) set((x) => x.sniSpoofConnTimeoutSec = n);
              },
            ),
            FieldRow(
              label: 'Fake ACK handshake timeout (seconds)',
              hint: '2 (default, 1–30)',
              value: s.sniSpoofHandshakeTimeoutSec.toString(),
              mono: true,
              onChanged: (v) {
                final n = int.tryParse(v.trim());
                if (n != null && n >= 1 && n <= 30) set((x) => x.sniSpoofHandshakeTimeoutSec = n);
              },
            ),
            FieldRow(
              label: 'TCP keepalive idle (seconds)',
              hint: '11 (default, 1–120)',
              value: s.sniSpoofKeepaliveTimeSec.toString(),
              mono: true,
              onChanged: (v) {
                final n = int.tryParse(v.trim());
                if (n != null && n >= 1 && n <= 120) set((x) => x.sniSpoofKeepaliveTimeSec = n);
              },
            ),
            FieldRow(
              label: 'TCP keepalive interval (seconds)',
              hint: '2 (default, 1–60)',
              value: s.sniSpoofKeepaliveIntervalSec.toString(),
              mono: true,
              onChanged: (v) {
                final n = int.tryParse(v.trim());
                if (n != null && n >= 1 && n <= 60) set((x) => x.sniSpoofKeepaliveIntervalSec = n);
              },
            ),
            FieldRow(
              label: 'Idle timeout (seconds, 0 = off)',
              hint: '0 (default, 0–3600)',
              value: s.sniSpoofIdleTimeoutSec.toString(),
              mono: true,
              onChanged: (v) {
                final n = int.tryParse(v.trim());
                if (n != null && n >= 0 && n <= 3600) set((x) => x.sniSpoofIdleTimeoutSec = n);
              },
            ),
            FieldRow(
              label: 'Graceful shutdown (seconds, 0 = immediate)',
              hint: '0 (default, 0–60)',
              value: s.sniSpoofGracefulShutdownSec.toString(),
              mono: true,
              onChanged: (v) {
                final n = int.tryParse(v.trim());
                if (n != null && n >= 0 && n <= 60) set((x) => x.sniSpoofGracefulShutdownSec = n);
              },
            ),
            FieldRow(
              label: 'Custom SNI scan candidates (comma/newline)',
              hint: 'Leave empty to use Mirror + 50 Built-in clean SNIs',
              value: s.sniSpoofCustomScanList,
              mono: true,
              onChanged: (v) => set((x) => x.sniSpoofCustomScanList = v),
            ),
          ],
        );

        final warpApiSection = OxSection(
          title: 'WARP API Overrides',
          icon: Icons.cloud_outlined,
          footer: 'Leave empty for standard automatic WARP registration and fallback.',
          children: [
            FieldRow(
              label: 'WARP API host override (optional)',
              hint: 'api.devices.cloudflare.com (auto)',
              value: s.apiHost,
              mono: true,
              onChanged: (v) => set((x) => x.apiHost = v.trim()),
            ),
            FieldRow(
              label: 'WARP API SNI override (optional)',
              hint: 'Matches API host by default',
              value: s.apiSni,
              mono: true,
              onChanged: (v) => set((x) => x.apiSni = v.trim()),
            ),
            FieldRow(
              label: 'WARP API address (ip[:port])',
              hint: 'e.g. 162.159.137.105:443',
              value: s.apiAddress,
              mono: true,
              onChanged: (v) => set((x) => x.apiAddress = v.trim()),
            ),
          ],
        );

        final changelogsSection = OxSection(
          title: 'Changelogs',
          icon: Icons.history_rounded,
          footer: 'Release notes loaded live from /changelogs/changelog.txt.',
          children: [
            NavRow(
              title: 'Changelogs',
              value: 'View release notes',
              icon: Icons.article_outlined,
              onTap: () => showChangelogs(
                context,
                socksPort: c.state == CoreState.connected && !s.dnsOnly ? s.socksPort : null,
              ),
            ),
          ],
        );

        final astralSection = OxSection(
          title: 'Astral Core Engine',
          icon: Icons.auto_awesome_rounded,
          footer: 'Configure Astral Core carrier (MASQUE, WireGuard, Gool, MIM), MASQUE SNI, TLS fragmentation, scan profile, CDN fronting, and exit country.',
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: AstralControls(controller: c),
            ),
            FieldRow(
              label: 'MASQUE SNI Hostname',
              hint: 'chatgpt.com',
              value: s.astralMasqueSni,
              mono: true,
              onChanged: (v) => set((x) => x.astralMasqueSni = v.trim().isEmpty ? 'chatgpt.com' : v.trim()),
            ),
            _MasqueSniPresetRow(
              selected: s.astralMasqueSni.trim().toLowerCase(),
              controller: c,
              onSelected: (host) {
                FocusScope.of(context).unfocus();
                set((x) => x.astralMasqueSni = host);
              },
            ),
            FieldRow(
              label: 'TLS Fragment Size',
              hint: '10-30',
              value: s.astralFragmentSize,
              mono: true,
              onChanged: (v) => set((x) => x.astralFragmentSize = v.trim().isEmpty ? '10-30' : v.trim()),
            ),
            FieldRow(
              label: 'TLS Fragment Delay (ms)',
              hint: '10-20',
              value: s.astralFragmentDelay,
              mono: true,
              onChanged: (v) => set((x) => x.astralFragmentDelay = v.trim().isEmpty ? '10-20' : v.trim()),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Carrier Scan Mode', style: Ox.body(13.5, weight: FontWeight.w600, color: Ox.secondary)),
                  const SizedBox(height: 8),
                  ChoicePills(
                    options: Choices.scans,
                    value: s.astralScan,
                    onChanged: (v) => set((x) => x.astralScan = v),
                  ),
                  const SizedBox(height: 12),
                  Text('Obfuscation Profile', style: Ox.body(13.5, weight: FontWeight.w600, color: Ox.secondary)),
                  const SizedBox(height: 8),
                  ChoicePills(
                    options: Choices.noizes,
                    value: s.astralNoize,
                    onChanged: (v) => set((x) => x.astralNoize = v),
                  ),
                  const SizedBox(height: 12),
                  Text('IP Stack', style: Ox.body(13.5, weight: FontWeight.w600, color: Ox.secondary)),
                  const SizedBox(height: 8),
                  Segmented(
                    options: Choices.ips,
                    value: s.astralIp,
                    onChanged: (v) => set((x) => x.astralIp = v),
                  ),
                  const SizedBox(height: 12),
                  Text('Astral Core Transport', style: Ox.body(13.5, weight: FontWeight.w600, color: Ox.secondary)),
                  const SizedBox(height: 8),
                  Segmented(
                    options: AstralCatalog.coreTransports,
                    value: s.astralCoreTransport,
                    onChanged: (v) => set((x) => x.astralCoreTransport = v),
                  ),
                ],
              ),
            ),
          ],
        );

        final leftColumn = <Widget>[
          if (show(_SettingsCategory.general)) ...[
            if (_category == _SettingsCategory.all) const _CategoryBanner(category: _SettingsCategory.general),
            appearanceSection,
            generalSection,
          ],
          if (show(_SettingsCategory.permissions)) ...[
            if (_category == _SettingsCategory.all) const _CategoryBanner(category: _SettingsCategory.permissions),
            _PermissionsSection(controller: c),
          ],
          if (show(_SettingsCategory.whitelist)) ...[
            if (_category == _SettingsCategory.all) const _CategoryBanner(category: _SettingsCategory.whitelist),
            whitelistSection,
          ],
          if (show(_SettingsCategory.oryvexRelay)) ...[
            if (_category == _SettingsCategory.all) const _CategoryBanner(category: _SettingsCategory.oryvexRelay),
            oryvexRelaySection,
          ],
          if (show(_SettingsCategory.towix)) ...[
            if (_category == _SettingsCategory.all) const _CategoryBanner(category: _SettingsCategory.towix),
            torExitSection,
          ],
          if (show(_SettingsCategory.tunnel)) ...[
            if (_category == _SettingsCategory.all) const _CategoryBanner(category: _SettingsCategory.tunnel),
            connectionSection,
            tunnelEnginesSection,
            tlsEchSection,
            tunnelRoutingSection,
          ],
          if (show(_SettingsCategory.bypass)) ...[
            if (_category == _SettingsCategory.all) const _CategoryBanner(category: _SettingsCategory.bypass),
            bypassSection,
            veyloSection,
          ],
          if (show(_SettingsCategory.fox)) ...[
            if (_category == _SettingsCategory.all) const _CategoryBanner(category: _SettingsCategory.fox),
            foxSection,
          ],
          if (show(_SettingsCategory.xray)) ...[
            if (_category == _SettingsCategory.all) const _CategoryBanner(category: _SettingsCategory.xray),
            xrayRoutingSection,
            xrayTransportSection,
          ],
          if (show(_SettingsCategory.astral)) ...[
            if (_category == _SettingsCategory.all) const _CategoryBanner(category: _SettingsCategory.astral),
            astralSection,
          ],
          if (show(_SettingsCategory.umbra)) ...[
            if (_category == _SettingsCategory.all) const _CategoryBanner(category: _SettingsCategory.umbra),
            OxSection(
              title: 'Umbra',
              icon: Icons.blur_on_rounded,
              children: [
                OxBlock(child: UmbraControls(controller: c)),
              ],
            ),
          ],
          if (show(_SettingsCategory.remoteShare) && widget.remoteShare != null) ...[
            if (_category == _SettingsCategory.all) const _CategoryBanner(category: _SettingsCategory.remoteShare),
            _remoteShareSettingsCard(widget.remoteShare!),
          ],
          if (show(_SettingsCategory.mitm)) ...[
            mitmSection,
            const SizedBox(height: 18),
          ],
          if (show(_SettingsCategory.sniSpoof)) ...[
            if (_category == _SettingsCategory.all) const _CategoryBanner(category: _SettingsCategory.sniSpoof),
            sniSpoofSection,
          ],
        ];

        final rightColumn = <Widget>[
          if (show(_SettingsCategory.proxyVpn)) ...[
            if (_category == _SettingsCategory.all) const _CategoryBanner(category: _SettingsCategory.proxyVpn),
            if (androidVpnSection != null) androidVpnSection,
            localProxySection,
          ],
          if (show(_SettingsCategory.advanced)) ...[
            if (_category == _SettingsCategory.all) const _CategoryBanner(category: _SettingsCategory.advanced),
            advancedSection,
            warpApiSection,
          ],
          if (show(_SettingsCategory.discordRpc)) ...[
            if (_category == _SettingsCategory.all) const _CategoryBanner(category: _SettingsCategory.discordRpc),
            OxSection(
              title: 'Discord Rich Presence',
              icon: Icons.headset_mic_rounded,
              footer: 'Detailed IPC handshake and presence updates are recorded in Activity logs. If Discord shows connected here but no card appears on your profile, check Discord Settings → Activity Privacy → "Share your detected activity with others" and avoid Invisible status.',
              children: [
                SwitchRow(
                  title: 'Enable Discord Rich Presence',
                  subtitle: 'Show your live OryvexVPN connection, protocol, location, and country flag on Discord.',
                  value: s.discordRpcEnabled,
                  onChanged: (v) => set((x) => x.discordRpcEnabled = v),
                ),
                Builder(
                  builder: (context) {
                    final rpc = c.discordRpc;
                    final cfg = rpc.config;
                    final act = rpc.activeActivity;
                    final statusColor = !s.discordRpcEnabled
                        ? Ox.tertiary
                        : rpc.isConnected
                            ? Ox.success
                            : (rpc.lastError != null ? Ox.danger : Ox.warn);
                    final badgeLabel = !s.discordRpcEnabled
                        ? 'OFF'
                        : rpc.isReconnecting
                            ? 'SYNCING'
                            : rpc.isConnected
                                ? 'LIVE'
                                : (rpc.lastError != null ? 'ERROR' : 'WAITING');
                    final pipeShort = (rpc.activePipe ?? '').split('\\').last;
                    final detailsText = act?['details']?.toString() ?? 'Hidden while disconnected';
                    final stateText = act?['state']?.toString() ?? 'No active card sent';
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Ox.field,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: rpc.isConnected && s.discordRpcEnabled
                                ? Ox.success.withValues(alpha: 0.35)
                                : Ox.border,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: statusColor.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(color: statusColor.withValues(alpha: 0.45)),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 7,
                                        height: 7,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: statusColor,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        badgeLabel,
                                        style: Ox.code(11, color: statusColor, weight: FontWeight.w700),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        s.discordRpcEnabled
                                            ? (rpc.discordUsername != null && rpc.discordUsername!.isNotEmpty
                                                ? 'Discord Desktop · @${rpc.discordUsername}'
                                                : rpc.statusText)
                                            : 'Discord Rich Presence is disabled',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Ox.body(14, weight: FontWeight.w600),
                                      ),
                                      if (s.discordRpcEnabled && rpc.lastError != null)
                                        Padding(
                                          padding: const EdgeInsets.only(top: 2),
                                          child: Text(
                                            rpc.lastError!,
                                            style: Ox.body(12, color: Ox.danger),
                                          ),
                                        )
                                      else if (s.discordRpcEnabled && pipeShort.isNotEmpty)
                                        Padding(
                                          padding: const EdgeInsets.only(top: 2),
                                          child: Text(
                                            'IPC: $pipeShort',
                                            style: Ox.code(11.5, color: Ox.secondary),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                OutlinedButton.icon(
                                  onPressed: (!s.discordRpcEnabled || rpc.isReconnecting)
                                      ? null
                                      : () async {
                                          OxToast.show(context, 'Reconnecting Discord Rich Presence…');
                                          await c.reconnectDiscordRpc();
                                          if (!context.mounted) return;
                                          OxToast.show(
                                            context,
                                            c.discordRpc.isConnected
                                                ? 'Discord RPC live: ${c.discordRpc.statusText}'
                                                : 'Discord RPC: ${c.discordRpc.statusText}',
                                          );
                                        },
                                  icon: Icon(
                                    rpc.isReconnecting ? Icons.hourglass_top_rounded : Icons.refresh_rounded,
                                    size: 15,
                                  ),
                                  label: Text(rpc.isReconnecting ? 'Syncing…' : 'Reconnect'),
                                ),
                              ],
                            ),
                            if (s.discordRpcEnabled) ...[
                              const SizedBox(height: 12),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: Ox.canvas.withValues(alpha: 0.65),
                                  borderRadius: BorderRadius.circular(11),
                                  border: Border.all(color: Ox.hairlineSoft),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(
                                        color: Ox.blueWash,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: Ox.accent.withValues(alpha: 0.35)),
                                      ),
                                      child: Icon(Icons.shield_rounded, size: 20, color: Ox.link),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'PLAYING ORYVEXVPN',
                                            style: Ox.code(10.5, color: Ox.link, weight: FontWeight.w700),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            detailsText,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Ox.body(13.5, weight: FontWeight.w600),
                                          ),
                                          Text(
                                            stateText,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Ox.body(12.5, color: Ox.secondary),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    'Realtime: ${cfg.retrySeconds}s retry · ${cfg.keepaliveSeconds}s keepalive · ${cfg.presenceSyncSeconds}s sync',
                                    style: Ox.code(11.5, color: Ox.secondary),
                                  ),
                                  Text(
                                    'Config: ${rpc.configSourceLabel} (mirror every ${cfg.mirrorRefreshHours}h)',
                                    style: Ox.code(11.5, color: Ox.tertiary),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
                SwitchRow(
                  title: 'Show when Disconnected',
                  subtitle: 'Display "Disconnected · Standby" on Discord while OryvexVPN is open.',
                  value: s.discordRpcShowWhenDisconnected,
                  enabled: s.discordRpcEnabled,
                  onChanged: (v) => set((x) => x.discordRpcShowWhenDisconnected = v),
                ),
                SwitchRow(
                  title: 'Show active connection',
                  subtitle: 'Show the active protocol name (Fox, Astral, MASQUE, Xray, etc.) and TUN badge.',
                  value: s.discordRpcShowProtocol,
                  enabled: s.discordRpcEnabled,
                  onChanged: (v) => set((x) => x.discordRpcShowProtocol = v),
                ),
                SwitchRow(
                  title: 'Show location & country flag',
                  subtitle: 'Display exit city, country name, and country flag in the small badge.',
                  value: s.discordRpcShowLocation,
                  enabled: s.discordRpcEnabled,
                  onChanged: (v) => set((x) => x.discordRpcShowLocation = v),
                ),
                SwitchRow(
                  title: 'Show elapsed timer',
                  subtitle: 'Show live connected session duration in Discord.',
                  value: s.discordRpcShowElapsed,
                  enabled: s.discordRpcEnabled,
                  onChanged: (v) => set((x) => x.discordRpcShowElapsed = v),
                ),
                SwitchRow(
                  title: 'Show "Download OryvexVPN" button',
                  subtitle: 'Add a clickable button linking to oryvex.top on your Discord activity card.',
                  value: s.discordRpcShowButton,
                  enabled: s.discordRpcEnabled,
                  onChanged: (v) => set((x) => x.discordRpcShowButton = v),
                ),
                if (c.backend.isAndroid)
                  FieldRow(
                    label: 'Discord User Token (Android · Optional)',
                    hint: 'Stored locally on-device only; leave blank to disable Android Gateway RPC',
                    value: s.discordAndroidToken,
                    mono: true,
                    obscure: true,
                    onChanged: (v) => set((x) => x.discordAndroidToken = v.trim()),
                  ),
              ],
            ),
          ],
          if (show(_SettingsCategory.system)) ...[
            if (_category == _SettingsCategory.all) const _CategoryBanner(category: _SettingsCategory.system),
            changelogsSection,
            _Updates(controller: c, updates: widget.updates),
          ],
        ];

        final allSections = <Widget>[...leftColumn, ...rightColumn];

        return LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth >= 900 && _category == _SettingsCategory.all;
            return CustomScrollView(
              controller: _scroll,
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    wide ? 32 : (box.maxWidth < 380 ? 12 : 16),
                    pad.top + 16,
                    wide ? 32 : (box.maxWidth < 380 ? 12 : 16),
                    12,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: Ox.contentMax),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text('Settings', style: Ox.headline(28)),
                            const SizedBox(height: 14),
                            _CategoryRail(
                              selected: _category,
                              onSelect: _selectCategory,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    wide ? 32 : (box.maxWidth < 380 ? 12 : 16),
                    4,
                    wide ? 32 : (box.maxWidth < 380 ? 12 : 16),
                    pad.bottom + 42,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: Ox.contentMax),
                        child: AnimatedSwitcher(
                          duration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 280),
                          reverseDuration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 180),
                          switchInCurve: Curves.easeOutQuart,
                          switchOutCurve: Curves.easeOutCubic,
                          layoutBuilder: (currentChild, previousChildren) => Stack(
                            alignment: Alignment.topCenter,
                            children: [
                              ...previousChildren,
                              if (currentChild != null) currentChild,
                            ],
                          ),
                          transitionBuilder: (child, anim) {
                            final expectedKey = ValueKey<String>('${wide ? 'wide' : 'narrow'}-${_category.name}');
                            final isEntering = child.key == expectedKey;
                            final begin = isEntering
                                ? Offset(0.068 * _categoryDir, 0)
                                : Offset(-0.042 * _categoryDir, 0);
                            return FadeTransition(
                              opacity: CurvedAnimation(
                                parent: anim,
                                curve: const Interval(0.0, 0.92, curve: Curves.easeOut),
                              ),
                              child: SlideTransition(
                                position: Tween<Offset>(begin: begin, end: Offset.zero).animate(anim),
                                child: child,
                              ),
                            );
                          },
                          child: wide
                              ? Row(
                                  key: ValueKey<String>('wide-${_category.name}'),
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.stretch,
                                        children: [
                                          for (final w in leftColumn) ...[w, const SizedBox(height: 16)],
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 20),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.stretch,
                                        children: [
                                          for (final w in rightColumn) ...[w, const SizedBox(height: 16)],
                                        ],
                                      ),
                                    ),
                                  ],
                                )
                              : Column(
                                  key: ValueKey<String>('narrow-${_category.name}'),
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    for (final w in allSections) ...[w, const SizedBox(height: 16)],
                                  ],
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _addQuickSettingsTile(BuildContext context, AndroidBackend backend) async {
    try {
      final res = await backend.requestAddQuickTile();
      if (!context.mounted) return;
      final msg = switch (res) {
        'added' => 'OryvexVPN tile added to Quick Settings',
        'already_added' => 'OryvexVPN tile is already in Quick Settings',
        'unsupported' => 'Open your Quick Settings edit menu to add the OryvexVPN tile',
        _ => 'Quick Settings tile request finished',
      };
      OxToast.show(context, msg);
    } catch (_) {
      if (!context.mounted) return;
      OxToast.show(context, 'Could not request Quick Settings tile', kind: OxToastKind.error);
    }
  }

  Widget _remoteShareSettingsCard(RemoteShareController rs) {
    return AnimatedBuilder(
      animation: rs,
      builder: (context, _) {
        final h = rs.settings.host;
        final g = rs.settings.guest;
        final curMins = RemoteShareHostSettings.normalizeAutoStopMinutes(h.autoStopMinutes);
        return OxSection(
          title: 'Remote Share',
          icon: Icons.cast_connected_rounded,
          children: [
            OxBlock(
              label: 'Auto-Stop Timer (${RemoteShareHostSettings.formatAutoStopDuration(curMins)})',
              hint: 'Automatically turns off Remote Share after the selected duration (5m to 11h 45m).',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final preset in RemoteShareHostSettings.autoStopPresets)
                        ChoiceChip(
                          label: Text(
                            RemoteShareHostSettings.formatAutoStopDuration(preset),
                            style: Ox.body(
                              11.5,
                              weight: FontWeight.w600,
                              color: curMins == preset ? Colors.white : Ox.secondary,
                            ),
                          ),
                          selected: curMins == preset,
                          selectedColor: Ox.accent,
                          backgroundColor: Ox.field,
                          side: BorderSide(color: curMins == preset ? Ox.accent : Ox.hairline),
                          visualDensity: VisualDensity.compact,
                          onSelected: (_) => unawaited(rs.setHostAutoStopMinutes(preset)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Slider(
                          value: curMins.toDouble(),
                          min: 5,
                          max: 705,
                          divisions: 140,
                          label: RemoteShareHostSettings.formatAutoStopDuration(curMins),
                          onChanged: (v) {
                            final rounded = ((v / 5).round() * 5).clamp(5, 705);
                            unawaited(rs.setHostAutoStopMinutes(rounded));
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        RemoteShareHostSettings.formatAutoStopDuration(curMins),
                        style: Ox.code(12, weight: FontWeight.w700, color: Ox.accentHi),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            OxBlock(
              label: 'Max Connected Users (${h.maxConnectedUsers == 0 ? 'Unlimited' : h.maxConnectedUsers})',
              child: Slider(
                value: h.maxConnectedUsers.toDouble().clamp(0, 20),
                min: 0,
                max: 20,
                divisions: 20,
                label: h.maxConnectedUsers == 0 ? 'Unlimited' : '${h.maxConnectedUsers}',
                onChanged: (v) => unawaited(
                  rs.updateSettings(
                    rs.settings.copyWith(host: h.copyWith(maxConnectedUsers: v.round())),
                  ),
                ),
              ),
            ),
            OxBlock(
              label: 'Host Bandwidth Limit (${h.bandwidthLimitMbps == 0 ? 'Unlimited' : '${h.bandwidthLimitMbps} Mbps'})',
              child: Slider(
                value: h.bandwidthLimitMbps.toDouble().clamp(0, 200),
                min: 0,
                max: 200,
                divisions: 40,
                label: h.bandwidthLimitMbps == 0 ? 'Unlimited' : '${h.bandwidthLimitMbps} Mbps',
                onChanged: (v) => unawaited(
                  rs.updateSettings(
                    rs.settings.copyWith(host: h.copyWith(bandwidthLimitMbps: (v / 5).round() * 5)),
                  ),
                ),
              ),
            ),
            SwitchRow(
              title: 'Host UDP Forwarding',
              subtitle: 'Forward UDP packets (gaming, calls, QUIC) over the shared tunnel.',
              value: h.udpForwarding,
              onChanged: (v) => unawaited(
                rs.updateSettings(rs.settings.copyWith(host: h.copyWith(udpForwarding: v))),
              ),
            ),
            SwitchRow(
              title: 'Auto-Reconnect Tunnel',
              subtitle: 'Automatically restore the Cloudflare tunnel if it drops mid-session.',
              value: h.autoReconnectTunnel,
              onChanged: (v) => unawaited(
                rs.updateSettings(rs.settings.copyWith(host: h.copyWith(autoReconnectTunnel: v))),
              ),
            ),
            OxBlock(
              label: 'Tunnel Protocol',
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final proto in RemoteShareTunnelProtocol.values)
                    ChoiceChip(
                      label: Text(
                        proto.label,
                        style: Ox.body(
                          12,
                          weight: FontWeight.w600,
                          color: h.tunnelProtocol == proto ? Colors.white : Ox.secondary,
                        ),
                      ),
                      selected: h.tunnelProtocol == proto,
                      selectedColor: Ox.accent,
                      backgroundColor: Ox.field,
                      side: BorderSide(color: h.tunnelProtocol == proto ? Ox.accent : Ox.hairline),
                      onSelected: (_) => unawaited(
                        rs.updateSettings(rs.settings.copyWith(host: h.copyWith(tunnelProtocol: proto))),
                      ),
                    ),
                ],
              ),
            ),
            OxBlock(
              label: 'Guest Connection Mode',
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final mode in RemoteShareGuestConnectionMode.values)
                    ChoiceChip(
                      label: Text(
                        mode.label,
                        style: Ox.body(
                          12,
                          weight: FontWeight.w600,
                          color: g.connectionMode == mode ? Colors.white : Ox.secondary,
                        ),
                      ),
                      selected: g.connectionMode == mode,
                      selectedColor: Ox.accent,
                      backgroundColor: Ox.field,
                      side: BorderSide(color: g.connectionMode == mode ? Ox.accent : Ox.hairline),
                      onSelected: (_) => unawaited(
                        rs.updateSettings(rs.settings.copyWith(guest: g.copyWith(connectionMode: mode))),
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

}

class _CategoryRail extends StatefulWidget {
  const _CategoryRail({required this.selected, required this.onSelect});
  final _SettingsCategory selected;
  final ValueChanged<_SettingsCategory> onSelect;

  @override
  State<_CategoryRail> createState() => _CategoryRailState();
}

class _CategoryRailState extends State<_CategoryRail> {
  final ScrollController _sc = ScrollController();

  @override
  void dispose() {
    _sc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerSignal: (event) {
        if (event is PointerScrollEvent && _sc.hasClients) {
          final delta = event.scrollDelta.dy != 0 ? event.scrollDelta.dy : event.scrollDelta.dx;
          if (delta != 0) {
            final next = (_sc.offset + delta).clamp(0.0, _sc.position.maxScrollExtent);
            _sc.jumpTo(next);
          }
        }
      },
      child: Container(
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: Ox.field,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Ox.hairlineSoft),
        ),
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(
            dragDevices: const <PointerDeviceKind>{
              PointerDeviceKind.touch,
              PointerDeviceKind.mouse,
              PointerDeviceKind.trackpad,
            },
            scrollbars: false,
          ),
          child: SingleChildScrollView(
            controller: _sc,
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
            child: Row(
              children: [
                for (final cat in _SettingsCategory.values) ...[
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(11),
                      onTap: () => widget.onSelect(cat),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        curve: Curves.easeOutCubic,
                        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                        decoration: BoxDecoration(
                          color: widget.selected == cat ? Ox.blue : Colors.transparent,
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(
                            color: widget.selected == cat ? Ox.blue : Colors.transparent,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              cat.icon,
                              size: 15,
                              color: widget.selected == cat ? Colors.white : Ox.secondary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              cat.label,
                              style: Ox.body(
                                13,
                                weight: FontWeight.w600,
                                color: widget.selected == cat ? Colors.white : Ox.text,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }




}

class _CategoryBanner extends StatelessWidget {
  const _CategoryBanner({required this.category});
  final _SettingsCategory category;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 10, bottom: 2),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Ox.tile,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: Ox.hairlineSoft),
      ),
      child: Row(
        children: [
          Icon(category.icon, size: 15, color: Ox.blue),
          const SizedBox(width: 8),
          Text(category.label, style: Ox.body(13.5, weight: FontWeight.w700, color: Ox.text)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              category.subtitle,
              style: Ox.body(12, color: Ox.secondary),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

/// Full-featured Updates card bound to [UpdateService] (with standalone fallback).
class _Updates extends StatefulWidget {
  const _Updates({required this.controller, this.updates});

  final CoreController controller;
  final UpdateService? updates;

  @override
  State<_Updates> createState() => _UpdatesState();
}

class _UpdatesState extends State<_Updates> {
  bool _fallbackChecking = false;
  bool _fallbackChecked = false;
  UpdateInfo? _fallbackInfo;

  @override
  void initState() {
    super.initState();
    if (widget.updates == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _checkFallback());
    }
  }

  Future<void> _checkFallback() async {
    if (_fallbackChecking) return;
    setState(() => _fallbackChecking = true);
    final port = widget.controller.state == CoreState.connected
        ? widget.controller.settings.socksPort
        : null;
    final info = await checkForUpdate(kAppVersion, socksPort: port, force: true);
    if (!mounted) return;
    setState(() {
      _fallbackChecking = false;
      _fallbackChecked = true;
      _fallbackInfo = info;
    });
    if (info == null) {
      OxToast.show(context, 'Update check failed. Try again.');
    } else if (info.updateAvailable) {
      OxToast.show(context, 'Version ${info.latestVersion} is available!');
    } else {
      OxToast.show(context, 'You are on the latest version (v$kAppVersion)');
    }
  }

  Future<void> _runManualUpdateCheck(UpdateService u) async {
    await u.check(force: true, manual: true);
    if (!mounted) return;
    if (u.status == UpdateStatus.available && u.latest != null) {
      OxToast.show(context, 'Update v${u.latest!.version} is available!');
    } else if (u.status == UpdateStatus.upToDate) {
      OxToast.show(context, 'You are on the latest version (v$kAppVersion)');
    } else if (u.status == UpdateStatus.failed) {
      OxToast.show(context, u.error ?? 'Update check failed. Try again.');
    }
  }

  String _formatCheckedAt(DateTime? dt) {
    if (dt == null) return 'Never';
    final diff = DateTime.now().difference(dt);
    if (diff.inSeconds < 45) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.updates;
    if (u == null) {
      final i = _fallbackInfo;
      final statusText = _fallbackChecking
          ? 'Checking…'
          : (!_fallbackChecked
              ? 'Version $kAppVersion'
              : (i == null
                  ? 'Update check failed. Try again.'
                  : (i.updateAvailable ? 'Version ${i.latestVersion} is available' : 'Up to date')));
      return OxSection(
        title: 'Updates',
        icon: Icons.system_update_alt_rounded,
        footer: 'The latest official releases are available at oryvex.top/downloads.',
        children: [
          NavRow(
            title: 'Check for updates',
            value: statusText,
            icon: i?.updateAvailable == true ? Icons.new_releases_rounded : Icons.system_update_alt_rounded,
            iconColor: i?.updateAvailable == true ? Ox.warn : null,
            onTap: _fallbackChecking ? null : _checkFallback,
          ),
          if (i != null && i.updateAvailable)
            NavRow(
              title: 'Download version ${i.latestVersion}',
              value: 'Open release',
              icon: Icons.new_releases_rounded,
              iconColor: Ox.warn,
              onTap: () => openExternal(i.releaseUrl),
            ),
          if (i != null && i.updateAvailable)
            NavRow(
              title: 'Copy download link',
              value: 'v${i.latestVersion}',
              icon: Icons.link_rounded,
              onTap: () {
                Clipboard.setData(ClipboardData(text: i.releaseUrl));
                OxToast.show(context, 'Release link copied');
              },
            ),
        ],
      );
    }

    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[u, widget.controller]),
      builder: (context, _) {
        final latest = u.latest;
        final checking = u.status == UpdateStatus.checking;
        final hasUpdate = u.updateAvailable && latest != null;
        final skipped = u.isSkipped;
        final phase = u.downloadPhase;
        final isDownloading = phase == UpdateDownloadPhase.downloading;
        final isPaused = phase == UpdateDownloadPhase.paused;
        final isDownloaded = phase == UpdateDownloadPhase.downloaded;
        final isInstalling = phase == UpdateDownloadPhase.installing;
        final isFailed = phase == UpdateDownloadPhase.failed;
        final asset = u.bestAsset;
        final assetSize = u.formattedAssetSize;

        final statusLabel = switch (u.status) {
          UpdateStatus.checking => 'Checking…',
          UpdateStatus.available => skipped
              ? 'v${latest?.version ?? ''} available (Skipped)'
              : 'v${latest?.version ?? ''} available',
          UpdateStatus.upToDate => 'Up to date (v$kAppVersion)',
          UpdateStatus.failed => u.error ?? 'Update check failed',
          UpdateStatus.idle => 'Version $kAppVersion',
        };

        final accent = hasUpdate
            ? (isDownloaded || isInstalling
                ? Ox.success
                : (isPaused ? Ox.warn : (isFailed ? Ox.danger : Ox.blue)))
            : (u.status == UpdateStatus.failed ? Ox.danger : Ox.ok);

        return OxSection(
          title: 'Updates',
          icon: Icons.system_update_alt_rounded,
          footer: 'Current version: v$kAppVersion · Last checked: ${_formatCheckedAt(u.checkedAt)}'
              '${latest != null ? ' · Source: ${u.resolvedFromMirror ? 'Mirror' : 'oryvex.top'}' : ''}',
          children: [
            NavRow(
              title: 'Check for updates',
              value: statusLabel,
              icon: hasUpdate
                  ? Icons.new_releases_rounded
                  : (checking ? Icons.sync_rounded : Icons.system_update_alt_rounded),
              iconColor: hasUpdate ? accent : (u.status == UpdateStatus.failed ? Ox.danger : null),
              onTap: () => unawaited(_runManualUpdateCheck(u)),
            ),
            SwitchRow(
              title: 'Check automatically',
              subtitle: 'Look for new releases on launch and every hour',
              value: widget.controller.settings.checkUpdates,
              onChanged: (v) => u.setAutoCheck(v),
            ),
            if (hasUpdate) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Ox.canvas,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: accent.withValues(alpha: 0.42), width: 1.1),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: accent.withValues(alpha: 0.4)),
                            ),
                            child: Text(
                              'v${latest.version}',
                              style: Ox.code(11.5, weight: FontWeight.w700, color: accent),
                            ),
                          ),
                          if (u.resolvedFromMirror)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: Ox.blueWash,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: Ox.blue.withValues(alpha: 0.35)),
                              ),
                              child: Text(
                                'Mirror',
                                style: Ox.body(10.5, weight: FontWeight.w600, color: Ox.link),
                              ),
                            ),
                          if (skipped)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: Ox.warn.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: Ox.warn.withValues(alpha: 0.35)),
                              ),
                              child: Text(
                                'Skipped',
                                style: Ox.body(10.5, weight: FontWeight.w600, color: Ox.warn),
                              ),
                            ),
                          if (latest.formattedPublishedDate != null)
                            Text(
                              latest.formattedPublishedDate!,
                              style: Ox.code(11, color: Ox.tertiary),
                            ),
                        ],
                      ),
                      if (asset != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          assetSize.isNotEmpty ? '${asset.name} · $assetSize' : asset.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Ox.code(11, color: Ox.secondary),
                        ),
                      ],
                      if (latest.notes.trim().isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          constraints: const BoxConstraints(maxHeight: 165),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Ox.field,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Ox.hairline),
                          ),
                          child: SingleChildScrollView(
                            child: RichMarkdownBlock(
                              latest.notes.trim(),
                              baseStyle: Ox.body(12.5, color: Ox.secondary, height: 1.45),
                            ),
                          ),
                        ),
                      ],
                      if (isDownloading || isPaused || isDownloaded || isInstalling) ...[
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Text(
                              isDownloaded || isInstalling
                                  ? '100%'
                                  : (u.downloadPercent != null ? '${u.downloadPercent}%' : '…'),
                              style: Ox.code(13, weight: FontWeight.w700, color: accent),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                u.formattedDownloadSize,
                                style: Ox.code(11.5, color: Ox.secondary),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Text(
                              isDownloaded || isInstalling
                                  ? 'Ready'
                                  : (isPaused ? 'Paused' : u.formattedDownloadSpeed),
                              style: Ox.code(11.5, weight: FontWeight.w600, color: accent),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: (isDownloaded || isInstalling) ? 1.0 : u.downloadProgress,
                            minHeight: 6,
                            backgroundColor: Ox.border,
                            valueColor: AlwaysStoppedAnimation<Color>(accent),
                          ),
                        ),
                      ],
                      if (isFailed && (u.downloadError ?? '').isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(
                          u.downloadError!,
                          style: Ox.body(12, color: Ox.danger),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (isDownloading) ...[
                            _UpdateCardButton(
                              label: 'View Progress',
                              icon: Icons.open_in_full_rounded,
                              color: Ox.blue,
                              filled: true,
                              onTap: u.requestDownloadModal,
                            ),
                            _UpdateCardButton(
                              label: 'Pause',
                              icon: Icons.pause_rounded,
                              color: Ox.warn,
                              onTap: u.pauseDownload,
                            ),
                          ] else if (isPaused) ...[
                            _UpdateCardButton(
                              label: 'Resume',
                              icon: Icons.play_arrow_rounded,
                              color: Ox.blue,
                              filled: true,
                              onTap: () => u.resumeDownload(),
                            ),
                            _UpdateCardButton(
                              label: 'Cancel',
                              icon: Icons.close_rounded,
                              color: Ox.secondary,
                              onTap: u.cancelDownload,
                            ),
                          ] else if (isDownloaded || isInstalling) ...[
                            _UpdateCardButton(
                              label: Platform.isAndroid ? 'Install APK' : 'Open Installer',
                              icon: Platform.isAndroid ? Icons.install_mobile_rounded : Icons.open_in_new_rounded,
                              color: Ox.success,
                              filled: true,
                              onTap: isInstalling ? null : () => u.openDownloadedInstaller(),
                            ),
                            if (!Platform.isAndroid)
                              _UpdateCardButton(
                                label: 'Folder',
                                icon: Icons.folder_open_rounded,
                                color: Ox.secondary,
                                onTap: () => u.openDownloadedFolder(),
                              ),
                          ] else ...[
                            _UpdateCardButton(
                              label: isFailed ? 'Retry Download' : 'Download & Install',
                              icon: isFailed ? Icons.refresh_rounded : Icons.download_rounded,
                              color: Ox.blue,
                              filled: true,
                              onTap: () {
                                if (isFailed) {
                                  u.startDownload(forceRestart: true);
                                }
                                u.requestDownloadModal();
                              },
                            ),
                            _UpdateCardButton(
                              label: 'Full Notes',
                              icon: Icons.article_outlined,
                              color: Ox.secondary,
                              onTap: u.requestUpdateModal,
                            ),
                            _UpdateCardButton(
                              label: skipped ? 'Unskip' : 'Skip v${latest.version}',
                              icon: skipped ? Icons.notifications_active_outlined : Icons.notifications_off_outlined,
                              color: skipped ? Ox.warn : Ox.secondary,
                              onTap: () => skipped ? u.unskip() : u.skipLatest(),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              NavRow(
                title: 'Open release page',
                value: 'v${latest.version}',
                icon: Icons.open_in_new_rounded,
                onTap: () => u.openReleasePage(),
              ),
              NavRow(
                title: 'Copy download link',
                value: asset?.name ?? 'v${latest.version}',
                icon: Icons.link_rounded,
                onTap: () {
                  Clipboard.setData(ClipboardData(text: u.directDownloadUrl));
                  OxToast.show(context, 'Download link copied');
                },
              ),
              if (latest.checksumUrl != null)
                NavRow(
                  title: 'Verify SHA-256 checksums',
                  value: 'SHA256SUMS.txt',
                  icon: Icons.verified_user_outlined,
                  onTap: () => u.openChecksumPage(),
                ),
            ],
          ],
        );
      },
    );
  }
}

class _UpdateCardButton extends StatelessWidget {
  const _UpdateCardButton({
    required this.label,
    required this.icon,
    required this.color,
    this.filled = false,
    this.onTap,
  });

  final String label;
  final IconData icon;
  final Color color;
  final bool filled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: filled ? color : color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
          border: filled ? null : Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: filled ? Colors.white : color),
            const SizedBox(width: 6),
            Text(
              label,
              style: Ox.body(
                12.5,
                weight: FontWeight.w600,
                color: filled ? Colors.white : color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}


class _MasqueSniPresetRow extends StatefulWidget {
  const _MasqueSniPresetRow({
    required this.selected,
    required this.controller,
    required this.onSelected,
    this.includeAuto = false,
  });

  final String selected;
  final CoreController controller;
  final ValueChanged<String> onSelected;
  final bool includeAuto;

  @override
  State<_MasqueSniPresetRow> createState() => _MasqueSniPresetRowState();
}

class _MasqueSniPresetRowState extends State<_MasqueSniPresetRow> {
  bool _syncing = false;

  Future<void> _syncMirror() async {
    if (_syncing) return;
    setState(() => _syncing = true);
    try {
      final socks = widget.controller.state == CoreState.connected &&
              !widget.controller.settings.bypassOnly &&
              !widget.controller.settings.veyloOnly
          ? widget.controller.settings.socksPort
          : null;
      await NetworkConfigService.refreshInBackground(
        socksPort: socks,
        force: true,
      );
      if (!mounted) return;
      final count = NetworkConfigService.current.masqueSniList.length;
      final src = NetworkConfigService.source;
      OxToast.show(
        context,
        src == NetworkConfigSource.mirror
            ? 'Synced $count MASQUE SNI presets from mirror.'
            : 'Mirror unreachable — using ${src == NetworkConfigSource.cache ? 'cached' : 'built-in'} SNI list ($count).',
        kind: src == NetworkConfigSource.mirror ? OxToastKind.success : OxToastKind.warn,
      );
    } catch (_) {
      if (mounted) {
        OxToast.show(context, 'Could not refresh SNI list from mirror.', kind: OxToastKind.error);
      }
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final snis = NetworkConfigService.current.masqueSniList;
    final src = NetworkConfigService.source;
    final srcLabel = switch (src) {
      NetworkConfigSource.mirror => 'Mirror',
      NetworkConfigSource.cache => 'Cache',
      NetworkConfigSource.builtin => 'Built-in',
    };
    final srcColor = switch (src) {
      NetworkConfigSource.mirror => Ox.ok,
      NetworkConfigSource.cache => Ox.blue,
      NetworkConfigSource.builtin => Ox.secondary,
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('SNI Presets', style: Ox.body(13, weight: FontWeight.w600, color: Ox.secondary)),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: srcColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: srcColor.withValues(alpha: 0.35)),
                ),
                child: Text(srcLabel, style: Ox.body(11, weight: FontWeight.w600, color: srcColor)),
              ),
              const Spacer(),
              Pressable(
                onTap: _syncing ? null : _syncMirror,
                semanticLabel: 'Sync SNI presets from mirror',
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_syncing)
                        const SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(strokeWidth: 1.8),
                        )
                      else
                        Icon(Icons.sync_rounded, size: 14, color: Ox.blue),
                      const SizedBox(width: 5),
                      Text(
                        _syncing ? 'Syncing...' : 'Sync Mirror',
                        style: Ox.body(12, weight: FontWeight.w600, color: Ox.blue),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ChoicePills(
            options: <String, String>{
              if (widget.includeAuto) 'auto': 'Auto (Mirror Pool)',
              for (final h in snis) h: h,
            },
            value: widget.selected,
            onChanged: widget.onSelected,
          ),
        ],
      ),
    );
  }
}

class _PermissionsSection extends StatefulWidget {
  const _PermissionsSection({required this.controller});
  final CoreController controller;

  @override
  State<_PermissionsSection> createState() => _PermissionsSectionState();
}

class _PermissionsSectionState extends State<_PermissionsSection> {
  AppPermissionsStatus _status = const AppPermissionsStatus();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  Future<void> _refresh() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final next = await widget.controller.backend.checkPermissions();
      if (mounted) setState(() => _status = next);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _runAction(Future<bool> Function() action, String okMsg, String failMsg) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final ok = await action();
      final next = await widget.controller.backend.checkPermissions();
      if (!mounted) return;
      setState(() => _status = next);
      OxToast.show(context, ok ? okMsg : failMsg);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _grantAllAndroid() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final b = widget.controller.backend;
      await b.requestVpnPermission();
      await b.requestNotificationPermission();
      final next = await b.checkPermissions();
      if (!mounted) return;
      setState(() => _status = next);
      OxToast.show(
        context,
        next.vpnGranted && next.notificationsGranted
            ? 'Recommended Android permissions granted.'
            : 'Completed permission check. Tap Battery Optimization to prevent background stops.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAndroid = widget.controller.backend.isAndroid;
    return OxSection(
      title: 'Permissions & System Access',
      icon: Icons.verified_user_outlined,
      footer: isAndroid
          ? 'All permissions are requested safely at runtime with zero restricted manifest flags (Google Play Protect safe).'
          : 'OryvexVPN runs as a standard user by default (SmartScreen & AV safe). Elevate via Windows UAC only when using raw WinDivert SNI Spoofing.',
      children: [
        if (isAndroid) ...[
          NavRow(
            title: 'Grant all recommended permissions',
            value: _busy ? 'Checking...' : '1-Tap Setup',
            icon: Icons.done_all_rounded,
            onTap: _grantAllAndroid,
          ),
          NavRow(
            title: 'VPN Service permission',
            value: _status.vpnGranted ? 'Granted' : 'Tap to grant',
            icon: Icons.vpn_lock_rounded,
            onTap: () => _runAction(
              widget.controller.backend.requestVpnPermission,
              'VPN permission granted.',
              'VPN permission was not granted.',
            ),
          ),
          NavRow(
            title: 'Notifications (Android 13+)',
            value: _status.notificationsGranted ? 'Granted' : 'Tap to allow',
            icon: Icons.notifications_active_outlined,
            onTap: () => _runAction(
              widget.controller.backend.requestNotificationPermission,
              'Notification settings updated.',
              'Could not open notification permission prompt.',
            ),
          ),
          NavRow(
            title: 'Background battery unrestricted',
            value: _status.batteryUnrestricted ? 'Unrestricted' : 'Open Settings',
            icon: Icons.battery_charging_full_rounded,
            onTap: () => _runAction(
              widget.controller.backend.openBatteryOptimizationSettings,
              'Opened Android Battery Optimization settings.',
              'Could not open Battery Optimization settings.',
            ),
          ),
          NavRow(
            title: 'Native SNI Spoofing core (liboryvex_snispoof.so)',
            value: _status.sniSpoofNativeReady ? 'Bundled & Ready' : 'MASQUE Fallback',
            icon: Icons.security_rounded,
            onTap: _refresh,
          ),
          NavRow(
            title: 'Optional Root access (Raw AF_PACKET SNI Spoofing)',
            value: _status.elevatedOrRoot ? 'Root Active' : 'Non-Root Mode',
            icon: Icons.admin_panel_settings_outlined,
            onTap: () => _runAction(
              widget.controller.backend.requestElevatedOrRoot,
              'Root access verified — raw AF_PACKET SNI Spoofing active.',
              'Device is not rooted — non-root MASQUE + fragmented SNI mode stays active.',
            ),
          ),
        ] else ...[
          NavRow(
            title: 'Administrator privileges (WinDivert SNI Spoofing)',
            value: _status.elevatedOrRoot ? 'Elevated (Admin)' : 'Restart as Admin',
            icon: Icons.admin_panel_settings_outlined,
            onTap: _status.elevatedOrRoot
                ? () => OxToast.show(context, 'OryvexVPN is already running as Administrator.')
                : () => _runAction(
                      widget.controller.backend.requestElevatedOrRoot,
                      'Windows UAC prompt launched — approve to start elevated OryvexVPN.',
                      'Elevation canceled or unavailable.',
                    ),
          ),
          NavRow(
            title: 'Native SNI Spoofing core (oryvex-snispoof.exe)',
            value: _status.sniSpoofNativeReady ? 'Ready' : 'Not found in core/',
            icon: Icons.security_rounded,
            onTap: _refresh,
          ),
        ],
        NavRow(
          title: 'Refresh permission status',
          value: _busy ? 'Checking...' : 'Check now',
          icon: Icons.refresh_rounded,
          onTap: _refresh,
        ),
      ],
    );
  }
}
