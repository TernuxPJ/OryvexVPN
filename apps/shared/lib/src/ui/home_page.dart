import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../core/args.dart';
import '../core/controller.dart';
import '../core/network_config_service.dart';
import '../core/settings.dart';
import 'theme.dart';
import 'widgets/brand.dart';
import 'widgets/bypass_controls.dart';
import 'widgets/veylo_controls.dart';
import 'widgets/notice_banners.dart';
import 'widgets/motion.dart';
import 'widgets/my_location_card.dart';
import 'widgets/orb.dart';
import 'widgets/ox_toast.dart';
import 'widgets/ping_card.dart';
import 'widgets/route_about.dart';
import 'widgets/section.dart';
import 'widgets/sparkline.dart';
import 'widgets/steps_view.dart';
import 'widgets/tor_exit_picker.dart' show CountryFlag, TorExitPicker;
import 'widgets/custom_sni_card.dart';
import 'widgets/mitm_controls.dart';
import 'widgets/shard_controls.dart';
import 'widgets/xray_controls.dart';
import 'widgets/astral_controls.dart';
import 'widgets/umbra_controls.dart';
import 'widgets/fox_controls.dart';
import 'widgets/lan_share_modal.dart';
import 'widgets/mirror_test_modal.dart';
import 'widgets/network_doctor_modal.dart';
import 'widgets/astral_relay_card.dart';
import 'widgets/towix_relay_card.dart';

/// The Connect page: a connection panel (where you stand, the orb, one action) beside a live
/// dashboard (progress, numbers, route). Side by side on wide windows, stacked on narrow ones.
class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.controller, this.onOpenActivity, this.showHeader = true, this.showPingCard = true});

  final CoreController controller;
  final VoidCallback? onOpenActivity;

  /// The brand row at the top. Off when a navigation bar already shows it.
  final bool showHeader;

  /// Whether to render the Latency/Ping card on HomePage (false on desktop where it lives in the sidebar).
  final bool showPingCard;

  /// Widest the page content grows; past this it stays centred.
  static const maxContent = 1340.0;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final c = controller;
        final pad = MediaQuery.paddingOf(context);
        final busy = c.state == CoreState.starting ||
            c.state == CoreState.connecting ||
            c.state == CoreState.reconnecting;

        return LayoutBuilder(
          builder: (context, box) {
            final side = box.maxWidth < 400 ? 12.0 : (box.maxWidth < 760 ? 16.0 : 24.0);
            final content = math.max(0.0, math.min(box.maxWidth - side * 2, maxContent));
            final wide = content >= 820;
            final colGap = content >= 1040 ? 14.0 : 12.0;
            final panelWidth = wide ? (content - colGap) * 10 / 21 : content;
            final orbSize = wide
                ? (panelWidth * 0.42).clamp(152.0, 188.0)
                : (panelWidth * 0.44).clamp(142.0, 178.0);

            final panel = RepaintBoundary(
              child: _ConnectionPanel(
                controller: c,
                orbSize: orbSize,
                compact: panelWidth < 520,
                onOpenActivity: onOpenActivity,
              ),
            );
            final steps = _Collapsible(
              show: busy,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: StepsView(plan: c.plan, stageSince: c.stageSince, onOpenActivity: onOpenActivity),
              ),
            );
            final myLocation = RepaintBoundary(child: Reveal(delay: const Duration(milliseconds: 70), child: MyLocationCard(controller: c)));
            final pingCard = RepaintBoundary(child: Reveal(delay: const Duration(milliseconds: 110), child: PingCard(controller: c)));
            final stats = RepaintBoundary(child: Reveal(delay: const Duration(milliseconds: 150), child: _Bento(controller: c)));
            final route = RepaintBoundary(child: Reveal(delay: const Duration(milliseconds: 200), child: _RouteAndMode(controller: c)));

            final topConnectionsBar = RepaintBoundary(
              child: _TopConnectionsBar(controller: c),
            );

            final Widget body = wide
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      topConnectionsBar,
                      const SizedBox(height: 10),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 10,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                panel,
                                const SizedBox(height: 10),
                                steps,
                                stats,
                                const SizedBox(height: 10),
                                myLocation,
                                if (showPingCard) ...[const SizedBox(height: 10), pingCard],
                              ],
                            ),
                          ),
                          SizedBox(width: colGap),
                          Expanded(
                            flex: 11,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                route,
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      _DashboardRightExtras(
                        controller: c,
                        onOpenActivity: onOpenActivity,
                        wide: true,
                        colGap: colGap,
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      topConnectionsBar,
                      const SizedBox(height: 10),
                      panel,
                      const SizedBox(height: 10),
                      steps,
                      route,
                      const SizedBox(height: 10),
                      myLocation,
                      if (showPingCard) ...[
                        const SizedBox(height: 10),
                        pingCard,
                      ],
                      const SizedBox(height: 10),
                      stats,
                      const SizedBox(height: 10),
                      _DashboardRightExtras(controller: c, onOpenActivity: onOpenActivity),
                    ],
                  );

            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(box.maxWidth < 380 ? 12.0 : side, pad.top + 16, box.maxWidth < 380 ? 12.0 : side, pad.bottom + 34),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: maxContent),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (showHeader)
                        Container(
                          margin: const EdgeInsets.only(bottom: 16),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: Ox.tile,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: Ox.border, width: 1.0),
                          ),
                          child: Row(
                            children: [
                              const OxMark(size: 26),
                              const SizedBox(width: 10),
                              const Expanded(child: OxWordmark(size: 19)),
                              StatusPill(state: c.state, vpnUp: c.vpnUp),
                            ],
                          ),
                        ),
                      NoticeBanners(controller: c),
                      _Collapsible(
                        show: c.lastError != null,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: _Banner(
                            icon: Icons.error_outline_rounded,
                            color: Ox.danger,
                            message: c.lastError ?? '',
                            onClose: c.dismissError,
                            action: c.hasPortConflict
                                ? Wrap(
                                    spacing: 16,
                                    runSpacing: 6,
                                    children: [
                                      OxLink(
                                        'Inspect & fix port ${c.portConflictPort}',
                                        onTap: c.openPortConflictModal,
                                      ),
                                      if (onOpenActivity != null)
                                        OxLink('View details', onTap: onOpenActivity),
                                    ],
                                  )
                                : (onOpenActivity == null ? null : OxLink('View details', onTap: onOpenActivity)),
                          ),
                        ),
                      ),
                      _Collapsible(
                        show: c.settingsDirty && c.isActive,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: _Banner(
                            icon: Icons.tune_rounded,
                            color: Ox.warn,
                            message: 'Your settings changed. Reconnect to apply them.',
                            action: OxLink('Reconnect', onTap: c.canToggle ? c.reconnect : null),
                          ),
                        ),
                      ),
                      body,
                      const SizedBox(height: 18),
                      const OxCredit(),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

/// The connection panel: status, the orb and the one action, on a tile lit from within by the
/// brand blue. The light grows while connecting, fills the tile once the tunnel is up, and turns
/// amber while a dropped tunnel is being restored.
class _ConnectionPanel extends StatelessWidget {
  const _ConnectionPanel({
    required this.controller,
    required this.orbSize,
    required this.compact,
    this.onOpenActivity,
  });

  final CoreController controller;
  final double orbSize;
  final bool compact;
  final VoidCallback? onOpenActivity;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final on = c.state == CoreState.connected;
    final protocol = c.settings.protocol;
    final dark = Ox.darkMode;
    return AnimatedContainer(
      duration: context.reduceMotion ? Duration.zero : Ox.medium,
      curve: Ox.easeOut,
      padding: EdgeInsets.fromLTRB(compact ? 14 : 18, 14, compact ? 14 : 18, 15),
      decoration: BoxDecoration(
        color: dark ? null : Ox.tile,
        gradient: dark
            ? LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: on
                    ? [
                        Color.lerp(Ox.surfaceTop, Ox.accent, Ox.activeAccentId == 'steel' ? 0.05 : 0.12) ?? Ox.surfaceTop,
                        Ox.surfaceBottom,
                      ]
                    : [Ox.surfaceTop, Ox.surfaceBottom],
              )
            : null,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: on
              ? Ox.accent.withValues(alpha: dark ? 0.48 : 0.55)
              : Ox.border,
          width: 1.0,
        ),
      ),
        child: Column(
          children: [
            Row(
              children: [
                StatusPill(state: c.state, vpnUp: c.vpnUp),
                const Spacer(),
                _RouteChip(label: Choices.protocols[protocol] ?? 'Auto', icon: protocolIcons[protocol]),
              ],
            ),
            const SizedBox(height: 8),
            _Hero(controller: c, orbSize: orbSize, compact: compact, onOpenActivity: onOpenActivity),
          ],
        ),
    );
  }
}

/// The chosen route as a small capsule with its icon, at the top of the connection panel.
class _RouteChip extends StatelessWidget {
  const _RouteChip({required this.label, this.icon});

  final String label;
  final String? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(icon == null ? 12 : 6, 5, 12, 5),
      decoration: BoxDecoration(
        color: Ox.field,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: Ox.hairlineSoft),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            SvgPicture.asset(icon!, package: 'oryvex_shared', width: 20, height: 20),
            const SizedBox(width: 6),
          ],
          Text(label, style: Ox.body(13, weight: FontWeight.w600, color: Ox.secondary)),
        ],
      ),
    );
  }
}

/// Grows open / folds shut around [child] and cross-fades it.
class _Collapsible extends StatelessWidget {
  const _Collapsible({required this.show, required this.child});

  final bool show;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: Ox.medium,
      curve: Ox.easeOut,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: Ox.medium,
        switchInCurve: Ox.easeOut,
        switchOutCurve: Ox.easeIn,
        transitionBuilder: (child, a) => FadeTransition(
          opacity: a,
          child: SlideTransition(
            position: Tween<Offset>(begin: const Offset(0, -0.04), end: Offset.zero).animate(a),
            child: child,
          ),
        ),
        child: show
            ? KeyedSubtree(key: const ValueKey('on'), child: child)
            : const SizedBox(key: ValueKey('off'), width: double.infinity),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.controller, required this.orbSize, required this.compact, this.onOpenActivity});

  final CoreController controller;
  final double orbSize;
  final bool compact;
  final VoidCallback? onOpenActivity;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final s = c.settings;
    final step = c.plan.current;
    final shown = c.routeProtocol;
    final String route;
    if (s.xrayOnly || s.astralOnly) {
      route = c.routeLabel;
    } else if (s.dnsOnly) {
      route = c.routeLabel;
    } else if (s.foxOnly) {
      route = 'Fox · Firefox Account VPN · TCP-only';
    } else if (s.towixOnly) {
      route = '${c.routeLabel} · TCP-only';
    } else if (s.bypassOnly) {
      route = 'Bypass · direct, packets reshaped';
    } else {
      final carrier = usesMasqueCarrier(shown) ? ' over ${Choices.transports[s.transport]}' : '';
      final autoStep = c.autoStepLabel;
      final count = autoStep == null ? '' : ' ($autoStep)';
      route = c.isAuto
          ? 'Auto · ${Choices.protocolLong(shown)}$carrier$count'
          : '${Choices.protocolLong(shown)}$carrier';
    }

    final (String eyebrow, Color eyebrowColor) = switch (c.state) {
      CoreState.stopped => ('Private by Design', Ox.blue),
      CoreState.starting => ('Getting Ready', Ox.blue),
      CoreState.connecting => (step?.title ?? 'Connecting', Ox.blue),
      CoreState.connected => (c.vpnUp ? 'Protected across all apps' : 'Tunnel connected', Ox.blue),
      CoreState.reconnecting => ('Restoring connection', Ox.warn),
      CoreState.stopping => ('Closing the tunnel', Ox.secondary),
    };

    final String sub = switch (c.state) {
      CoreState.connected => c.edge != null && !compact ? 'Via ${c.edge}  ·  $route' : route,
      CoreState.connecting || CoreState.reconnecting => c.isAuto ? route : (step?.detail ?? route),
      CoreState.starting => c.isAuto && c.activeProtocol != null ? route : 'Checking your ports…',
      CoreState.stopping => 'Disconnecting securely…',
      CoreState.stopped => c.isAuto
          ? 'Auto: WireGuard › MASQUE › MASQUE² › Gool'
          : (s.noTunnel ? route : '$route  ·  ${Choices.scans[s.scan]} scan'),
    };

    final countryCode = c.effectiveCountryCode;
    final countryLabel = c.effectiveCountryName;
    final showCountry = c.state == CoreState.connected;

    return Column(
      children: [
        const SizedBox(height: 6),
        BlurSwitcher(
          child: Text(
            eyebrow,
            key: ValueKey<String>('e$eyebrow'),
            textAlign: TextAlign.center,
            style: Ox.eyebrow(color: eyebrowColor),
          ),
        ),
        const SizedBox(height: 6),
        BlurSwitcher(
          child: FittedBox(
            key: ValueKey<CoreState>(c.state),
            fit: BoxFit.scaleDown,
            child: Text(
              c.state.headline,
              textAlign: TextAlign.center,
              maxLines: 1,
              style: Ox.headline(compact ? 25 : 30),
            ),
          ),
        ),
        const SizedBox(height: 10),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 24),
          child: BlurSwitcher(
            duration: const Duration(milliseconds: 300),
            child: Text(
              sub,
              key: ValueKey<String>(sub),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Ox.body(14, color: Ox.secondary),
            ),
          ),
        ),
        _Collapsible(
          show: showCountry,
          child: Padding(
            padding: const EdgeInsets.only(top: 10),
            child: _ConnectedCountryBadge(
              code: countryCode,
              name: (countryLabel != null && c.connectedCity != null && c.connectedCity!.trim().isNotEmpty && !countryLabel.contains(c.connectedCity!.trim()))
                  ? '${c.connectedCity!.trim()}, $countryLabel'
                  : (countryLabel ?? route),
            ),
          ),
        ),
        const SizedBox(height: 8),
        ConnectOrb(
          state: c.state,
          progress: c.plan.progress,
          connectedAt: c.connectedAt,
          countryCode: countryCode,
          size: orbSize,
          onTap: c.canToggle ? () => unawaited(handleConnectTap(context, c)) : null,
        ),
        const SizedBox(height: 10),
        _Cta(
          state: c.state,
          onTap: c.canToggle ? () => unawaited(handleConnectTap(context, c)) : null,
        ),
        const SizedBox(height: 10),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(99),
              onTap: () => unawaited(
                c.updateSettings((x) => x.verifyRealConnection = !x.verifyRealConnection),
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: s.verifyRealConnection ? Ox.blueWash : Ox.field,
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(
                    color: s.verifyRealConnection
                        ? Ox.blue.withValues(alpha: 0.45)
                        : Ox.hairlineSoft,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      s.verifyRealConnection
                          ? Icons.verified_user_rounded
                          : Icons.verified_user_outlined,
                      size: 15,
                      color: s.verifyRealConnection ? Ox.blue : Ox.secondary,
                    ),
                    const SizedBox(width: 7),
                    Text(
                      s.verifyRealConnection
                          ? 'Auto Real Test: ON'
                          : 'Auto Real Test: OFF',
                      style: Ox.body(
                        12.5,
                        weight: FontWeight.w600,
                        color: s.verifyRealConnection ? Ox.link : Ox.secondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (c.state == CoreState.connected)
              InkWell(
                borderRadius: BorderRadius.circular(99),
                onTap: c.testingRealConnection
                    ? null
                    : () => unawaited(c.runManualRealConnectionTest()),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: c.lastRealTestPassed == true
                        ? const Color(0xFF34D399).withValues(alpha: 0.14)
                        : c.lastRealTestPassed == false
                            ? const Color(0xFFF87171).withValues(alpha: 0.14)
                            : Ox.blueWash,
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(
                      color: c.lastRealTestPassed == true
                          ? const Color(0xFF34D399).withValues(alpha: 0.48)
                          : c.lastRealTestPassed == false
                              ? const Color(0xFFF87171).withValues(alpha: 0.48)
                              : Ox.blue.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (c.testingRealConnection)
                        const SizedBox(
                          width: 13,
                          height: 13,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else
                        Icon(
                          c.lastRealTestPassed == true
                              ? Icons.check_circle_rounded
                              : c.lastRealTestPassed == false
                                  ? Icons.error_outline_rounded
                                  : Icons.speed_rounded,
                          size: 15,
                          color: c.lastRealTestPassed == true
                              ? const Color(0xFF34D399)
                              : c.lastRealTestPassed == false
                                  ? const Color(0xFFF87171)
                                  : Ox.blue,
                        ),
                      const SizedBox(width: 7),
                      Text(
                        c.testingRealConnection
                            ? 'Testing Real Connection…'
                            : c.lastRealTestPassed == true && c.lastRealTestMs != null
                                ? 'Real Connection: ${c.lastRealTestMs} ms'
                                : c.lastRealTestPassed == false
                                    ? 'No Internet · Retry Test'
                                    : 'Test Real Connection',
                        style: Ox.body(
                          12.5,
                          weight: FontWeight.w600,
                          color: c.lastRealTestPassed == true
                              ? const Color(0xFF34D399)
                              : c.lastRealTestPassed == false
                                  ? const Color(0xFFF87171)
                                  : Ox.link,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (onOpenActivity != null) ...[
          const SizedBox(height: 10),
          OxLink('View Activity', onTap: onOpenActivity),
        ],
      ],
    );
  }
}

/// Prominent pill displaying the connected country flag and name under the Connect headline
/// and inside the Gateway telemetry card for all connection types.
class _ConnectedCountryBadge extends StatelessWidget {
  const _ConnectedCountryBadge({
    required this.code,
    required this.name,
    this.compact = false,
  });

  final String? code;
  final String name;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final hasCode = code != null && code!.trim().isNotEmpty;
    final cc = hasCode ? code!.trim().toUpperCase() : 'LIVE';
    final label = hasCode ? 'Connected to $name' : 'Connected via $name';
    return Container(
      padding: compact
          ? const EdgeInsets.fromLTRB(7, 4, 8, 4)
          : const EdgeInsets.fromLTRB(10, 6, 12, 6),
      decoration: BoxDecoration(
        color: Ox.darkMode ? Ox.surfaceTop.withValues(alpha: 0.85) : Ox.blueWash,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(
          color: Ox.darkMode ? Ox.blue.withValues(alpha: 0.42) : Ox.blue.withValues(alpha: 0.32),
          width: 1.1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasCode)
            CountryFlag(code: code!, size: compact ? 16 : 22)
          else
            Icon(Icons.public_rounded, size: compact ? 15 : 18, color: Ox.link),
          SizedBox(width: compact ? 6 : 8),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Ox.body(compact ? 11.5 : 13.5, weight: FontWeight.w600, color: Ox.text),
            ),
          ),
          SizedBox(width: compact ? 5 : 6),
          Container(
            padding: EdgeInsets.symmetric(horizontal: compact ? 5 : 6, vertical: compact ? 1.5 : 2),
            decoration: BoxDecoration(
              color: Ox.tile,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              cc,
              style: Ox.code(compact ? 10 : 11.5, weight: FontWeight.w700, color: Ox.link),
            ),
          ),
        ],
      ),
    );
  }
}

/// The pill call to action under the orb: glowing blue to connect, animated shimmer while
/// connecting, and a clean matte pill to disconnect.
class _Cta extends StatefulWidget {
  const _Cta({required this.state, required this.onTap});

  final CoreState state;
  final VoidCallback? onTap;

  @override
  State<_Cta> createState() => _CtaState();
}

class _CtaState extends State<_Cta> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final stopped = state == CoreState.stopped;
    final connected = state == CoreState.connected;
    final stopping = state == CoreState.stopping;
    final busy = state.busy || stopping;

    final label = switch (state) {
      CoreState.stopped => 'Connect',
      CoreState.connected => 'Disconnect',
      CoreState.stopping => 'Disconnecting…',
      _ => 'Cancel connection',
    };

    final bg = stopped
        ? (_hovered ? Ox.accent : Ox.accent)
        : connected
            ? (_hovered ? const Color(0xFF1F1216) : const Color(0xFF140D10))
            : (_hovered ? Ox.tileHi : Ox.field);

    final borderColor = stopped
        ? Ox.accent
        : connected
            ? Ox.danger.withValues(alpha: 0.55)
            : Ox.accent.withValues(alpha: 0.72);

    final fg = stopped
        ? Colors.white
        : connected
            ? Ox.danger
            : Colors.white;

    return Center(
      child: MouseRegion(
        cursor: widget.onTap != null ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Pressable(
          onTap: widget.onTap,
          semanticLabel: label,
          borderRadius: BorderRadius.circular(999),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            constraints: const BoxConstraints(minWidth: 196),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 13),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: borderColor, width: 1.25),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (busy)
                  SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.1,
                      color: stopping ? Ox.warn : Ox.accentHi,
                    ),
                  )
                else
                  Icon(
                    connected ? Icons.power_off_rounded : Icons.power_settings_new_rounded,
                    size: 17,
                    color: fg,
                  ),
                const SizedBox(width: 9),
                Text(
                  label,
                  style: Ox.body(14.5, weight: FontWeight.w600, color: fg),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.state, required this.vpnUp, this.dense = false, this.showLabel = true});

  final CoreState state;
  final bool vpnUp;
  final bool dense;

  /// Off on narrow bars: the dot alone still tells the state, by colour and pulse.
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final on = state == CoreState.connected;
    final text = on ? (vpnUp ? 'VPN protected' : 'Connected') : (state.busy ? state.label : 'Off');
    final color = on ? Ox.blue : (state == CoreState.reconnecting ? Ox.warn : (state.busy ? Ox.blueSoft : Ox.tertiary));
    return AnimatedContainer(
      duration: Ox.medium,
      curve: Ox.easeInOut,
      padding: EdgeInsets.symmetric(horizontal: dense ? 10 : 12, vertical: dense ? 5 : 7),
      decoration: BoxDecoration(
        color: on ? Ox.blueWash : Ox.tileHi,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _PulseDot(color: color, pulsing: state.busy),
          if (showLabel) ...[
            const SizedBox(width: 7),
            AnimatedSize(
              duration: Ox.medium,
              curve: Ox.easeOut,
              child: Text(
                text,
                style: Ox.body(dense ? 13 : 14, weight: FontWeight.w600, color: on ? Ox.text : Ox.secondary),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PulseDot extends StatefulWidget {
  const _PulseDot({required this.color, required this.pulsing});

  final Color color;
  final bool pulsing;

  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));

  @override
  void initState() {
    super.initState();
    if (widget.pulsing) _c.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant _PulseDot old) {
    super.didUpdateWidget(old);
    if (widget.pulsing && !_c.isAnimating) {
      _c.repeat(reverse: true);
    } else if (!widget.pulsing && _c.isAnimating) {
      _c.animateTo(0, duration: Ox.fast);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final v = Curves.easeInOut.transform(_c.value);
          return Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.color.withValues(alpha: 0.45 + 0.55 * v),
              boxShadow: const <BoxShadow>[],
            ),
          );
        },
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.color, required this.message, this.onClose, this.action});

  final IconData icon;
  final Color color;
  final String message;
  final VoidCallback? onClose;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
      decoration: BoxDecoration(
        color: Color.alphaBlend(color.withValues(alpha: 0.10), Ox.tile),
        borderRadius: BorderRadius.circular(Ox.radiusGroup),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(padding: const EdgeInsets.only(top: 1), child: Icon(icon, color: color, size: 20)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(message, maxLines: 5, overflow: TextOverflow.ellipsis, style: Ox.body(15)),
                if (action != null) Padding(padding: const EdgeInsets.only(top: 6), child: action),
              ],
            ),
          ),
          if (onClose != null)
            IconButton(
              tooltip: 'Dismiss message',
              visualDensity: VisualDensity.compact,
              onPressed: onClose,
              icon: Icon(Icons.close_rounded, size: 18, color: Ox.secondary),
            ),
        ],
      ),
    );
  }
}

/// The live numbers: Download, Upload, Session time and Gateway (with connected country flag).
/// Four across when there is room, two otherwise, one on very narrow screens.
class _Bento extends StatelessWidget {
  const _Bento({required this.controller});

  final CoreController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final on = c.state == CoreState.connected;
    final cc = c.effectiveCountryCode;
    final countryName = c.effectiveCountryName;

    final String gatewayFoot;
    if (countryName != null) {
      gatewayFoot = '$countryName (${cc!.toUpperCase()})';
    } else {
      gatewayFoot = Choices.protocolLong(c.routeProtocol);
    }

    return LayoutBuilder(
      builder: (context, box) {
        final gap = box.maxWidth < 380 ? 10.0 : 12.0;
        final cols = box.maxWidth >= 640 ? 4 : (box.maxWidth >= 300 ? 2 : 1);
        final w = ((box.maxWidth - gap * (cols - 1)) / cols).floorToDouble();
        final tileH = cols == 2 && box.maxWidth < 420 ? 148.0 : 158.0;
        final tiles = <Widget>[
          _MetricTile(
            icon: Icons.south_rounded,
            label: 'Download',
            value: CoreController.formatRate(c.downNow),
            foot: '${c.down} total',
            graph: Sparkline(samples: c.downRate, tick: c.rateTick, color: Ox.blue, height: 28),
          ),
          _MetricTile(
            icon: Icons.north_rounded,
            label: 'Upload',
            value: CoreController.formatRate(c.upNow),
            foot: '${c.up} total',
            graph: Sparkline(samples: c.upRate, tick: c.rateTick, color: Ox.blueSoft, height: 28),
          ),
          Ticking(
            enabled: on,
            builder: (context) => _MetricTile(
              icon: Icons.schedule_rounded,
              label: 'Session',
              value: on ? c.uptime : '00:00:00',
              mono: true,
              foot: on ? (c.vpnUp ? 'Whole-device VPN active' : 'Tunnel up') : 'Starts when you connect',
            ),
          ),
          _MetricTile(
            icon: Icons.hub_rounded,
            label: 'Gateway',
            value: c.displayGateway,
            mono: true,
            foot: gatewayFoot,
            footWidget: on
                ? _ConnectedCountryBadge(
                    code: cc,
                    name: countryName ?? Choices.protocolLong(c.routeProtocol),
                    compact: true,
                  )
                : null,
            trailing: cc != null ? CountryFlag(code: cc, size: 22) : null,
          ),
        ];
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [for (final t in tiles) SizedBox(width: w, height: tileH, child: t)],
        );
      },
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.foot,
    this.footWidget,
    this.graph,
    this.trailing,
    this.mono = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final String foot;
  final Widget? footWidget;
  final Widget? graph;
  final Widget? trailing;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    return OxTile(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(color: Ox.blueWash, borderRadius: BorderRadius.circular(9)),
                child: Icon(icon, size: 16, color: Ox.link),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Ox.body(14, color: Ox.secondary, weight: FontWeight.w500),
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 6),
                trailing!,
              ],
            ],
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: AnimatedSwitcher(
              duration: Ox.fast,
              child: Text(
                value,
                key: ValueKey<String>(value),
                maxLines: 1,
                style: mono
                    ? Ox.code(19, weight: FontWeight.w600, height: 1.2)
                    : Ox.headline(24, weight: FontWeight.w700),
              ),
            ),
          ),
          const Spacer(),
          if (graph != null) graph!,
          if (graph != null) const SizedBox(height: 4),
          if (footWidget != null) footWidget! else Text(foot, maxLines: 1, overflow: TextOverflow.ellipsis, style: Ox.body(13, color: Ox.tertiary)),
        ],
      ),
    );
  }
}

/// Route, mode and local proxy. Side by side on wide windows, stacked on phones.
class _RouteAndMode extends StatelessWidget {
  const _RouteAndMode({required this.controller});

  final CoreController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final s = c.settings;
    final route = OxTile(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Connections', style: Ox.headline(22, weight: FontWeight.w600)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Ox.blueWash,
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: Ox.blue.withValues(alpha: 0.38)),
                ),
                child: Text(
                  '${Choices.protocols.length} Routes',
                  style: Ox.body(11.5, weight: FontWeight.w600, color: Ox.link),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _ProtocolCardsGrid(
            options: Choices.protocols,
            icons: protocolIcons,
            value: s.protocol,
            onChanged: (v) => c.updateSettings((x) => x.protocol = v),
          ),
          const SizedBox(height: 10),
          _Hint(Choices.protocolHints[s.protocol] ?? ''),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton.icon(
                onPressed: () => showRouteAbout(context, s.protocol),
                icon: Icon(Icons.info_outline_rounded, size: 18),
                label: const Text('About this connection'),
              ),
            ],
          ),
          if (s.bypassOnly) ...[
            const SizedBox(height: 18),
            BypassControls(controller: c),
          ],
          if (s.veyloOnly) ...[
            const SizedBox(height: 18),
            VeyloControls(controller: c),
          ],
          if (s.xrayOnly) ...[
            const SizedBox(height: 18),
            XrayControls(controller: c),
          ],
          if (s.mitmOnly) ...[
            MitmHomeCard(controller: c),
            const SizedBox(height: 12),
          ],
          if (s.shardOnly) ...[
            const SizedBox(height: 16),
            ShardControls(controller: c),
            const SizedBox(height: 10),
            CustomSniCard(controller: c),
          ],
          if (s.astralOnly) ...[
            const SizedBox(height: 18),
            AstralControls(controller: c),
            const SizedBox(height: 10),
            AstralRelayCard(controller: c),
          ],
          if (s.umbraOnly) ...[
            const SizedBox(height: 18),
            UmbraControls(controller: c),
            const SizedBox(height: 14),
            TorExitPicker(controller: c, umbraMode: true),
          ],
          if (s.foxOnly) ...[
            const SizedBox(height: 18),
            FoxControls(backend: c.backend, controller: c),
          ],
          if (s.towixOnly || s.torOnly) ...[
            const SizedBox(height: 18),
            TorExitPicker(controller: c),
          ],
          if (s.sniSpoofOnly) ...[
            const SizedBox(height: 16),
            Text('SNI Spoofing Mode', style: Ox.body(15, weight: FontWeight.w500)),
            const SizedBox(height: 10),
            Segmented(
              options: Choices.sniSpoofModes,
              value: s.sniSpoofMode,
              onChanged: (v) => c.updateSettings((x) => x.sniSpoofMode = v),
            ),
            const SizedBox(height: 10),
            Text('Fake SNI (Mirror + Built-in Pool)', style: Ox.body(15, weight: FontWeight.w500)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _QuickTogglePill(
                  icon: Icons.auto_awesome_rounded,
                  label: 'Auto SNI',
                  active: s.sniSpoofAutoSelectSni,
                  onTap: () => c.updateSettings((x) => x.sniSpoofAutoSelectSni = !x.sniSpoofAutoSelectSni),
                ),
                for (final host in NetworkConfigService.current.sniSpoofScanSnis.take(8))
                  _QuickTogglePill(
                    icon: Icons.shield_outlined,
                    label: host,
                    active: !s.sniSpoofAutoSelectSni && s.sniSpoofFakeSni.trim().toLowerCase() == host,
                    onTap: () => c.updateSettings((x) {
                      x.sniSpoofAutoSelectSni = false;
                      x.sniSpoofFakeSni = host;
                    }),
                  ),
              ],
            ),
            if (s.sniSpoofMode == 'xray') ...[
              const SizedBox(height: 18),
              XrayControls(controller: c),
            ],
            const SizedBox(height: 10),
            _Hint(
              s.sniSpoofMode == 'xray'
                  ? 'Local 127.0.0.1:${s.sniSpoofListenPort} · Chaining selected Xray config through Fake SNI · Extra timing & buffer controls in Settings.'
                  : 'Target ${s.sniSpoofTarget} · Local 127.0.0.1:${s.sniSpoofListenPort} · Full timing, buffer, target & Xray chain controls in Settings.',
            ),
          ],
          if (s.towixOnly) ...[
            const SizedBox(height: 10),
            TowixRelayCard(controller: c),
          ],
          if (usesMasqueCarrier(s.protocol) || s.protocol == 'auto' || s.astralOnly || s.umbraOnly || s.sniSpoofOnly) ...[
            const SizedBox(height: 14),
            CustomSniCard(controller: c),
          ],
          if (usesMasqueCarrier(s.protocol) || s.protocol == 'auto') ...[
            const SizedBox(height: 18),
            Text('Carrier', style: Ox.body(15, weight: FontWeight.w500)),
            const SizedBox(height: 10),
            Segmented(
              options: Choices.transports,
              value: s.transport,
              onChanged: (v) => c.updateSettings((x) => x.transport = v),
            ),
            const SizedBox(height: 16),
            Text('UDP Opener (HTTP/3)', style: Ox.body(15, weight: FontWeight.w500)),
            const SizedBox(height: 10),
            Segmented(
              options: Choices.openers,
              value: s.masqueOpener,
              onChanged: (v) => c.updateSettings((x) => x.masqueOpener = v),
            ),
            const SizedBox(height: 8),
            _Hint(Choices.openerHints[s.masqueOpener] ?? ''),
          ],
          if (!s.noTunnel) ...[
            const SizedBox(height: 18),
            Text('Scan', style: Ox.body(15, weight: FontWeight.w500)),
            const SizedBox(height: 10),
            ChoicePills(
              options: Choices.scans,
              value: s.scan,
              onChanged: (v) => c.updateSettings((x) => x.scan = v),
            ),
            const SizedBox(height: 10),
            _Hint(Choices.scanHints[s.scan] ?? ''),
            const SizedBox(height: 16),
            Text('Obfuscation', style: Ox.body(15, weight: FontWeight.w500)),
            const SizedBox(height: 10),
            ChoicePills(
              options: Choices.noizes,
              value: s.noize,
              onChanged: (v) => c.updateSettings((x) => x.noize = v),
            ),
            const SizedBox(height: 16),
            _QuickCoreTuningCard(controller: c),
          ],
          if (s.astralOnly) ...[
            const SizedBox(height: 10),
            _QuickCoreTuningCard(controller: c, astralMode: true),
          ],
          if (s.umbraOnly) ...[
            const SizedBox(height: 10),
            _QuickCoreTuningCard(controller: c, umbraMode: true),
          ],
        ],
      ),
    );

    final host = s.shareLan ? '0.0.0.0' : '127.0.0.1';
    final showHttp = s.hasHttpProxyListener(android: c.backend.isAndroid);
    final mode = OxTile(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Text('Mode', style: Ox.headline(22, weight: FontWeight.w600)),
          ),
          const SizedBox(height: 6),
          if (c.backend.supportsVpn)
            SwitchRow(
              title: 'Whole-device VPN',
              subtitle: s.vpnMode ? 'Route every app through $kAppName' : 'Proxy only. Set an app to use the address below.',
              value: s.vpnMode,
              onChanged: (v) => c.updateSettings((x) => x.vpnMode = v),
            ),
          if (!s.foxOnly && !s.dnsOnly)
            SwitchRow(
              title: 'Local HTTP proxy',
              subtitle: s.httpProxy
                  ? 'HTTP proxy is available at the address below.'
                  : 'Enable an HTTP proxy alongside the always-available SOCKS5 proxy.',
              value: s.httpProxy,
              onChanged: (v) => c.updateSettings((x) => x.httpProxy = v),
            ),
          if (c.backend.supportsSystemProxy && !s.foxOnly && !s.dnsOnly)
            SwitchRow(
              title: '${c.backend.platformLabel} system proxy',
              subtitle: 'Browsers and most apps will use the proxy while connected.',
              value: s.systemProxy,
              onChanged: (v) => c.updateSettings((x) => x.systemProxy = v),
            ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Text('Local proxy addresses', style: Ox.body(15, weight: FontWeight.w500, color: Ox.secondary)),
          ),
          const SizedBox(height: 4),
          _AddressRow(label: 'SOCKS5', address: '$host:${s.socksPort}'),
          if (showHttp && !s.foxOnly) _AddressRow(label: 'HTTP', address: '$host:${s.httpPort}'),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth >= 720) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 3, child: route),
              const SizedBox(width: 12),
              Expanded(flex: 2, child: mode),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [route, const SizedBox(height: 12), mode],
        );
      },
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: Ox.medium,
      switchInCurve: Ox.easeOut,
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topLeft,
        children: [...previous, if (current != null) current],
      ),
      child: Text(text, key: ValueKey<String>(text), style: Ox.body(14, color: Ox.secondary)),
    );
  }
}

class _AddressRow extends StatelessWidget {
  const _AddressRow({required this.label, required this.address});

  final String label;
  final String address;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 2, 4, 2),
      child: Row(
        children: [
          SizedBox(width: 72, child: Text(label, style: Ox.body(15, color: Ox.secondary))),
          Expanded(child: SelectableText(address, maxLines: 1, style: Ox.code(15, weight: FontWeight.w500))),
          IconButton(
            tooltip: 'Copy $label address',
            icon: Icon(Icons.copy_rounded, size: 18, color: Ox.blue),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: address));
              OxToast.show(context, '$label address copied');
            },
          ),
        ],
      ),
    );
  }
}

/// Fills the right-column dashboard space below the Bento telemetry cards with:
/// 1) Quick Dark Accent Theme Swatches + Local Proxy / Setup Replay bar
/// 2) Live Connection Activity Feed (latest 5 lines + View Activity link)
class _DashboardRightExtras extends StatelessWidget {
  const _DashboardRightExtras({
    required this.controller,
    this.onOpenActivity,
    this.wide = false,
    this.colGap = 12.0,
  });

  final CoreController controller;
  final VoidCallback? onOpenActivity;
  final bool wide;
  final double colGap;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final s = c.settings;
    final preset = Ox.presetById(s.accentTheme);
    final maxLogs = wide ? 8 : 5;
    final recent = c.logs.length > maxLogs ? c.logs.sublist(c.logs.length - maxLogs) : c.logs;

    // 0) Quick Tools Card (Network Doctor & LAN Sharing)
    final toolsCard = Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Ox.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Ox.hairlineSoft),
          ),
          child: Row(
            children: [
              Expanded(
                child: Pressable(
                  onTap: () => unawaited(showNetworkDoctorModal(context, c)),
                  semanticLabel: 'Open Network Doctor',
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: Ox.field,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Ox.hairline),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.health_and_safety_outlined, size: 17, color: Ox.link),
                        const SizedBox(width: 7),
                        Flexible(
                          child: Text(
                            'Network Doctor',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Ox.body(13, weight: FontWeight.w600, color: Ox.text),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Pressable(
                  onTap: () => unawaited(showLanShareModal(context, c)),
                  semanticLabel: 'Share VPN on LAN',
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: Ox.field,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Ox.hairline),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.devices_rounded, size: 17, color: Ox.link),
                        const SizedBox(width: 7),
                        Flexible(
                          child: Text(
                            'Share on LAN',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Ox.body(13, weight: FontWeight.w600, color: Ox.text),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Pressable(
                  onTap: () => unawaited(showMirrorTestModal(context, c)),
                  semanticLabel: 'Test Mirror Endpoints',
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: Ox.field,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Ox.hairline),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.cloud_sync_rounded, size: 17, color: Ox.link),
                        const SizedBox(width: 7),
                        Flexible(
                          child: Text(
                            'Mirror Test',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Ox.body(13, weight: FontWeight.w600, color: Ox.text),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );

    // 1) Quick Dark Theme & Local Endpoints Card
    final appearanceCard = Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Ox.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Ox.hairlineSoft),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.palette_outlined, size: 17, color: preset.hi),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Appearance · ${preset.name}',
                      style: Ox.body(14, weight: FontWeight.w600),
                    ),
                  ),
                  TextButton(
                    onPressed: () => c.updateSettings((x) => x.onboardingDone = false),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text('Setup Wizard', style: Ox.body(12, weight: FontWeight.w600, color: preset.hi)),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final p in Ox.accentPresets)
                    Tooltip(
                      message: p.name,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () {
                          Ox.applyAccentTheme(p.id);
                          c.updateSettings((x) => x.accentTheme = p.id);
                        },
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(colors: [p.hi, p.primary]),
                            border: Border.all(
                              color: preset.id == p.id ? Colors.white : Colors.white.withValues(alpha: 0.2),
                              width: preset.id == p.id ? 2.0 : 1.0,
                            ),
                          ),
                          child: preset.id == p.id
                              ? Icon(Icons.check_rounded, size: 13, color: Colors.white)
                              : null,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _MiniInfoChip(label: 'SOCKS5', value: '127.0.0.1:${s.socksPort}'),
                  _MiniInfoChip(label: 'HTTP', value: '127.0.0.1:${s.httpPort}'),
                  _MiniInfoChip(label: 'Mode', value: s.systemProxy ? 'System Proxy' : 'Local Only'),
                ],
              ),
            ],
          ),
        );

    // 2) Live Connection Activity Feed Card
    final activityCard = Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Ox.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Ox.hairlineSoft),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.terminal_rounded, size: 17, color: preset.hi),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text('Live Activity', style: Ox.body(14, weight: FontWeight.w600)),
                  ),
                  TextButton(
                    onPressed: onOpenActivity,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text('Full Logs', style: Ox.body(12, weight: FontWeight.w600, color: preset.hi)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (recent.isEmpty)
                Text(
                  'Ready to connect. Select any of the 13 engines and press the switch to start.',
                  style: Ox.body(12.5, color: Ox.secondary),
                )
              else
                for (final entry in recent)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      entry.text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Ox.code(11.5, color: Ox.secondary),
                    ),
                  ),
            ],
          ),
        );

    if (wide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 10,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                toolsCard,
                const SizedBox(height: 10),
                appearanceCard,
              ],
            ),
          ),
          SizedBox(width: colGap),
          Expanded(
            flex: 11,
            child: activityCard,
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        toolsCard,
        const SizedBox(height: 10),
        appearanceCard,
        const SizedBox(height: 10),
        activityCard,
      ],
    );
  }
}

class _MiniInfoChip extends StatelessWidget {
  const _MiniInfoChip({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Ox.field,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Ox.hairlineSoft),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('$label: ', style: Ox.body(11, color: Ox.tertiary, weight: FontWeight.w600)),
          Text(value, style: Ox.code(11, color: Ox.text)),
        ],
      ),
    );
  }
}

class _QuickTogglePill extends StatelessWidget {
  const _QuickTogglePill({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      semanticLabel: label,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: context.reduceMotion ? Duration.zero : Ox.fast,
        curve: Ox.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: active ? Ox.blueWash : Ox.field,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: active ? Ox.blue.withValues(alpha: 0.45) : Ox.hairlineSoft,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: active ? Ox.link : Ox.secondary),
            const SizedBox(width: 6),
            Text(
              label,
              style: Ox.body(
                12,
                weight: FontWeight.w600,
                color: active ? Ox.text : Ox.secondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}


/// Compact top-of-page connection switcher bar so users can switch protocols immediately without scrolling.
const Map<String, String> _kProtocolSubtitles = <String, String>{
  'auto': 'Smart Failover',
  'wg': 'Fast Direct',
  'masque': 'HTTP/3 Stealth',
  'mim': 'Double Hop',
  'gool': 'WARP-in-WARP',
  'bypass': 'DPI Evasion',
  'veylo': 'Stealth Relay',
  'fox': 'FireFox VPN',
  'towix': 'Tor Network',
  'xray': 'VLESS / Reality',
  'shard': 'Auto Xray + CF',
  'mitm': 'Domain Fronting',
  'astral': 'Multi-Carrier',
  'snispoof': 'Fake SNI Tunnel',
};

class _ProtocolCardsGrid extends StatelessWidget {
  const _ProtocolCardsGrid({
    required this.options,
    required this.icons,
    required this.value,
    required this.onChanged,
  });

  final Map<String, String> options;
  final Map<String, String> icons;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final entries = options.entries.toList(growable: false);
    final dark = Ox.darkMode;
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth.isFinite ? box.maxWidth : 340.0;
        final cols = w < 300 ? 1 : (w >= 660 ? 3 : 2);
        const gap = 10.0;
        final tileW = ((w - (cols - 1) * gap) / cols).floorToDouble();
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final entry in entries)
              SizedBox(
                width: tileW,
                child: _ProtocolGlassCard(
                  label: entry.value,
                  subtitle: _kProtocolSubtitles[entry.key] ?? 'Secure Route',
                  iconAsset: icons[entry.key],
                  selected: entry.key == value,
                  dark: dark,
                  onTap: () => onChanged(entry.key),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _ProtocolGlassCard extends StatelessWidget {
  const _ProtocolGlassCard({
    required this.label,
    required this.subtitle,
    required this.iconAsset,
    required this.selected,
    required this.dark,
    required this.onTap,
  });

  final String label;
  final String subtitle;
  final String? iconAsset;
  final bool selected;
  final bool dark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final borderColor = selected
        ? Ox.accent.withValues(alpha: 0.85)
        : Ox.border;

    return Semantics(
      button: true,
      selected: selected,
      label: '$label, $subtitle',
      onTap: onTap,
      child: ExcludeSemantics(
        child: Pressable(
          onTap: onTap,
          scale: 0.97,
          semanticLabel: label,
          borderRadius: BorderRadius.circular(12),
          child: AnimatedContainer(
            duration: context.reduceMotion ? Duration.zero : Ox.fast,
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.fromLTRB(9, 7, 10, 7),
            decoration: BoxDecoration(
              color: selected ? Ox.blueWash : Ox.field,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor, width: selected ? 1.2 : 1.0),
            ),
            child: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: selected
                        ? Ox.accent.withValues(alpha: 0.22)
                        : Ox.iconWell,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: selected
                          ? Ox.accent.withValues(alpha: 0.55)
                          : Ox.iconWellBorder,
                    ),
                  ),
                  child: iconAsset != null
                      ? SvgPicture.asset(iconAsset!, package: 'oryvex_shared', width: 18, height: 18)
                      : Icon(Icons.shield_rounded, size: 16, color: selected ? Ox.onAccent : Ox.link),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Ox.body(
                                12.5,
                                weight: selected ? FontWeight.w700 : FontWeight.w600,
                                color: selected && dark ? Colors.white : Ox.text,
                              ),
                            ),
                          ),
                          if (selected)
                            Container(
                              width: 6,
                              height: 6,
                              margin: const EdgeInsets.only(left: 4),
                              decoration: BoxDecoration(
                                color: Ox.accentHi,
                                shape: BoxShape.circle,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 1),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Ox.body(
                          10.5,
                          weight: FontWeight.w500,
                          color: selected ? Ox.link : Ox.secondary,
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
    );
  }
}

class _TopConnectionsBar extends StatefulWidget {
  const _TopConnectionsBar({required this.controller});

  final CoreController controller;

  @override
  State<_TopConnectionsBar> createState() => _TopConnectionsBarState();
}

class _TopConnectionsBarState extends State<_TopConnectionsBar> {
  final ScrollController _sc = ScrollController();

  @override
  void dispose() {
    _sc.dispose();
    super.dispose();
  }

  void _scrollBy(double delta) {
    if (!_sc.hasClients) return;
    final target = (_sc.offset + delta).clamp(0.0, _sc.position.maxScrollExtent);
    _sc.animateTo(
      target,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is PointerScrollEvent && _sc.hasClients) {
      final delta = event.scrollDelta.dx != 0 ? event.scrollDelta.dx : event.scrollDelta.dy;
      if (delta == 0) return;
      final maxExt = _sc.position.maxScrollExtent;
      if (maxExt <= 0) return;
      final next = (_sc.offset + delta).clamp(0.0, maxExt);
      if (next != _sc.offset) {
        GestureBinding.instance.pointerSignalResolver.register(event, (_) {
          if (_sc.hasClients) {
            _sc.jumpTo((_sc.offset + delta).clamp(0.0, _sc.position.maxScrollExtent));
          }
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.controller.settings;
    final activeName = Choices.protocols[s.protocol] ?? s.protocol;
    final activeSub = _kProtocolSubtitles[s.protocol] ?? 'Active Route';
    return OxTile(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: Ox.blueWash,
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: Ox.accent.withValues(alpha: 0.35)),
                ),
                child: Icon(Icons.hub_rounded, size: 14, color: Ox.link),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Row(
                  children: [
                    Text('Quick Connections', style: Ox.body(13, weight: FontWeight.w700)),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        activeSub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Ox.body(11, color: Ox.secondary),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              _ScrollArrowBtn(
                icon: Icons.chevron_left_rounded,
                tooltip: 'Scroll left',
                onTap: () => _scrollBy(-240),
              ),
              const SizedBox(width: 4),
              _ScrollArrowBtn(
                icon: Icons.chevron_right_rounded,
                tooltip: 'Scroll right',
                onTap: () => _scrollBy(240),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Ox.blueWash,
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: Ox.accent.withValues(alpha: 0.42)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 5.5,
                      height: 5.5,
                      decoration: BoxDecoration(
                        color: Ox.accentHi,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      activeName,
                      style: Ox.body(11, weight: FontWeight.w700, color: Ox.link),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Listener(
            onPointerSignal: _onPointerSignal,
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(
                dragDevices: const <PointerDeviceKind>{
                  PointerDeviceKind.touch,
                  PointerDeviceKind.mouse,
                  PointerDeviceKind.trackpad,
                  PointerDeviceKind.stylus,
                  PointerDeviceKind.unknown,
                },
                scrollbars: false,
              ),
              child: SingleChildScrollView(
                controller: _sc,
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                child: Row(
                  children: [
                    for (final entry in Choices.protocols.entries) ...[
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Pressable(
                          onTap: () => widget.controller.updateSettings((x) => x.protocol = entry.key),
                          semanticLabel: entry.value,
                          borderRadius: BorderRadius.circular(10),
                          child: AnimatedContainer(
                            duration: context.reduceMotion ? Duration.zero : Ox.fast,
                            curve: Ox.easeOut,
                            padding: const EdgeInsets.fromLTRB(7, 5, 10, 5),
                            decoration: BoxDecoration(
                              color: s.protocol == entry.key ? Ox.accent : Ox.field,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: s.protocol == entry.key ? Ox.accent : Ox.border,
                                width: 1.0,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (protocolIcons[entry.key] != null) ...[
                                  Container(
                                    width: 20,
                                    height: 20,
                                    padding: const EdgeInsets.all(2.5),
                                    decoration: BoxDecoration(
                                      color: s.protocol == entry.key
                                          ? Ox.onAccent.withValues(alpha: 0.16)
                                          : Ox.iconWell,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: SvgPicture.asset(
                                      protocolIcons[entry.key]!,
                                      package: 'oryvex_shared',
                                      width: 14,
                                      height: 14,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                ],
                                Text(
                                  entry.value,
                                  style: Ox.body(
                                    12,
                                    weight: FontWeight.w700,
                                    color: s.protocol == entry.key ? Ox.onAccent : Ox.text,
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
        ],
      ),
    );
  }
}

class _ScrollArrowBtn extends StatelessWidget {
  const _ScrollArrowBtn({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(7),
        onTap: onTap,
        child: Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: Ox.field,
            borderRadius: BorderRadius.circular(7),
            border: Border.all(color: Ox.border),
          ),
          child: Icon(icon, size: 16, color: Ox.secondary),
        ),
      ),
    );
  }
}

class _QuickCoreTuningCard extends StatelessWidget {
  const _QuickCoreTuningCard({required this.controller, this.astralMode = false, this.umbraMode = false});

  final CoreController controller;
  final bool astralMode;
  final bool umbraMode;

  Future<void> _editFragmentDialog(BuildContext context) async {
    final s = controller.settings;
    final sizeCtrl = TextEditingController(
      text: astralMode
          ? (s.astralFragmentSize.trim().isEmpty ? '8-16' : s.astralFragmentSize.trim())
          : umbraMode
              ? (s.umbraFragmentSize.trim().isEmpty ? '10-30' : s.umbraFragmentSize.trim())
              : (s.fragmentSize.trim().isEmpty ? '8-16' : s.fragmentSize.trim()),
    );
    final delayCtrl = TextEditingController(
      text: astralMode
          ? (s.astralFragmentDelay.trim().isEmpty ? '2-10' : s.astralFragmentDelay.trim())
          : umbraMode
              ? (s.umbraFragmentDelay.trim().isEmpty ? '10-20' : s.umbraFragmentDelay.trim())
              : (s.fragmentDelay.trim().isEmpty ? '2-10' : s.fragmentDelay.trim()),
    );
    final ok = await showOxDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Ox.card,
        title: Text('TLS Fragment Parameters', style: Ox.body(16, weight: FontWeight.w700)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: sizeCtrl,
              decoration: const InputDecoration(
                labelText: 'Chunk Size (bytes, e.g. 8-16)',
                isDense: true,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: delayCtrl,
              decoration: const InputDecoration(
                labelText: 'Delay (ms, e.g. 2-10)',
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Save')),
        ],
      ),
    );
    if (ok == true) {
      final sz = sizeCtrl.text.trim();
      final dl = delayCtrl.text.trim();
      await controller.updateSettings((x) {
        if (astralMode) {
          if (sz.isNotEmpty) x.astralFragmentSize = sz;
          if (dl.isNotEmpty) x.astralFragmentDelay = dl;
          x.astralFragment = true;
          if (x.astralTransport != 'h2') x.astralTransport = 'h2';
        } else if (umbraMode) {
          if (sz.isNotEmpty) x.umbraFragmentSize = sz;
          if (dl.isNotEmpty) x.umbraFragmentDelay = dl;
          x.umbraFragment = true;
          if (x.umbraTransport != 'h2') x.umbraTransport = 'h2';
        } else {
          if (sz.isNotEmpty) x.fragmentSize = sz;
          if (dl.isNotEmpty) x.fragmentDelay = dl;
          x.fragment = true;
        }
      });
      if (context.mounted) OxToast.show(context, 'TLS Fragment updated ($sz B, $dl ms).');
    }
    sizeCtrl.dispose();
    delayCtrl.dispose();
  }

  Future<void> _editSniDialog(BuildContext context) async {
    final s = controller.settings;
    final current = astralMode ? s.astralMasqueSni.trim() : (umbraMode ? s.umbraMasqueSni.trim() : s.masqueSni.trim());
    final ctrl = TextEditingController(text: current.toLowerCase() == 'auto' ? '' : current);
    final ok = await showOxDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Ox.card,
        title: Text('Custom MASQUE SNI', style: Ox.body(16, weight: FontWeight.w700)),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            labelText: 'Hostname (leave empty for Auto)',
            hintText: 'e.g. chatgpt.com or www.cloudflare.com',
            isDense: true,
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Apply')),
        ],
      ),
    );
    if (ok == true) {
      final v = ctrl.text.trim();
      await controller.updateSettings((x) {
        if (astralMode) {
          x.astralMasqueSni = v.isEmpty ? 'chatgpt.com' : v;
        } else if (umbraMode) {
          x.umbraMasqueSni = v.isEmpty ? 'chatgpt.com' : v;
        } else {
          x.masqueSni = v.isEmpty ? 'auto' : v;
        }
      });
      if (context.mounted) {
        OxToast.show(context, v.isEmpty ? 'MASQUE SNI reset to Auto.' : 'MASQUE SNI set to $v.');
      }
    }
    ctrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final s = c.settings;
    final fragOn = astralMode ? s.astralFragment : (umbraMode ? s.umbraFragment : s.fragment);
    final fragSize = astralMode
        ? (s.astralFragmentSize.trim().isEmpty ? '8-16' : s.astralFragmentSize.trim())
        : umbraMode
            ? (s.umbraFragmentSize.trim().isEmpty ? '10-30' : s.umbraFragmentSize.trim())
            : (s.fragmentSize.trim().isEmpty ? '8-16' : s.fragmentSize.trim());
    final fragDelay = astralMode
        ? (s.astralFragmentDelay.trim().isEmpty ? '2-10' : s.astralFragmentDelay.trim())
        : umbraMode
            ? (s.umbraFragmentDelay.trim().isEmpty ? '10-20' : s.umbraFragmentDelay.trim())
            : (s.fragmentDelay.trim().isEmpty ? '2-10' : s.fragmentDelay.trim());
    final curIp = astralMode ? s.astralIp : (umbraMode ? s.umbraIp : s.ip);
    final curSni = astralMode ? s.astralMasqueSni.trim() : (umbraMode ? s.umbraMasqueSni.trim() : s.masqueSni.trim());
    final showSni = astralMode || umbraMode || usesMasqueCarrier(s.protocol) || s.protocol == 'auto';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Ox.field,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Ox.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.tune_rounded, size: 16, color: Ox.blue),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  astralMode ? 'Quick Astral Tuning' : (umbraMode ? 'Quick Umbra Tuning' : 'Quick Core Tuning'),
                  style: Ox.body(14, weight: FontWeight.w700),
                ),
              ),
              TextButton(
                onPressed: () {
                  c.updateSettings((x) {
                    if (astralMode) {
                      x.astralFragment = false;
                      x.astralFragmentSize = '8-16';
                      x.astralFragmentDelay = '2-10';
                      x.astralMasqueSni = 'chatgpt.com';
                      x.astralIp = 'v4';
                    } else if (umbraMode) {
                      x.resetUmbraDefaults();
                    } else {
                      x.fragment = false;
                      x.fragmentSize = '8-16';
                      x.fragmentDelay = '2-10';
                      x.echMode = 'auto';
                      x.dataCheck = true;
                      x.quickReconnect = true;
                      x.ip = 'v4';
                      x.masqueSni = 'auto';
                    }
                  });
                  OxToast.show(context, 'Quick tuning reset to defaults.');
                },
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text('Reset', style: Ox.body(12, weight: FontWeight.w600, color: Ox.link)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _QuickTogglePill(
                icon: Icons.cut_rounded,
                label: fragOn ? 'TLS Fragment: ON ($fragSize · ${fragDelay}ms)' : 'TLS Fragment: OFF',
                active: fragOn,
                onTap: () => c.updateSettings((x) {
                  if (astralMode) {
                    x.astralFragment = !x.astralFragment;
                    if (x.astralFragment && x.astralTransport != 'h2') x.astralTransport = 'h2';
                  } else if (umbraMode) {
                    x.umbraFragment = !x.umbraFragment;
                    if (x.umbraFragment && x.umbraTransport != 'h2') x.umbraTransport = 'h2';
                  } else {
                    x.fragment = !x.fragment;
                    if (x.fragment && usesMasqueCarrier(x.protocol)) x.transport = 'h2';
                  }
                }),
              ),
              if (fragOn)
                _QuickTogglePill(
                  icon: Icons.edit_rounded,
                  label: 'Edit Fragment',
                  active: true,
                  onTap: () => unawaited(_editFragmentDialog(context)),
                ),
              if (!astralMode && !umbraMode)
                _QuickTogglePill(
                  icon: Icons.enhanced_encryption_outlined,
                  label: 'ECH: ${Choices.echModes[s.echMode] ?? s.echMode}',
                  active: s.echMode != 'off',
                  onTap: () => c.updateSettings((x) {
                    final keys = Choices.echModes.keys.toList();
                    final idx = keys.indexOf(x.echMode);
                    x.echMode = keys[(idx + 1) % keys.length];
                  }),
                ),
              if (!astralMode && !umbraMode)
                _QuickTogglePill(
                  icon: Icons.verified_outlined,
                  label: s.dataCheck ? 'Data Check: ON' : 'Data Check: OFF',
                  active: s.dataCheck,
                  onTap: () => c.updateSettings((x) => x.dataCheck = !x.dataCheck),
                ),
              if (!astralMode && !umbraMode)
                _QuickTogglePill(
                  icon: Icons.flash_on_rounded,
                  label: s.quickReconnect ? 'Quick Reconnect: ON' : 'Quick Reconnect: OFF',
                  active: s.quickReconnect,
                  onTap: () => c.updateSettings((x) => x.quickReconnect = !x.quickReconnect),
                ),
              _QuickTogglePill(
                icon: Icons.public_rounded,
                label: 'IP: ${Choices.ips[curIp] ?? 'IPv4'}',
                active: curIp != 'v4',
                onTap: () => c.updateSettings((x) {
                  final next = switch (curIp) {
                    'v4' => 'v6',
                    'v6' => 'both',
                    _ => 'v4',
                  };
                  if (astralMode) {
                    x.astralIp = next;
                  } else {
                    x.ip = next;
                  }
                }),
              ),
              if (showSni)
                _QuickTogglePill(
                  icon: Icons.dns_outlined,
                  label: curSni.isEmpty || curSni.toLowerCase() == 'auto'
                      ? 'SNI: Auto (Mirror)'
                      : 'SNI: $curSni',
                  active: curSni.isNotEmpty && curSni.toLowerCase() != 'auto',
                  onTap: () => unawaited(_editSniDialog(context)),
                ),
            ],
          ),
          if (fragOn) ...[
            const SizedBox(height: 10),
            Text(
              'Fragment Presets (auto-switches MASQUE to HTTP/2 TCP)',
              style: Ox.body(11.5, color: Ox.secondary),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final preset in const <(String, String, String)>[
                  ('Fast (8-16 / 2-10ms)', '8-16', '2-10'),
                  ('Strict (4-8 / 1-5ms)', '4-8', '1-5'),
                  ('Balanced (10-30 / 5-15ms)', '10-30', '5-15'),
                ])
                  _QuickTogglePill(
                    icon: Icons.tune_rounded,
                    label: preset.$1,
                    active: fragSize == preset.$2 && fragDelay == preset.$3,
                    onTap: () => c.updateSettings((x) {
                      if (astralMode) {
                        x.astralFragmentSize = preset.$2;
                        x.astralFragmentDelay = preset.$3;
                      } else {
                        x.fragmentSize = preset.$2;
                        x.fragmentDelay = preset.$3;
                      }
                    }),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
