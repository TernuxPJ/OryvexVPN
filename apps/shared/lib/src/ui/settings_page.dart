import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/android_backend.dart';
import '../core/args.dart';
import '../core/controller.dart';
import '../core/dns_engine.dart';
import '../core/xray_engine.dart';
import '../core/platform_links.dart';
import '../core/settings.dart';
import '../core/update_check.dart';
import 'theme.dart';
import 'widgets/brand.dart';
import 'widgets/bypass_list.dart';
import 'widgets/changelogs_dialog.dart';
import 'widgets/cloudflare_relay_setup.dart';
import 'widgets/motion.dart';
import 'widgets/ox_toast.dart';
import 'widgets/route_about.dart';
import 'widgets/section.dart';
import 'widgets/tor_exit_picker.dart';

enum _SettingsCategory {
  all('All', 'Every setting organized by topic', Icons.grid_view_rounded),
  general('General', 'Launch, reconnect & window behavior', Icons.widgets_outlined),
  connection('Connection', 'Protocol, carrier, obfuscation & exits', Icons.alt_route_rounded),
  xray('Xray', 'VLESS/VMess/Trojan routing, DoH, MTU, Mux & Fragment', Icons.hub_rounded),
  proxyVpn('Proxy & VPN', 'Local ports, Android VPN & system proxy', Icons.lan_rounded),
  advanced('Advanced', 'Peer override, tunnel DNS & logs', Icons.code_rounded),
  system('System', 'Changelogs, updates & about OryvexVPN', Icons.info_outline_rounded);

  const _SettingsCategory(this.label, this.subtitle, this.icon);
  final String label;
  final String subtitle;
  final IconData icon;
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.controller});

  final CoreController controller;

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
            NavRow(
              title: 'Bypass List',
              value: Choices.protocols[s.protocol] ?? '',
              icon: Icons.checklist_rounded,
              onTap: () => showBypassList(
                context,
                protocol: s.protocol,
                socksPort: c.state == CoreState.connected && !s.dnsOnly ? s.socksPort : null,
              ),
            ),
            if (!s.noTunnel && (usesMasqueCarrier(s.protocol) || s.protocol == 'auto'))
              ChoiceRow(
                label: 'MASQUE carrier',
                segmented: true,
                options: Choices.transports,
                value: s.transport,
                hint: Choices.transportHints[s.transport],
                onChanged: (v) => set((x) => x.transport = v),
              ),
            if (!s.noTunnel)
              ChoiceRow(
                label: 'Scan',
                options: Choices.scans,
                value: s.scan,
                hint: Choices.scanHints[s.scan],
                onChanged: (v) => set((x) => x.scan = v),
              ),
            if (!s.noTunnel)
              ChoiceRow(
                label: 'Obfuscation',
                options: Choices.noizes,
                value: s.noize,
                hint: 'Try this when the default route is blocked or unreliable.',
                onChanged: (v) => set((x) => x.noize = v),
              ),
            if (!s.noTunnel)
              ChoiceRow(
                label: 'IP version',
                segmented: true,
                options: Choices.ips,
                value: s.ip,
                onChanged: (v) => set((x) => x.ip = v),
              ),
            if (!s.noTunnel)
              SwitchRow(
                title: 'Fragment the TLS ClientHello',
                subtitle: 'Can help when a firewall resets the TLS handshake.',
                value: s.fragment,
                onChanged: (v) => set((x) => x.fragment = v),
              ),
            if (!s.noTunnel)
              SwitchRow(
                title: 'Prefer the last working gateway',
                subtitle: 'Try the most recently successful gateway first.',
                value: s.quickReconnect,
                onChanged: (v) => set((x) => x.quickReconnect = v),
              ),
            if (s.bypassOnly)
              ChoiceRow(
                label: 'IP version',
                segmented: true,
                options: Choices.ips,
                value: s.ip,
                onChanged: (v) => set((x) => x.ip = v),
              ),
            if (s.bypassOnly)
              SwitchRow(
                title: 'Own DNS resolver',
                subtitle: 'Look names up through encrypted DNS, so a blocked or poisoned answer cannot send you astray.',
                value: s.bypassDoh,
                onChanged: (v) => set((x) => x.bypassDoh = v),
              ),
            if (s.bypassOnly)
              SwitchRow(
                title: 'Force TCP (drop QUIC)',
                subtitle: 'Browsers fall back to TCP, where the bypass works. Turn off only if a site needs QUIC.',
                value: s.bypassDropQuic,
                onChanged: (v) => set((x) => x.bypassDropQuic = v),
              ),
          ],
        );

        final torExitSection = s.usesTorExit
            ? OxSection(
                title: s.towixOnly ? 'Towix Core' : 'Tor exit',
                icon: Icons.public_rounded,
                footer: 'Towix Core automatically probes built-in & live bridges, rotates batches on failure, and retries until connected.',
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 12),
                    child: TorExitPicker(controller: c),
                  ),
                  SwitchRow(
                    title: 'Strict exit country',
                    subtitle: 'Fail instead of leaving from another country if the chosen country does not answer.',
                    value: s.torExitStrict,
                    onChanged: (v) => set((x) => x.torExitStrict = v),
                  ),
                ],
              )
            : null;

        final foxSection = s.foxOnly
            ? OxSection(
                title: 'Fox connection',
                icon: Icons.public_rounded,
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
              )
            : null;

        final dnsResolversSection = OxSection(
          title: 'DNS resolvers & live race',
          icon: Icons.dns_rounded,
          footer: 'Used by the DNS connection mode. Only DNS lookups pass through the resolver while game and app traffic stays direct.',
          children: [
            SwitchRow(
              title: 'Auto-select fastest DNS on connect',
              subtitle: 'Race enabled resolvers with live UDP port-53 queries and pick the lowest-latency Primary & Secondary.',
              value: s.dnsAutoSelect,
              onChanged: (v) => set((x) => x.dnsAutoSelect = v),
            ),
            NavRow(
              title: c.dnsRacing ? 'Racing DNS resolvers…' : 'Run live DNS race now',
              value: c.dnsRaceResults.isNotEmpty
                  ? '${DirectDnsEngine.rank(c.dnsRaceResults).length} live'
                  : 'Test latency',
              icon: Icons.speed_rounded,
              iconColor: const Color(0xFF3B82F6),
              onTap: c.dnsRacing
                  ? null
                  : () async {
                      final results = await c.runDnsRace(applyWinner: true);
                      if (!context.mounted) return;
                      final ranked = DirectDnsEngine.rank(results);
                      if (ranked.isNotEmpty) {
                        final top = ranked.first;
                        OxToast.show(
                          context,
                          'Fastest DNS: ${top.server.name} (${top.server.ip}) · ${top.medianMs} ms',
                        );
                      } else {
                        OxToast.show(context, 'No DNS resolver answered the race.', kind: OxToastKind.error);
                      }
                    },
            ),
            FieldRow(
              label: 'Primary DNS (IPv4)',
              hint: 'Auto or e.g. 10.202.10.10',
              value: s.dnsPrimary,
              mono: true,
              onChanged: (v) => set((x) => x.dnsPrimary = v.trim()),
            ),
            FieldRow(
              label: 'Secondary DNS (IPv4)',
              hint: 'Optional fallback, e.g. 10.202.10.11',
              value: s.dnsSecondary,
              mono: true,
              onChanged: (v) => set((x) => x.dnsSecondary = v.trim()),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Built-in resolvers', style: Ox.body(13.5, weight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Text(
                    'Tap to include or exclude each built-in gaming, anti-sanction, or public resolver from races.',
                    style: Ox.body(12, color: Ox.secondary),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: [
                      for (final srv in DirectDnsEngine.defaults)
                        _ResolverToggleChip(
                          server: srv,
                          enabled: !s.dnsDisabledDefaults.contains(srv.ip),
                          onTap: () => set((x) {
                            final next = List<String>.of(x.dnsDisabledDefaults);
                            if (next.contains(srv.ip)) {
                              next.remove(srv.ip);
                            } else {
                              next.add(srv.ip);
                            }
                            x.dnsDisabledDefaults = next;
                          }),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            FieldRow(
              label: 'Custom DNS servers (IP Name, one per line)',
              hint: '1.1.1.1 MyDNS',
              value: s.dnsUserList,
              mono: true,
              onChanged: (v) => set((x) => x.dnsUserList = v),
            ),
            FieldRow(
              label: 'Race test domains',
              hint: 'api.steampowered.com, epicgames.com, ea.com',
              value: s.dnsRaceDomains.replaceAll('\n', ', '),
              mono: true,
              onChanged: (v) => set((x) => x.dnsRaceDomains = v.replaceAll(',', '\n')),
            ),
            NavRow(
              title: 'Reset Direct / DNS defaults',
              value: 'Restore factory list',
              icon: Icons.restart_alt_rounded,
              onTap: () {
                set((x) => x.resetDirectDnsDefaults());
                OxToast.show(context, 'Direct / DNS settings reset to defaults');
              },
            ),
          ],
        );

        final directRoutingSection = OxSection(
          title: 'Direct routing & DoH',
          icon: Icons.route_rounded,
          children: [
            ChoiceRow(
              label: 'Direct scan mode',
              segmented: true,
              options: DirectDnsEngine.scanModes,
              value: s.dnsScanMode,
              onChanged: (v) => set((x) => x.dnsScanMode = v),
            ),
            ChoiceRow(
              label: 'Unfiltered DoH preset',
              options: DirectDnsEngine.unfilteredDohPresets,
              value: DirectDnsEngine.unfilteredDohPresets.containsKey(s.dnsUnfiltered)
                  ? s.dnsUnfiltered
                  : DirectDnsEngine.defaultUnfilteredDns,
              onChanged: (v) => set((x) => x.dnsUnfiltered = v),
            ),
            FieldRow(
              label: 'Unfiltered DNS / DoH URL',
              hint: 'https://1.1.1.1/dns-query',
              value: s.dnsUnfiltered,
              mono: true,
              onChanged: (v) => set((x) => x.dnsUnfiltered = v.trim()),
            ),
            FieldRow(
              label: 'Domestic DNS',
              hint: 'localhost',
              value: s.dnsDomestic,
              mono: true,
              onChanged: (v) => set((x) => x.dnsDomestic = v.trim().isEmpty ? 'localhost' : v.trim()),
            ),
            SwitchRow(
              title: 'Keep Iran domestic traffic direct',
              subtitle: 'Bypass tunneling for local Iranian domains and services.',
              value: s.dnsIranDirect,
              onChanged: (v) => set((x) => x.dnsIranDirect = v),
            ),
            SwitchRow(
              title: 'Block QUIC (UDP 443)',
              subtitle: 'Force browsers onto TCP so TLS/DNS rules apply reliably.',
              value: s.dnsBlockQuic,
              onChanged: (v) => set((x) => x.dnsBlockQuic = v),
            ),
            SwitchRow(
              title: 'Enable IPv6 in Direct / DNS',
              subtitle: 'Allow IPv6 lookups alongside IPv4.',
              value: s.dnsIpv6,
              onChanged: (v) => set((x) => x.dnsIpv6 = v),
            ),
            SwitchRow(
              title: 'UDP noise padding',
              subtitle: 'Send lightweight decoy packets before UDP flows.',
              value: s.dnsUdpNoise,
              onChanged: (v) => set((x) => x.dnsUdpNoise = v),
            ),
          ],
        );

        final directFragmentSection = OxSection(
          title: 'Direct fragmentation',
          icon: Icons.grain_rounded,
          footer: 'Fine-grained TLS ClientHello, second-stage, and TCP stream split profiles.',
          children: [
            SwitchRow(
              title: 'Enable TLS ClientHello fragment',
              subtitle: 'Split initial TLS handshake packets to resist SNI resets.',
              value: s.dnsFragmentEnabled,
              onChanged: (v) => set((x) => x.dnsFragmentEnabled = v),
            ),
            ChoiceRow(
              label: 'ClientHello variant',
              segmented: true,
              options: DirectDnsEngine.fragmentVariants,
              value: s.dnsFragmentVariant,
              onChanged: (v) => set((x) {
                x.dnsFragmentVariant = v;
                x.dnsHelloLengths = v == DirectDnsEngine.variantB
                    ? DirectDnsEngine.helloLengthsB
                    : DirectDnsEngine.helloLengthsA;
              }),
            ),
            FieldRow(
              label: 'Hello split lengths',
              hint: '6,98,1',
              value: s.dnsHelloLengths,
              mono: true,
              onChanged: (v) => set((x) => x.dnsHelloLengths = DirectDnsEngine.cleanRangeList(v, DirectDnsEngine.helloLengthsA)),
            ),
            FieldRow(
              label: 'Hello split delays (ms)',
              hint: '0',
              value: s.dnsHelloDelays,
              mono: true,
              onChanged: (v) => set((x) => x.dnsHelloDelays = DirectDnsEngine.cleanRangeList(v, '0')),
            ),
            FieldRow(
              label: 'Hello max split (0–1000)',
              value: '${s.dnsHelloMaxSplit}',
              number: true,
              onChanged: (v) => set((x) => x.dnsHelloMaxSplit = boundedInt(v, 0, 0, 1000)),
            ),
            SwitchRow(
              title: 'Second-stage fragmentation',
              subtitle: 'Apply secondary packet splitting after ClientHello.',
              value: s.dnsSecondStageEnabled,
              onChanged: (v) => set((x) => x.dnsSecondStageEnabled = v),
            ),
            if (s.dnsSecondStageEnabled) ...[
              FieldRow(
                label: 'Second-stage lengths',
                hint: '114,1',
                value: s.dnsSecondLengths,
                mono: true,
                onChanged: (v) => set((x) => x.dnsSecondLengths = DirectDnsEngine.cleanRangeList(v, '114,1')),
              ),
              FieldRow(
                label: 'Second-stage delays (ms)',
                hint: '1',
                value: s.dnsSecondDelays,
                mono: true,
                onChanged: (v) => set((x) => x.dnsSecondDelays = DirectDnsEngine.cleanRangeList(v, '1')),
              ),
              FieldRow(
                label: 'Second-stage max split (0–1000)',
                value: '${s.dnsSecondMaxSplit}',
                number: true,
                onChanged: (v) => set((x) => x.dnsSecondMaxSplit = boundedInt(v, 11, 0, 1000)),
              ),
            ],
            SwitchRow(
              title: 'TCP stream fragmentation',
              subtitle: 'Split raw TCP payload segments on filtered routes.',
              value: s.dnsTcpFragmentEnabled,
              onChanged: (v) => set((x) => x.dnsTcpFragmentEnabled = v),
            ),
            if (s.dnsTcpFragmentEnabled) ...[
              FieldRow(
                label: 'TCP split lengths',
                hint: '1',
                value: s.dnsTcpLengths,
                mono: true,
                onChanged: (v) => set((x) => x.dnsTcpLengths = DirectDnsEngine.cleanRangeList(v, '1')),
              ),
              FieldRow(
                label: 'TCP split delays (ms)',
                hint: '1',
                value: s.dnsTcpDelays,
                mono: true,
                onChanged: (v) => set((x) => x.dnsTcpDelays = DirectDnsEngine.cleanRangeList(v, '1')),
              ),
              FieldRow(
                label: 'TCP max split (0–1000)',
                value: '${s.dnsTcpMaxSplit}',
                number: true,
                onChanged: (v) => set((x) => x.dnsTcpMaxSplit = boundedInt(v, 201, 0, 1000)),
              ),
            ],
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
                                ? const Color(0xFF0A6CFF).withValues(alpha: 0.20)
                                : Ox.field,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: s.xrayPingUrl == preset.$2
                                  ? const Color(0xFF3B82F6)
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
                hint: 'How many Xray configs to test at the same time.',
                value: s.xrayPingConcurrency.toString(),
                options: const <String, String>{
                  '2': '2',
                  '4': '4',
                  '6': '6',
                  '8': '8',
                },
                onChanged: (v) => set((x) => x.xrayPingConcurrency = int.tryParse(v) ?? 4),
              ),
            ],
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
              subtitle: 'Show more detail in Activity to help troubleshoot connection issues.',
              value: s.verbose,
              onChanged: (v) => set((x) => x.verbose = v),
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

        final leftColumn = <Widget>[
          if (show(_SettingsCategory.general)) ...[
            if (_category == _SettingsCategory.all) const _CategoryBanner(category: _SettingsCategory.general),
            generalSection,
          ],
          if (show(_SettingsCategory.connection)) ...[
            if (_category == _SettingsCategory.all) const _CategoryBanner(category: _SettingsCategory.connection),
            connectionSection,
            if (torExitSection != null) torExitSection,
            if (foxSection != null) foxSection,
          ],
        );
  }
}

/// Checks the latest GitHub release and shows whether a newer version is out.
class _Updates extends StatefulWidget {
  const _Updates();

  @override
  State<_Updates> createState() => _UpdatesState();
}

class _UpdatesState extends State<_Updates> {
  bool _checking = false;
  bool _checked = false;
  UpdateInfo? _info;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  Future<void> _check() async {
    if (_checking) return;
    setState(() => _checking = true);
    final info = await checkForUpdate(kAppVersion);
    if (!mounted) return;
    setState(() {
      _checking = false;
      _checked = true;
      _info = info;
    });
  }

  String get _status {
    if (_checking) return 'Checking…';
    if (!_checked) return 'Version $kAppVersion';
    final i = _info;
    if (i == null) return 'Update check failed. Try again.';
    if (i.updateAvailable) return 'Version ${i.latestVersion} is available';
    return 'Up to date';
  }

  @override
  Widget build(BuildContext context) {
    final i = _info;
    return OxSection(
      title: 'Updates',
      icon: Icons.system_update_alt_rounded,
      footer: 'The latest official releases are available at oryvex.top/downloads.',
      children: [
        NavRow(
          title: 'Check for updates',
          value: _status,
          icon: i?.updateAvailable == true
              ? Icons.new_releases_rounded
              : Icons.system_update_alt_rounded,
          iconColor: i?.updateAvailable == true ? Ox.warn : null,
          onTap: _checking ? null : _check,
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
}
