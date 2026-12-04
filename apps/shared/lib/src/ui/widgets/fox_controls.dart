import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/backend.dart';
import '../../core/cloudflare_relay.dart';
import '../../core/controller.dart';
import '../../core/platform_links.dart';
import '../theme.dart';
import 'motion.dart';
import 'section.dart';
import 'country_picker_modal.dart';
import 'tor_exit_picker.dart' show CountryFlag;
import 'cloudflare_relay_setup.dart';
import 'fox_web_signin.dart';

/// Shared revision notifier so the Fox Account Required modal and FoxControls stay in sync.
final ValueNotifier<int> foxAccountsRevisionNotifier = ValueNotifier<int>(0);

/// Intercepts Connect taps when the Fox route is selected and no Firefox Account has been added,
/// showing a custom modal that guides the user to create or sign in to an account first.
Future<void> handleConnectTap(BuildContext context, CoreController c) async {
  if (!c.canToggle) return;
  if (c.state == CoreState.stopped && !c.reconnectPending) {
    if (c.settings.foxOnly) {
      final hasAccount = await c.hasFoxAccount(refresh: true);
      if (!hasAccount) {
        if (context.mounted) {
          await showFoxAccountRequiredModal(
            context,
            backend: c.backend,
            controller: c,
          );
        }
        return;
      }
    }
  }
  await c.toggle();
}

/// Custom modal shown when the user taps Connect on the Fox route with no account configured.
Future<void> showFoxAccountRequiredModal(
  BuildContext context, {
  required CoreBackend backend,
  CoreController? controller,
}) async {
  final action = await showGeneralDialog<String>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Firefox Account required',
    barrierColor: Colors.black.withValues(alpha: 0.62),
    transitionDuration: const Duration(milliseconds: 240),
    pageBuilder: (dialogContext, animation, secondaryAnimation) {
      return Center(
        child: Material(
          color: Colors.transparent,
          child: Container(
            width: double.infinity,
            constraints: const BoxConstraints(maxWidth: 430),
            margin: const EdgeInsets.all(24),
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Ox.card,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Ox.hairlineSoft),
              boxShadow: const <BoxShadow>[],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: Ox.blueWash,
                        borderRadius: BorderRadius.circular(15),
                        border: Border.all(color: Ox.blue.withValues(alpha: 0.28)),
                      ),
                      alignment: Alignment.center,
                      child: SvgPicture.asset(
                        'assets/protocols/fox.svg',
                        package: 'oryvex_shared',
                        width: 26,
                        height: 26,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: 'Close',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      icon: Icon(Icons.close_rounded, size: 20, color: Ox.secondary),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Text('Account Required for Fox', style: Ox.headline(22, weight: FontWeight.w700)),
                const SizedBox(height: 8),
                Text(
                  'You need to create or sign in to a Firefox Account before connecting with Fox. '
                  'Once your account is added, OryvexVPN will provision your device keys and load available countries.',
                  style: Ox.body(14, color: Ox.secondary, height: 1.45),
                ),
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Ox.blueCta,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () => Navigator.of(dialogContext).pop('web'),
                    icon: const Icon(Icons.person_add_alt_1_rounded, size: 19),
                    label: Text(
                      'Create / Sign in with Mozilla',
                      style: Ox.body(15, weight: FontWeight.w600, color: Colors.white),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Ox.text,
                      side: BorderSide(color: Ox.hairline),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () => Navigator.of(dialogContext).pop('direct'),
                    icon: const Icon(Icons.key_rounded, size: 18),
                    label: Text(
                      'Other sign-in (Email & Password)',
                      style: Ox.body(14, weight: FontWeight.w600, color: Ox.text),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.center,
                  child: TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: Text(
                      'Not now',
                      style: Ox.body(14, weight: FontWeight.w500, color: Ox.secondary),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );

  if (!context.mounted || action == null) return;
  if (action == 'web') {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => FoxWebSignIn(backend: backend)),
    );
  } else if (action == 'direct') {
    await showOxDialog<void>(
      context: context,
      builder: (_) => _FoxSignIn(backend: backend),
    );
  }
  if (controller != null) {
    final hasAccount = await controller.hasFoxAccount(refresh: true);
    controller.updateFoxAccountCount(controller.foxAccountCount ?? (hasAccount ? 1 : 0), bumpRevision: true);
  }
  foxAccountsRevisionNotifier.value++;
}

/// Parsed data allowance / quota summary for a Fox (Firefox Account VPN) account.
class FoxAccountQuota {
  const FoxAccountQuota({
    required this.hasUsage,
    required this.unlimited,
    required this.limitBytes,
    required this.usedBytes,
    required this.remainingBytes,
    required this.usedPercent,
    this.resetAt,
    this.checkedAt,
  });

  final bool hasUsage;
  final bool unlimited;
  final int limitBytes;
  final int usedBytes;
  final int remainingBytes;
  final double usedPercent;
  final DateTime? resetAt;
  final DateTime? checkedAt;

  bool get hasFiniteLimit => hasUsage && !unlimited && limitBytes > 0;

  static FoxAccountQuota fromAccount(Map<String, dynamic> account) {
    final rawUsage = account['usage'];
    if (rawUsage is! Map) {
      return const FoxAccountQuota(
        hasUsage: false,
        unlimited: false,
        limitBytes: 0,
        usedBytes: 0,
        remainingBytes: 0,
        usedPercent: 0,
      );
    }
    final usage = Map<String, dynamic>.from(rawUsage);
    final unlimited = usage['unlimited'] == true;
    final limitRaw = _asInt(usage['limit_bytes']);
    final remainingRaw = _asInt(usage['remaining_bytes']);
    final limit = limitRaw > 0 ? limitRaw : 0;
    final remaining = unlimited
        ? 0
        : (limit > 0
            ? remainingRaw.clamp(0, limit)
            : (remainingRaw > 0 ? remainingRaw : 0));
    final used = unlimited ? 0 : (limit > 0 ? (limit - remaining).clamp(0, limit) : 0);
    final apiPct = account['used_percent'];
    double pct = 0;
    if (!unlimited && limit > 0) {
      if (apiPct is num && apiPct.isFinite && apiPct >= 0) {
        pct = apiPct.toDouble().clamp(0.0, 100.0);
      } else {
        pct = (used * 100.0 / limit).clamp(0.0, 100.0);
      }
    }
    return FoxAccountQuota(
      hasUsage: true,
      unlimited: unlimited,
      limitBytes: limit,
      usedBytes: used,
      remainingBytes: remaining,
      usedPercent: pct,
      resetAt: _parseTime(usage['reset_at']),
      checkedAt: _parseTime(usage['checked_at']),
    );
  }

  static int _asInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim()) ?? 0;
    return 0;
  }

  static DateTime? _parseTime(Object? value) {
    if (value is! String || value.trim().isEmpty) return null;
    final dt = DateTime.tryParse(value.trim());
    if (dt == null || dt.year <= 1) return null;
    return dt.toLocal();
  }

  static String formatResetDate(DateTime dt) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final m = months[(dt.month - 1).clamp(0, 11)];
    return '$m ${dt.day}, ${dt.year}';
  }
}

/// Fox's account and location controls live in the same route card as other
/// connections. All service requests remain on the device, via the backend.
class FoxControls extends StatefulWidget {
  const FoxControls({super.key, required this.backend, this.controller});
  final CoreBackend backend;
  final CoreController? controller;

  @override
  State<FoxControls> createState() => _FoxControlsState();
}

class _FoxControlsState extends State<FoxControls> {
  bool loading = true;
  bool _refreshingQuota = false;
  String? error;
  List<Map<String, dynamic>> accounts = [];
  Map<String, dynamic>? activeAccountStatus;
  int foxSessionBytes = 0;
  int _lastApiUsedBytes = -1;
  Timer? _liveQuotaTimer;
  DateTime? _lastGuardianSync;
  List<Map<String, dynamic>> locations = [];
  String selected = '';
  bool systemProxySupported = false;
  bool systemProxyEnabled = false;
  int _seenRevision = 0;
  CoreState? _lastCoreState;

  List<Map<String, dynamic>> _list(Object? value) => value is List
      ? value.whereType<Map>().map((v) => Map<String, dynamic>.from(v)).toList()
      : [];

  @override
  void initState() {
    super.initState();
    _seenRevision = widget.controller?.foxAccountsRevision ?? 0;
    _lastCoreState = widget.controller?.state;
    widget.controller?.addListener(_onControllerChanged);
    foxAccountsRevisionNotifier.addListener(_onSharedRevisionChanged);
    _syncLiveTimer();
    unawaited(refresh());
  }

  @override
  void didUpdateWidget(covariant FoxControls oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_onControllerChanged);
      _seenRevision = widget.controller?.foxAccountsRevision ?? 0;
      widget.controller?.addListener(_onControllerChanged);
    }
  }

  @override
  void dispose() {
    _liveQuotaTimer?.cancel();
    _liveQuotaTimer = null;
    foxAccountsRevisionNotifier.removeListener(_onSharedRevisionChanged);
    widget.controller?.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onSharedRevisionChanged() {
    unawaited(refresh());
  }

  void _syncLiveTimer() {
    final c = widget.controller;
    final active = c != null && c.state == CoreState.connected && c.settings.foxOnly;
    if (active && _liveQuotaTimer == null) {
      _liveQuotaTimer = Timer.periodic(const Duration(seconds: 5), (_) {
        unawaited(_pollLiveUsage());
      });
    } else if (!active && _liveQuotaTimer != null) {
      _liveQuotaTimer?.cancel();
      _liveQuotaTimer = null;
    }
  }

  Future<void> _pollLiveUsage() async {
    if (!mounted || loading || _refreshingQuota) return;
    final c = widget.controller;
    if (c == null || c.state != CoreState.connected || !c.settings.foxOnly) {
      _syncLiveTimer();
      return;
    }
    try {
      final featured = _featuredAccount();
      final featuredId = featured?['id'];
      final now = DateTime.now();
      // Every 60s, ask Fox core to fetch fresh Mozilla Guardian quota headers without dropping the tunnel.
      if (featuredId is String &&
          featuredId.isNotEmpty &&
          (_lastGuardianSync == null || now.difference(_lastGuardianSync!) >= const Duration(seconds: 60))) {
        _lastGuardianSync = now;
        try {
          await widget.backend.foxRequest('POST', '/api/accounts/${Uri.encodeComponent(featuredId)}/refresh', {});
        } catch (_) {}
      }
      final accountData = await widget.backend.foxRequest('GET', '/api/accounts');
      final state = await widget.backend.foxRequest('GET', '/api/status');
      if (!mounted) return;
      final loadedAccounts = _list(accountData['accounts']);
      final statusActive = state['active_account'] is Map
          ? Map<String, dynamic>.from(state['active_account'] as Map)
          : null;
      final liveBytes = _extractTrafficBytes(state);
      final nextFeatured = statusActive ?? (loadedAccounts.isNotEmpty ? loadedAccounts.first : null);
      final apiUsed = nextFeatured != null ? FoxAccountQuota.fromAccount(nextFeatured).usedBytes : 0;
      if (apiUsed != _lastApiUsedBytes) {
        _lastApiUsedBytes = apiUsed;
      }
      setState(() {
        accounts = loadedAccounts;
        activeAccountStatus = statusActive;
        foxSessionBytes = liveBytes;
      });
    } catch (_) {}
  }

  void _onControllerChanged() {
    final c = widget.controller;
    final rev = c?.foxAccountsRevision ?? 0;
    final st = c?.state;
    final justConnected = st == CoreState.connected && _lastCoreState != CoreState.connected;
    final justStopped = st == CoreState.stopped && _lastCoreState != CoreState.stopped;
    _lastCoreState = st;
    _syncLiveTimer();
    if (justStopped) {
      foxSessionBytes = 0;
    }
    if (rev != _seenRevision || (justConnected && c?.settings.foxOnly == true)) {
      _seenRevision = rev;
      _lastGuardianSync = null;
      unawaited(refresh());
    } else if (st == CoreState.connected && c?.settings.foxOnly == true && mounted) {
      final live = (c!.sessionUpBytes + c.sessionDownBytes).round();
      if ((live - foxSessionBytes).abs() >= 16384) {
        setState(() => foxSessionBytes = live);
      }
    }
  }

  Future<void> refresh() async {
    if (mounted) setState(() { loading = true; error = null; });
    try {
      final accountData = await widget.backend.foxRequest('GET', '/api/accounts');
      final state = await widget.backend.foxRequest('GET', '/api/status');
      final loadedAccounts = _list(accountData['accounts']);
      widget.controller?.updateFoxAccountCount(loadedAccounts.length);
      if (!mounted) return;
      final statusActive = state['active_account'] is Map
          ? Map<String, dynamic>.from(state['active_account'] as Map)
          : null;
      setState(() {
        accounts = loadedAccounts;
        activeAccountStatus = statusActive;
        foxSessionBytes = _extractTrafficBytes(state);
        selected = (state['selection'] as String? ?? '').toUpperCase();
        if (selected == 'FASTEST') selected = 'fastest';
        systemProxySupported = !widget.backend.isAndroid &&
            state['system_proxy_supported'] == true;
        systemProxyEnabled = state['system_proxy'] == 'set';
        error = null;
      });
      // Do not make first-time sign-in wait on a server-list request.
      if (loadedAccounts.isNotEmpty) {
        final locationData = await widget.backend.foxRequest('GET', '/api/locations');
        if (mounted) setState(() => locations = _list(locationData['locations']));
      } else if (mounted) {
        setState(() => locations = []);
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> changeLocation(String value) async {
    setState(() { loading = true; error = null; });
    try {
      await widget.backend.foxRequest('POST', '/api/location', {'country': value});
      await refresh();
    } catch (e) {
      if (mounted) setState(() { loading = false; error = e.toString(); });
    }
  }

  Future<void> changeSystemProxy(bool enabled) async {
    setState(() { loading = true; error = null; });
    try {
      await widget.backend.foxRequest('POST', '/api/system-proxy', {
        'mode': enabled ? 'set' : 'clear',
      });
      await refresh();
    } catch (e) {
      if (mounted) setState(() { loading = false; error = e.toString(); });
    }
  }

  Future<void> addAccount() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => FoxWebSignIn(backend: widget.backend),
    ));
    if (mounted) await refresh();
  }

  Future<void> activateAccount(Map<String, dynamic> account) async {
    final id = account['id'];
    if (id is! String || id.isEmpty) return;
    setState(() { loading = true; error = null; });
    try {
      await widget.backend.foxRequest('POST', '/api/accounts/${Uri.encodeComponent(id)}/activate', {});
      await refresh();
    } catch (e) {
      if (mounted) setState(() { loading = false; error = e.toString(); });
    }
  }

  Future<void> manage(Map<String, dynamic> account, String action) async {
    if (action == 'remove') return remove(account);
    if (action == 'activate') return activateAccount(account);
    final id = account['id'];
    if (id is! String || id.isEmpty) return;
    setState(() { loading = true; error = null; });
    try {
      if (action == 'toggle') {
        await widget.backend.foxRequest('POST', '/api/accounts/${Uri.encodeComponent(id)}/enabled', {'enabled': account['enabled'] != true});
      } else if (action == 'refresh') {
        await widget.backend.foxRequest('POST', '/api/accounts/${Uri.encodeComponent(id)}/refresh', {});
      }
      await refresh();
    } catch (e) {
      if (mounted) setState(() { loading = false; error = e.toString(); });
    }
  }

  Future<void> pingLocations() async {
    setState(() { loading = true; error = null; });
    try {
      await widget.backend.foxRequest('POST', '/api/locations/ping', {});
      await refresh();
    } catch (e) {
      if (mounted) setState(() { loading = false; error = e.toString(); });
    }
  }

  Future<void> remove(Map<String, dynamic> account) async {
    final id = account['id'];
    if (id is! String || id.isEmpty) return;
    final yes = await showOxDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('Remove account?'),
      content: Text('Remove ${account['email'] ?? 'this account'} from OryvexVPN?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Remove')),
      ],
    ));
    if (yes != true || !mounted) return;
    setState(() { loading = true; error = null; });
    try {
      await widget.backend.foxRequest('DELETE', '/api/accounts/${Uri.encodeComponent(id)}');
      await refresh();
    } catch (e) {
      if (mounted) setState(() { loading = false; error = e.toString(); });
    }
  }

  int _extractTrafficBytes(Map<String, dynamic> state) {
    final proxy = state['proxy'];
    if (proxy is Map && proxy['traffic'] is Map) {
      final t = Map<String, dynamic>.from(proxy['traffic'] as Map);
      int n(String k) {
        final v = t[k];
        if (v is int) return v;
        if (v is num) return v.toInt();
        return 0;
      }
      final total = n('up') + n('down') + n('direct_up') + n('direct_down');
      if (total > 0) return total;
    }
    final c = widget.controller;
    if (c != null) return (c.sessionUpBytes + c.sessionDownBytes).round();
    return 0;
  }

  Future<void> refreshAccountQuota(String id) async {
    if (id.isEmpty || _refreshingQuota) return;
    setState(() { _refreshingQuota = true; error = null; });
    try {
      await widget.backend.foxRequest('POST', '/api/accounts/${Uri.encodeComponent(id)}/refresh', {});
      final accountData = await widget.backend.foxRequest('GET', '/api/accounts');
      final state = await widget.backend.foxRequest('GET', '/api/status');
      final loadedAccounts = _list(accountData['accounts']);
      final statusActive = state['active_account'] is Map
          ? Map<String, dynamic>.from(state['active_account'] as Map)
          : null;
      if (mounted) {
        setState(() {
          accounts = loadedAccounts;
          activeAccountStatus = statusActive;
        foxSessionBytes = _extractTrafficBytes(state);
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => _refreshingQuota = false);
    }
  }

  Map<String, dynamic>? _featuredAccount() {
    Map<String, dynamic>? pick;
    for (final acc in accounts) {
      if (acc['active'] == true) {
        pick = acc;
        break;
      }
    }
    pick ??= activeAccountStatus;
    if (pick == null) {
      for (final acc in accounts) {
        if (acc['enabled'] == true) {
          pick = acc;
          break;
        }
      }
    }
    pick ??= accounts.isNotEmpty ? accounts.first : null;
    if (pick != null &&
        pick['usage'] == null &&
        activeAccountStatus != null &&
        activeAccountStatus!['id'] == pick['id'] &&
        activeAccountStatus!['usage'] != null) {
      return activeAccountStatus;
    }
    return pick;
  }

  String _accountSubtitle(Map<String, dynamic> account, FoxAccountQuota quota) {
    final parts = <String>[];
    final status = (account['status'] as String? ?? '').trim();
    if (status.isNotEmpty) parts.add(status);
    if (account['active'] == true) parts.add('active');
    if (quota.unlimited) {
      parts.add('Unlimited');
    } else if (quota.hasFiniteLimit) {
      parts.add(
        '${CoreController.formatBytes(quota.remainingBytes)} left of ${CoreController.formatBytes(quota.limitBytes)}',
      );
    }
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final selectedExists = selected.isEmpty || selected == 'fastest' ||
        locations.any((item) => (item['code'] as String? ?? '').toUpperCase() == selected);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Firefox Account', style: Ox.body(15, weight: FontWeight.w500)),
      const SizedBox(height: 5),
      Text('Unofficial client. Mozilla VPN service access is required.', style: Ox.body(13, color: Ox.secondary)),
      if (loading) const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: LinearProgressIndicator()),
      if (error != null) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
      if (accounts.isEmpty && !loading) const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('No accounts added yet.')),
      for (final account in accounts) ...[
        Builder(builder: (context) {
          final quota = FoxAccountQuota.fromAccount(account);
          final subtitle = _accountSubtitle(account, quota);
          return ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              account['active'] == true ? Icons.check_circle : Icons.account_circle_outlined,
              color: account['active'] == true ? Ox.blue : Ox.secondary,
            ),
            title: Text(
              '${account['email'] ?? account['name'] ?? 'Firefox Account'}',
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
              ],
            ),
            trailing: PopupMenuButton<String>(
              enabled: !loading,
              tooltip: 'Manage account',
              onSelected: (action) => unawaited(manage(account, action)),
              itemBuilder: (_) => [
                if (account['active'] != true && account['enabled'] == true) const PopupMenuItem(value: 'activate', child: Text('Use this account')),
                PopupMenuItem(value: 'toggle', child: Text(account['enabled'] == true ? 'Disable account' : 'Enable account')),
                const PopupMenuItem(value: 'refresh', child: Text('Refresh usage')),
                const PopupMenuItem(value: 'remove', child: Text('Remove account')),
              ],
            ),
          );
        }),
      ],
      Wrap(spacing: 8, children: [
        OutlinedButton.icon(onPressed: loading ? null : addAccount, icon: const Icon(Icons.person_add_alt_1), label: const Text('Sign in with Mozilla')),
        TextButton(onPressed: loading ? null : () async {
          await showOxDialog<void>(context: context, builder: (_) => _FoxSignIn(backend: widget.backend));
          if (mounted) await refresh();
        }, child: const Text('Other sign-in')),
        TextButton.icon(onPressed: loading ? null : refresh, icon: const Icon(Icons.refresh), label: const Text('Refresh')),
      ]),
      const SizedBox(height: 16),
      Text('Country', style: Ox.body(15, weight: FontWeight.w500)),
      const SizedBox(height: 8),
      Builder(builder: (context) {
        final effective = selectedExists ? selected : '';
        Map<String, dynamic>? currentLoc;
        for (final item in locations) {
          if ((item['code'] as String? ?? '').toUpperCase() == effective.toUpperCase()) {
            currentLoc = item;
            break;
          }
        }
        final label = effective.isEmpty
            ? 'Recommended'
            : (effective == 'fastest'
                ? 'Fastest'
                : '${currentLoc?['name'] ?? effective}');
        return InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: loading
              ? null
              : () async {
                  final picked = await showCountryPickerModal(
                    context,
                    title: 'Fox Exit Location',
                    subtitle: '${locations.length} countries available',
                    selectedCode: effective,
                    options: [
                      const CountryOption(
                        code: '',
                        name: 'Recommended',
                        subtitle: 'Optimal Fox edge',
                        isSpecial: true,
                        icon: Icons.auto_awesome_rounded,
                      ),
                      const CountryOption(
                        code: 'fastest',
                        name: 'Fastest',
                        subtitle: 'Lowest measured latency',
                        isSpecial: true,
                        icon: Icons.bolt_rounded,
                      ),
                      for (final item in locations)
                        if ((item['code'] as String? ?? '').isNotEmpty)
                          CountryOption(
                            code: (item['code'] as String).toUpperCase(),
                            name: '${item['name'] ?? item['code']}',
                            badge: (item['ping_ms'] is num && (item['ping_ms'] as num) > 0)
                                ? '${item['ping_ms']} ms'
                                : null,
                          ),
                    ],
                  );
                  if (picked != null) unawaited(changeLocation(picked));
                },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: Ox.field,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Ox.blue.withValues(alpha: 0.32)),
            ),
            child: Row(
              children: [
                if (effective.length == 2)
                  CountryFlag(code: effective.toLowerCase(), size: 26)
                else
                  Icon(
                    effective == 'fastest' ? Icons.bolt_rounded : Icons.auto_awesome_rounded,
                    size: 20,
                    color: Ox.link,
                  ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: Ox.body(14.5, weight: FontWeight.w600)),
                      Text('Tap to choose country', style: Ox.body(12, color: Ox.tertiary)),
                    ],
                  ),
                ),
                Icon(Icons.unfold_more_rounded, size: 20, color: Ox.link),
              ],
            ),
          ),
        );
      }),
      if (locations.isNotEmpty) Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(onPressed: loading ? null : pingLocations, icon: const Icon(Icons.speed), label: const Text('Test country latency')),
      ),
      if (!selectedExists) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Selected country $selected is not in the current list.', style: Ox.body(13, color: Ox.secondary))),
      if (systemProxySupported)
        SwitchRow(
          title: 'Set system proxy',
          subtitle: systemProxyEnabled
              ? 'Apps that follow your system proxy setting use Fox while connected; other apps can use SOCKS5 manually.'
              : 'Point apps that follow your system proxy setting at Fox; other apps can use SOCKS5 manually.',
          value: systemProxyEnabled,
          enabled: !loading,
          onChanged: (enabled) => unawaited(changeSystemProxy(enabled)),
        ),
      const SizedBox(height: 8),
      Text('Fox keeps its local SOCKS5 proxy available. Android can use whole-device VPN.', style: Ox.body(13, color: Ox.secondary)),
      const SizedBox(height: 18),
      _FoxRelaySection(backend: widget.backend),
    ]);
  }
}


class _FoxRelaySection extends StatefulWidget {
  const _FoxRelaySection({required this.backend});
  final CoreBackend backend;

  @override
  State<_FoxRelaySection> createState() => _FoxRelaySectionState();
}

class _FoxRelaySectionState extends State<_FoxRelaySection> {
  final TextEditingController _customUrl = TextEditingController();
  List<CloudflareRelayRecord> _records = const [];
  FoxRelayInfo? _active;
  bool _loading = true;
  bool _savingCustom = false;
  String? _error;
  String? _notice;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  @override
  void dispose() {
    _customUrl.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      List<CloudflareRelayRecord> records = const [];
      try {
        records = await CloudflareRelayStore.load();
      } catch (_) {
        records = const [];
      }
      FoxRelayInfo? active;
      String? error;
      try {
        active = await CloudflareRelayClient.readFoxRelay(widget.backend);
      } catch (_) {
        error = 'Could not load the current Fox relay status.';
      }
      if (mounted) {
        setState(() {
          _active = active;
          _records = records;
          _error = error;
          if (_customUrl.text.trim().isEmpty && active != null && active.displayAddress.isNotEmpty) {
            _customUrl.text = active.displayAddress;
          }
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _applyCustomUrl() async {
    final raw = _customUrl.text.trim();
    if (raw.isEmpty) {
      setState(() { _error = 'Enter a custom Fox relay URL (e.g. https://relay.example.workers.dev).'; _notice = null; });
      return;
    }
    final normalized = raw.contains('://') ? raw : 'https://$raw';
    final uri = Uri.tryParse(normalized);
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http') || uri.host.isEmpty) {
      setState(() { _error = 'Invalid relay URL. Use a full https:// address.'; _notice = null; });
      return;
    }
    setState(() { _savingCustom = true; _error = null; _notice = null; });
    final client = CloudflareRelayClient();
    try {
      await client.configureFoxRelay(widget.backend, normalized);
      final publicUrl = '${uri.scheme}://${uri.host}${uri.hasPort ? ':${uri.port}' : ''}';
      final scriptName = uri.host.split('.').first.isNotEmpty ? uri.host.split('.').first : uri.host;
      try {
        await CloudflareRelayStore.remember(
          CloudflareRelayDeployment(scriptName: scriptName, publicUrl: publicUrl),
        );
      } catch (_) {}
      if (!mounted) return;
      setState(() { _notice = 'Custom Fox relay URL saved and activated.'; });
      await _refresh();
    } on BackendException catch (e) {
      if (mounted) setState(() => _error = 'Could not save custom Fox relay URL: ${e.message}');
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not apply custom Fox relay URL.');
    } finally {
      client.close();
      if (mounted) setState(() => _savingCustom = false);
    }
  }

  Future<void> _addRelay() async {
    await showCloudflareRelaySetup(context, backend: widget.backend);
    if (mounted) await _refresh();
  }

  Future<void> _manageRelays() async {
    await showOxDialog<void>(
      context: context,
      builder: (_) => _FoxRelayManager(backend: widget.backend),
    );
    if (mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 1),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(child: Text('My relays', style: Ox.body(15, weight: FontWeight.w600))),
            if (_loading)
              const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
            else
              IconButton(
                tooltip: 'Refresh relays',
                onPressed: _refresh,
                icon: const Icon(Icons.refresh_rounded, size: 19),
                visualDensity: VisualDensity.compact,
              ),
          ],
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 8),
            child: Text(_error!, style: Ox.body(13, color: Ox.warn)),
          ),
        if (_notice != null)
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 8),
            child: Text(_notice!, style: Ox.body(13, color: Ox.success)),
          ),
        if (!_loading && _records.isEmpty && _active == null)
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 8),
            child: Text('No relays added yet. Add a personal Cloudflare relay or paste a custom relay URL below.', style: Ox.body(13, color: Ox.secondary)),
          ),
        if (_active != null && !_records.any((relay) => relay.endpointKey == _active!.endpointKey))
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(_active!.enabled ? Icons.cloud_done_outlined : Icons.cloud_off_outlined,
                color: _active!.enabled ? Ox.success : Ox.tertiary),
            title: Text(_active!.displayAddress, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(_active!.enabled ? 'Active for Fox requests' : 'Saved, currently disabled'),
          ),
        if (_records.isNotEmpty)
          for (final relay in _records)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: Icon(
                _active?.endpointKey == relay.endpointKey ? Icons.check_circle_outline_rounded : Icons.cloud_outlined,
                color: _active?.endpointKey == relay.endpointKey ? Ox.success : Ox.tertiary,
              ),
              title: Text(relay.scriptName, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(
                _active?.endpointKey == relay.endpointKey ? 'Active' : Uri.tryParse(relay.publicUrl)?.host ?? relay.publicUrl,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        const SizedBox(height: 10),
        Text('Custom Fox Relay URL', style: Ox.body(12.5, weight: FontWeight.w600, color: Ox.secondary)),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _customUrl,
                enabled: !_savingCustom,
                keyboardType: TextInputType.url,
                style: Ox.code(12.5),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: 'https://your-relay.workers.dev/?secret=...',
                  hintStyle: Ox.code(12, color: Ox.tertiary),
                  filled: true,
                  fillColor: Ox.field,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(Ox.radiusField),
                    borderSide: BorderSide(color: Ox.hairline),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(Ox.radiusField),
                    borderSide: BorderSide(color: Ox.hairline),
                  ),
                ),
                onSubmitted: (_) => _applyCustomUrl(),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: (_loading || _savingCustom) ? null : _applyCustomUrl,
              icon: _savingCustom
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.check_rounded, size: 17),
              label: const Text('Use URL'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            OutlinedButton.icon(
              onPressed: _loading ? null : _addRelay,
              icon: const Icon(Icons.add_link_rounded),
              label: const Text('Deploy CF relay'),
            ),
            TextButton.icon(
              onPressed: _manageRelays,
              icon: const Icon(Icons.tune_rounded),
              label: const Text('Manage relays'),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Fox relays carry account and service requests only, not general VPN traffic.',
          style: Ox.body(12, color: Ox.tertiary),
        ),
      ],
    );
  }
}

class _FoxRelayManager extends StatefulWidget {
  const _FoxRelayManager({required this.backend});
  final CoreBackend backend;

  @override
  State<_FoxRelayManager> createState() => _FoxRelayManagerState();
}

class _FoxRelayManagerState extends State<_FoxRelayManager> {
  List<CloudflareRelayRecord> _records = const [];
  FoxRelayInfo? _active;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  String? _health;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      List<CloudflareRelayRecord> records = const [];
      try {
        records = await CloudflareRelayStore.load();
      } catch (_) {
        records = const [];
      }
      FoxRelayInfo? active;
      String? error;
      try {
        active = await CloudflareRelayClient.readFoxRelay(widget.backend);
      } catch (_) {
        error = 'Could not load the current Fox relay status.';
      }
      if (mounted) setState(() { _active = active; _records = records; _error = error; });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _setEnabled(bool enabled) async {
    setState(() { _busy = true; _error = null; });
    try {
      await CloudflareRelayClient.setFoxRelayEnabled(widget.backend, enabled);
      await _load();
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not update the Fox relay setting.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _testRelay() async {
    setState(() { _busy = true; _health = null; _error = null; });
    try {
      final result = await widget.backend.foxRequest('POST', '/api/relay/test', {});
      if (mounted) {
        setState(() => _health = result['ok'] == true
            ? 'Relay health check passed from this device.'
            : 'The relay did not confirm that it is reachable.');
      }
    } catch (_) {
      if (mounted) setState(() => _health = 'Could not finish the relay health check.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _unlinkRelay() async {
    final yes = await showOxDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove relay from Fox?'),
        content: const Text('This clears Fox’s saved relay address. It does not delete the Worker from Cloudflare.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Remove from Fox')),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() { _busy = true; _error = null; });
    try {
      await CloudflareRelayClient.clearFoxRelay(widget.backend);
      await _load();
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not remove the relay from Fox.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forget(CloudflareRelayRecord relay) async {
    try {
      await CloudflareRelayStore.forget(relay.scriptName);
      await _load();
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not remove this entry from the local list.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = _active;
    return Dialog(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 560, maxHeight: MediaQuery.sizeOf(context).height - 48),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                const Icon(Icons.cloud_sync_outlined, color: Ox.blue),
                const SizedBox(width: 10),
                Expanded(child: Text('Manage Fox relays', style: Ox.headline(22))),
                IconButton(
                  tooltip: 'Close',
                  onPressed: _busy ? null : () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ]),
              Text(
                'Fox can use one relay at a time. The local list stores public Worker names only; relay secrets and Cloudflare API tokens are not saved here.',
                style: Ox.body(13, color: Ox.secondary),
              ),
              if (_loading) const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: LinearProgressIndicator()),
              if (_error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_error!, style: Ox.body(13, color: Ox.warn))),
              if (active != null) ...[
                const SizedBox(height: 18),
                Text('Current Fox relay', style: Ox.body(15, weight: FontWeight.w600)),
                const SizedBox(height: 4),
                SelectableText(active.displayAddress, style: Ox.code(13)),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Use relay for Fox requests'),
                  subtitle: Text(active.enabled ? 'Enabled' : 'Disabled'),
                  value: active.enabled,
                  onChanged: _busy ? null : _setEnabled,
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _testRelay,
                      icon: const Icon(Icons.health_and_safety_outlined),
                      label: const Text('Test relay'),
                    ),
                    TextButton.icon(
                      onPressed: _busy ? null : _unlinkRelay,
                      icon: const Icon(Icons.link_off_rounded),
                      label: const Text('Remove from Fox'),
                    ),
                  ],
                ),
                if (_health != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_health!, style: Ox.body(13, color: Ox.secondary))),
              ] else if (!_loading) ...[
                const SizedBox(height: 16),
                Text('No relay is currently configured in Fox.', style: Ox.body(14, color: Ox.secondary)),
              ],
              const SizedBox(height: 18),
              Text('My relays', style: Ox.body(15, weight: FontWeight.w600)),
              if (_records.isEmpty)
                Padding(padding: const EdgeInsets.only(top: 8), child: Text('No relays have been deployed from this device yet.', style: Ox.body(13, color: Ox.secondary))),
              for (final relay in _records)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    active?.endpointKey == relay.endpointKey ? Icons.check_circle_outline_rounded : Icons.cloud_outlined,
                    color: active?.endpointKey == relay.endpointKey ? Ox.success : Ox.tertiary,
                  ),
                  title: Text(relay.scriptName, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                    active != null && active.endpointKey == relay.endpointKey
                        ? (active.enabled ? 'Active' : 'Current, disabled')
                        : Uri.tryParse(relay.publicUrl)?.host ?? relay.publicUrl,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: IconButton(
                    tooltip: 'Forget from this device',
                    onPressed: _busy ? null : () => _forget(relay),
                    icon: const Icon(Icons.delete_outline_rounded),
                  ),
                ),
              if (_records.isNotEmpty)
                Text(
                  'Forgetting an entry only removes it from this device. Delete the Worker in your Cloudflare dashboard if you want to shut it down.',
                  style: Ox.body(12, color: Ox.tertiary),
                ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _busy ? null : () => openExternal('https://dash.cloudflare.com'),
                  icon: const Icon(Icons.open_in_new_rounded, size: 17),
                  label: const Text('Open Cloudflare dashboard'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FoxSignIn extends StatefulWidget {
  const _FoxSignIn({required this.backend});
  final CoreBackend backend;
  @override
  State<_FoxSignIn> createState() => _FoxSignInState();
}

class _FoxSignInState extends State<_FoxSignIn> {
  final email = TextEditingController();
  final password = TextEditingController();
  final answer = TextEditingController();
  Map<String, dynamic>? session;
  String? error;
  bool busy = false;
  Timer? poll;
  bool polling = false;

  @override
  void dispose() {
    poll?.cancel();
    final id = session?['id'];
    final step = session?['step'];
    if (id is String && !const ['done', 'failed', 'cancelled'].contains(step)) {
      unawaited(widget.backend.foxRequest('DELETE', '/api/signin/${Uri.encodeComponent(id)}').catchError((_) => <String, dynamic>{}));
    }
    email.dispose(); password.dispose(); answer.dispose();
    super.dispose();
  }

  void apply(Map<String, dynamic> next) {
    if (!mounted) return;
    setState(() { session = next; busy = false; error = next['error'] as String?; });
    if (const ['done', 'failed', 'cancelled'].contains(next['step'])) poll?.cancel();
  }

  Future<void> start() async {
    if (email.text.trim().isEmpty || password.text.isEmpty) {
      setState(() => error = 'Enter your email and password.');
      return;
    }
    setState(() { busy = true; error = null; });
    try {
      final result = await widget.backend.foxRequest('POST', '/api/signin', {'email': email.text.trim(), 'password': password.text});
      if (!mounted) {
        final id = result['id'];
        if (id is String && !const ['done', 'failed', 'cancelled'].contains(result['step'])) {
          unawaited(widget.backend.foxRequest('DELETE', '/api/signin/${Uri.encodeComponent(id)}').catchError((_) => <String, dynamic>{}));
        }
        return;
      }
      password.clear();
      apply(result);
      poll?.cancel();
      if (!const ['done', 'failed', 'cancelled'].contains(result['step'])) {
        poll = Timer.periodic(const Duration(seconds: 2), (_) => unawaited(check()));
        unawaited(check());
      }
    } catch (e) {
      if (mounted) {
        password.clear();
        setState(() { busy = false; error = e.toString(); });
      }
    }
  }

  Future<void> check() async {
    final id = session?['id'];
    if (polling || busy || id is! String || !mounted) return;
    polling = true;
    try { apply(await widget.backend.foxRequest('GET', '/api/signin/${Uri.encodeComponent(id)}')); }
    catch (e) { if (mounted) setState(() => error = e.toString()); }
    finally { polling = false; }
  }

  Future<void> submit() async {
    final id = session?['id'];
    if (id is! String) return;
    final value = session?['step'] == 'need_email_link' ? 'continue' : answer.text.trim();
    if (value.isEmpty) { setState(() => error = 'Enter the requested code.'); return; }
    setState(() { busy = true; error = null; });
    try {
      final next = await widget.backend.foxRequest('POST', '/api/signin/${Uri.encodeComponent(id)}', {'value': value});
      answer.clear();
      apply(next);
      unawaited(check());
    } catch (e) { if (mounted) setState(() { busy = false; error = e.toString(); }); }
  }

  Uint8List? captchaBytes() {
    final data = session?['captcha'];
    if (data is! String || !data.startsWith('data:image/')) return null;
    final comma = data.indexOf(',');
    if (comma < 0 || !data.substring(0, comma).contains(';base64')) return null;
    try { return base64Decode(data.substring(comma + 1)); } catch (_) { return null; }
  }

  @override
  Widget build(BuildContext context) {
    final step = session?['step'] as String?;
    final needsAnswer = step?.startsWith('need_') == true;
    final captcha = captchaBytes();
    return AlertDialog(
      title: const Text('Add Firefox Account'),
      content: SingleChildScrollView(child: SizedBox(width: 380, child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Unofficial client. Your account is sent to Mozilla for sign-in.'),
        const SizedBox(height: 14),
        if (session == null) ...[
          TextField(controller: email, keyboardType: TextInputType.emailAddress, autofillHints: const [AutofillHints.email], decoration: const InputDecoration(labelText: 'Email')),
          TextField(controller: password, obscureText: true, autofillHints: const [AutofillHints.password], decoration: const InputDecoration(labelText: 'Password'), onSubmitted: (_) => busy ? null : start()),
        ] else ...[
          Text('${session?['message'] ?? 'Signing in…'}'),
          if (step == 'working') const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
          if (captcha != null) Padding(padding: const EdgeInsets.only(top: 12), child: Image.memory(captcha, height: 80, errorBuilder: (_, __, ___) => const Text('Could not display CAPTCHA.'))),
          if (needsAnswer && step != 'need_email_link') TextField(controller: answer, decoration: const InputDecoration(labelText: 'Verification code or answer'), onSubmitted: (_) => busy ? null : submit()),
        ],
        if (error != null && error!.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
      ]))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(step == 'done' ? 'Close' : 'Cancel')),
        if (session == null) FilledButton(onPressed: busy ? null : start, child: const Text('Sign in')),
        if (needsAnswer) FilledButton(onPressed: busy ? null : submit, child: Text(step == 'need_email_link' ? 'I opened the link' : 'Continue')),
      ],
    );
  }
}
