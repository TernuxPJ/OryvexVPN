import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../core/args.dart';
import '../core/controller.dart';
import '../core/settings.dart';
import 'theme.dart';
import 'widgets/brand.dart';
import 'widgets/cosmic_backdrop.dart';
import 'widgets/country_picker_modal.dart';
import 'widgets/bypass_list.dart';
import 'widgets/notice_banners.dart';
import 'widgets/motion.dart';
import 'widgets/orb.dart';
import 'widgets/route_about.dart';
import 'widgets/section.dart';
import 'widgets/sparkline.dart';
import 'widgets/steps_view.dart';
import 'widgets/tor_exit_picker.dart' show CountryFlag, TorExitPicker;
import 'widgets/fox_controls.dart';

/// The Connect page: a connection panel (where you stand, the orb, one action) beside a live
/// dashboard (progress, numbers, route). Side by side on wide windows, stacked on narrow ones.
class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.controller, this.onOpenActivity, this.showHeader = true});

  final CoreController controller;
  final VoidCallback? onOpenActivity;

  /// The brand row at the top. Off when a navigation bar already shows it.
  final bool showHeader;

  /// Widest the page content grows; past this it stays centred.
  static const maxContent = 1240.0;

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
            final side = box.maxWidth < 420 ? 12.0 : (box.maxWidth < 700 ? 16.0 : 28.0);
            final content = math.max(0.0, math.min(box.maxWidth - side * 2, maxContent));
            final wide = content >= 880;
            final panelWidth = wide ? (content - 22) * 10 / 21 : content;
            final orbSize = wide
                ? (panelWidth * 0.58).clamp(210.0, 276.0)
                : (panelWidth * 0.56).clamp(176.0, 240.0);

            final panel = _ConnectionPanel(
              controller: c,
              orbSize: orbSize,
              compact: panelWidth < 520,
              onOpenActivity: onOpenActivity,
            );
            final steps = _Collapsible(
              show: busy,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: StepsView(plan: c.plan, stageSince: c.stageSince, onOpenActivity: onOpenActivity),
              ),
            );
            final stats = Reveal(delay: const Duration(milliseconds: 120), child: _Bento(controller: c));
            final route = Reveal(delay: const Duration(milliseconds: 220), child: _RouteAndMode(controller: c));

            final Widget body = wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 10, child: panel),
                      const SizedBox(width: 22),
                      Expanded(
                        flex: 11,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [steps, stats, const SizedBox(height: 14), route],
                        ),
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [panel, const SizedBox(height: 16), steps, stats, const SizedBox(height: 14), route],
                  );

            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(side, pad.top + 16, side, pad.bottom + 28),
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
                            color: Ox.darkMode ? const Color(0xEB0C111D) : Ox.tile,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: Ox.darkMode ? const Color(0xFF1E283B) : Ox.hairline, width: 1.1),
                          ),
                          child: Row(
                            children: [
                              const OxMark(size: 26),
                              const SizedBox(width: 10),
                              Expanded(child: OxWordmark(size: 19)),
                              StatusPill(state: c.state),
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
                            action: onOpenActivity == null ? null : OxLink('View details', onTap: onOpenActivity),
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
                      OxCredit(),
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
    final glow = c.state == CoreState.reconnecting ? Ox.warn : Ox.blue;
    final strength = on ? 0.24 : (c.state.busy ? 0.15 : 0.07);
    final protocol = c.settings.protocol;
    return AnimatedContainer(
      duration: context.reduceMotion ? Duration.zero : Ox.slow,
      curve: Ox.easeInOut,
      decoration: BoxDecoration(
        color: Ox.tile,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: on ? Ox.blue.withValues(alpha: 0.38) : Ox.hairlineSoft),
        boxShadow: Ox.tileShadow,
      ),
      child: CosmicBackdrop(
        borderRadius: BorderRadius.circular(27),
        intensity: on ? 1.25 : (c.state.busy ? 1.05 : 0.85),
        child: AnimatedContainer(
          duration: Ox.slow,
          curve: Ox.easeInOut,
          padding: EdgeInsets.fromLTRB(compact ? 16 : 26, 20, compact ? 16 : 26, 24),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(25),
            gradient: RadialGradient(
              center: const Alignment(0, -0.05),
              radius: 0.95,
              colors: [
                glow.withValues(alpha: strength),
                (on ? Ox.auroraCyan : Ox.cosmicViolet).withValues(alpha: strength * 0.45),
                glow.withValues(alpha: 0),
              ],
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
      ),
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
    if (s.foxOnly) {
      route = 'Fox · Firefox Account VPN';
    } else if (s.towixOnly) {
      route = c.routeLabel;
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
              style: Ox.headline(compact ? 44 : 64),
            ),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 24,
          child: BlurSwitcher(
            duration: const Duration(milliseconds: 300),
            child: Text(
              sub,
              key: ValueKey<String>(sub),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Ox.body(17, color: Ox.secondary),
            ),
          ),
        ),
        _Collapsible(
          show: showCountry,
          child: Padding(
            padding: const EdgeInsets.only(top: 10),
            child: _ConnectedCountryBadge(
              code: countryCode,
              name: countryLabel ?? route,
            ),
          ),
        ),
        const SizedBox(height: 22),
        ConnectOrb(
          state: c.state,
          progress: c.plan.progress,
          size: orbSize,
          onTap: c.canToggle ? () => unawaited(handleConnectTap(context, c)) : null,
        ),
        const SizedBox(height: 20),
        _Cta(
          state: c.state,
          onTap: c.canToggle ? () => unawaited(handleConnectTap(context, c)) : null,
        ),
        if (onOpenActivity != null) ...[
          const SizedBox(height: 14),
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
        color: Ox.blueWash,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: Ox.blue.withValues(alpha: 0.32)),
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

class _CtaState extends State<_Cta> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;

  bool get _animating => widget.state.busy || widget.state == CoreState.stopping;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1450),
    );
    if (_animating) _pulse.repeat();
  }

  @override
  void didUpdateWidget(covariant _Cta oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_animating && !_pulse.isAnimating) {
      _pulse.repeat();
    } else if (!_animating && _pulse.isAnimating) {
      _pulse.stop();
      _pulse.reset();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final primary = state == CoreState.stopped;
    final connected = state == CoreState.connected;
    final reconnecting = state == CoreState.reconnecting;
    final busy = state.busy;
    final stopping = state == CoreState.stopping;
    final accent = reconnecting ? Ox.warn : Ox.blue;

    final label = switch (state) {
      CoreState.stopped => 'Connect',
      CoreState.connected => 'Disconnect',
      CoreState.stopping => 'Disconnecting',
      _ => 'Cancel connection',
    };

    return Center(
      child: Pressable(
        onTap: widget.onTap,
        semanticLabel: label,
        borderRadius: BorderRadius.circular(99),
        child: AnimatedBuilder(
          animation: _pulse,
          builder: (context, child) {
            final t = _pulse.value;
            final wave = 0.5 - 0.5 * math.cos(t * math.pi * 2);
            return AnimatedContainer(
              duration: Ox.medium,
              curve: Ox.easeInOut,
              constraints: const BoxConstraints(minWidth: 214),
              height: 52,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(99),
                gradient: primary
                    ? const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF1A7BFF), Ox.blueCta, Color(0xFF0052D4)],
                      )
                    : null,
                color: primary ? null : Ox.tileHi,
                border: Border.all(
                  color: primary
                      ? Ox.blueSoft.withValues(alpha: 0.45)
                      : busy
                          ? accent.withValues(alpha: 0.35 + 0.45 * wave)
                          : connected
                              ? Ox.danger.withValues(alpha: 0.34)
                              : Ox.hairlineSoft,
                  width: busy ? 1.4 : 1.0,
                ),
                boxShadow: primary
                    ? [
                        BoxShadow(
                          color: Ox.blue.withValues(alpha: 0.34),
                          blurRadius: 22,
                          offset: const Offset(0, 8),
                        ),
                      ]
                    : busy
                        ? [
                            BoxShadow(
                              color: accent.withValues(alpha: 0.14 + 0.18 * wave),
                              blurRadius: 18 + 8 * wave,
                              offset: const Offset(0, 4),
                            ),
                          ]
                        : const <BoxShadow>[],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    if (busy)
                      Positioned.fill(
                        child: FractionallySizedBox(
                          widthFactor: 0.55,
                          alignment: Alignment(-1.8 + 3.6 * t, 0),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  accent.withValues(alpha: 0),
                                  accent.withValues(alpha: 0.22),
                                  accent.withValues(alpha: 0),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 26),
                      child: child,
                    ),
                  ],
                ),
              ),
            );
          },
          child: BlurSwitcher(
            duration: const Duration(milliseconds: 240),
            child: Row(
              key: ValueKey<CoreState>(state),
              mainAxisSize: MainAxisSize.min,
              children: [
                if (busy || stopping)
                  SizedBox(
                    width: 17,
                    height: 17,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: stopping ? Ox.secondary : accent,
                    ),
                  )
                else
                  Icon(
                    primary ? Icons.power_settings_new_rounded : Icons.power_off_rounded,
                    size: 19,
                    color: primary ? Colors.white : Ox.danger,
                  ),
                const SizedBox(width: 10),
                Text(
                  label,
                  style: Ox.body(
                    16,
                    weight: FontWeight.w600,
                    color: primary ? Colors.white : (stopping ? Ox.secondary : Ox.text),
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

/// The small status capsule: a dot that breathes while working, and a word.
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
              color: widget.color,
              boxShadow: v > 0.02
                  ? [
                      BoxShadow(
                        color: widget.color.withValues(alpha: 0.55 * v),
                        blurRadius: 8,
                        spreadRadius: 1.5 * v,
                      ),
                    ]
                  : null,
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
        const gap = 12.0;
        final cols = box.maxWidth >= 640 ? 4 : (box.maxWidth >= 300 ? 2 : 1);
        final w = ((box.maxWidth - gap * (cols - 1)) / cols).floorToDouble();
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
          children: [for (final t in tiles) SizedBox(width: w, height: 158, child: t)],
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
          Text('Route', style: Ox.headline(22, weight: FontWeight.w600)),
          const SizedBox(height: 14),
          ChoicePills(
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
                icon: const Icon(Icons.info_outline_rounded, size: 18),
                label: const Text('About this connection'),
              ),
              OutlinedButton.icon(
                onPressed: () => showBypassList(
                  context,
                  protocol: s.protocol,
                  socksPort: c.state == CoreState.connected ? s.socksPort : null,
                ),
                icon: const Icon(Icons.checklist_rounded, size: 18),
                label: const Text('Bypass List'),
              ),
            ],
          ),
          if (s.foxOnly) ...[
            const SizedBox(height: 18),
            FoxControls(backend: c.backend, controller: c),
          ],
          if (s.towixOnly || s.torOnly) ...[
            const SizedBox(height: 18),
            TorExitPicker(controller: c),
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
          ],
          if (s.psynexOnly || s.astralOnly) ...[
            const SizedBox(height: 18),
            Text(s.psynexOnly ? 'Psynex exit country' : 'Astral exit country', style: Ox.body(15, weight: FontWeight.w500)),
            const SizedBox(height: 10),
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () async {
                final cur = s.psynexOnly ? s.psynexCountry : s.astralCountry;
                final picked = await showCountryPickerModal(
                  context,
                  title: s.psynexOnly ? 'Psynex Exit Country' : 'Astral Exit Country',
                  subtitle: '${kPsynexCountries.length} fast countries · Zero account',
                  selectedCode: cur,
                  options: [
                    const CountryOption(
                      code: 'auto',
                      name: 'Auto (Fastest)',
                      subtitle: 'Automatically pick the quickest server',
                      isSpecial: true,
                      icon: Icons.bolt_rounded,
                    ),
                    ...kPsynexCountries,
                  ],
                );
                if (picked != null) {
                  c.updateSettings((x) {
                    if (s.psynexOnly) {
                      x.psynexCountry = picked;
                    } else {
                      x.astralCountry = picked;
                    }
                  });
                }
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: Ox.field,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Ox.blue.withValues(alpha: 0.35)),
                ),
                child: Row(
                  children: [
                    if ((s.psynexOnly ? s.psynexCountry : s.astralCountry) == 'auto')
                      Icon(Icons.bolt_rounded, size: 20, color: Ox.link)
                    else
                      CountryFlag(code: s.psynexOnly ? s.psynexCountry : s.astralCountry, size: 26),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            psynexCountryName(s.psynexOnly ? s.psynexCountry : s.astralCountry),
                            style: Ox.body(14.5, weight: FontWeight.w600),
                          ),
                          Text('Tap to choose exit country', style: Ox.body(12, color: Ox.tertiary)),
                        ],
                      ),
                    ),
                    Icon(Icons.unfold_more_rounded, size: 20, color: Ox.link),
                  ],
                ),
              ),
            ),
          ],
          if (!s.noTunnel) ...[
            const SizedBox(height: 18),
            Text('Exit location', style: Ox.body(15, weight: FontWeight.w500)),
            const SizedBox(height: 10),
            Segmented(
              options: const {'nearest': 'Nearest (Direct)', 'country': 'Select Country'},
              value: s.tunnelExitMode,
              onChanged: (v) => c.updateSettings((x) => x.tunnelExitMode = v),
            ),
            const SizedBox(height: 10),
            if (s.tunnelExitMode == 'nearest')
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: Ox.field,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Ox.hairlineSoft),
                ),
                child: Row(
                  children: [
                    Icon(Icons.bolt_rounded, size: 18, color: Ox.auroraCyan),
                    const SizedBox(width: 10),
                    Text('Nearest Edge', style: Ox.body(14, weight: FontWeight.w600)),
                    const Spacer(),
                    Text('Direct · Lowest Latency', style: Ox.body(12, color: Ox.tertiary)),
                  ],
                ),
              )
            else
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () async {
                  final picked = await showCountryPickerModal(
                    context,
                    title: '${Choices.protocols[s.protocol] ?? "Tunnel"} Exit Country',
                    subtitle: 'Fast Psynex exit over ${Choices.protocolLong(s.protocol)}',
                    selectedCode: s.tunnelExitCountry,
                    options: kPsynexCountries,
                  );
                  if (picked != null && picked.isNotEmpty) {
                    c.updateSettings((x) => x.tunnelExitCountry = picked);
                  }
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: Ox.field,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Ox.blue.withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    children: [
                      CountryFlag(code: s.tunnelExitCountry, size: 26),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(psynexCountryName(s.tunnelExitCountry), style: Ox.body(14.5, weight: FontWeight.w600)),
                            Text('Tap to switch country (${kPsynexCountries.length} available)', style: Ox.body(12, color: Ox.tertiary)),
                          ],
                        ),
                      ),
                      Icon(Icons.unfold_more_rounded, size: 20, color: Ox.link),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 8),
            _Hint(
              s.tunnelExitMode == 'nearest'
                  ? 'Direct ${Choices.protocolLong(s.protocol)} routes straight through the nearest edge for maximum speed.'
                  : 'Routes ${Choices.protocolLong(s.protocol)} into a fast ${psynexCountryName(s.tunnelExitCountry)} exit node.',
            ),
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
          if (!s.foxOnly)
            SwitchRow(
              title: 'Local HTTP proxy',
              subtitle: s.httpProxy
                  ? 'HTTP proxy is available at the address below.'
                  : 'Enable an HTTP proxy alongside the always-available SOCKS5 proxy.',
              value: s.httpProxy,
              onChanged: (v) => c.updateSettings((x) => x.httpProxy = v),
            ),
          if (c.backend.supportsSystemProxy && !s.foxOnly)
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
          if (s.chain == 'psiphon' && !s.noTunnel && c.backend.supportsPsiphon)
            _AddressRow(label: 'Psiphon', address: '$host:${s.psiphonPort}'),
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
            icon: const Icon(Icons.copy_rounded, size: 18, color: Ox.blue),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: address));
              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                SnackBar(content: Text('$label address copied to clipboard.'), duration: const Duration(seconds: 2)),
              );
            },
          ),
        ],
      ),
    );
  }
}
