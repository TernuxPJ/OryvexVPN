import 'dart:async';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:system_tray/system_tray.dart';
import 'package:window_manager/window_manager.dart';

import 'core/backend.dart';
import 'core/controller.dart';
import 'core/settings.dart';
import 'core/xray_engine.dart';
import 'core/internet_check.dart';
import 'core/maintenance_service.dart';
import 'core/update_service.dart';
import 'core/win_tray_popup.dart';
import 'ui/home_page.dart';
import 'ui/logs_page.dart';
import 'ui/changelog_page.dart';
import 'ui/maintenance_screen.dart';
import 'core/cloudflare_scanner.dart';
import 'core/remote_share_controller.dart';
import 'core/tools_registry.dart';
import 'ui/remote_share_page.dart';
import 'ui/settings_page.dart';
import 'ui/tools_page.dart';
import 'ui/theme.dart';
import 'ui/widgets/onboarding_wizard.dart';
import 'ui/widgets/brand.dart';
import 'ui/widgets/tor_exit_picker.dart' show CountryFlag;
import 'ui/widgets/fox_controls.dart';
import 'ui/widgets/motion.dart';
import 'ui/widgets/ping_card.dart';
import 'ui/widgets/port_conflict_modal.dart';
import 'ui/widgets/network_doctor_modal.dart';
import 'ui/widgets/lan_share_modal.dart';
import 'ui/widgets/rich_markdown_text.dart';
import 'ui/widgets/steps_view.dart' show OxLink;

/// Boots OryvexVPN on [backend]. Each app (desktop-src, android-src) calls this from main(),
/// after `WidgetsFlutterBinding.ensureInitialized()`.
Future<void> runOryvex(CoreBackend backend) async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isAndroid) {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarIconBrightness: Brightness.light,
      systemNavigationBarContrastEnforced: false,
    ));
  }
  Ox.setDarkMode(true);
  final controller = CoreController(backend);
  try {
    await controller.init().timeout(const Duration(seconds: 6));
  } catch (_) {}
  Ox.applyAccentTheme(controller.settings.accentTheme);
  final updates = UpdateService(controller);
  try {
    await updates.init().timeout(const Duration(seconds: 6));
  } catch (_) {}
  final maintenance = MaintenanceController(controller);
  try {
    maintenance.init();
  } catch (_) {}
  runApp(OryvexApp(controller: controller, updates: updates, maintenance: maintenance));
}

class OryvexApp extends StatefulWidget {
  const OryvexApp({super.key, required this.controller, required this.updates, this.maintenance});

  final CoreController controller;
  final UpdateService updates;
  final MaintenanceController? maintenance;

  @override
  State<OryvexApp> createState() => _OryvexAppState();
}

class _OryvexAppState extends State<OryvexApp> with WindowListener, WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  final SystemTray _systemTray = SystemTray();
  bool _trayReady = false;
  bool _trayPopupOpen = false;
  bool _closeDialogOpen = false;
  bool _offlineDialogOpen = false;
  Timer? _trayRebuildDebounce;
  String _lastTraySig = '';
  String _lastAccentTheme = '';

  @override
  void initState() {
    super.initState();
    _lastAccentTheme = widget.controller.settings.accentTheme;
    Ox.applyAccentTheme(_lastAccentTheme);
    WidgetsBinding.instance.addObserver(this);
    widget.controller.addListener(_onControllerNotification);
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_checkInternetAndShowDialog()));
    if (Platform.isWindows) {
      windowManager.addListener(this);
      unawaited(_initTray());
    }
  }

  @override
  void didUpdateWidget(covariant OryvexApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerNotification);
      widget.controller.addListener(_onControllerNotification);
    }
  }


  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (Platform.isAndroid) {
        unawaited(widget.controller.syncWithBackend());
      }
      unawaited(widget.maintenance?.checkNow(force: false));
      if (widget.controller.settings.checkUpdates) {
        final last = widget.updates.checkedAt;
        if (last == null || DateTime.now().difference(last) >= UpdateService.interval) {
          unawaited(widget.updates.check(force: false));
        }
      }
    }
  }

  void _rebuildAllElements() {
    void visit(Element el) {
      el.markNeedsBuild();
      el.visitChildren(visit);
    }
    WidgetsBinding.instance.rootElement?.visitChildren(visit);
  }

  void _onControllerNotification() {
    final nextAccent = widget.controller.settings.accentTheme;
    if (nextAccent != _lastAccentTheme) {
      _lastAccentTheme = nextAccent;
      Ox.applyAccentTheme(nextAccent);
      if (mounted) {
        setState(() {});
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _rebuildAllElements();
        });
      }
    }
    if (Platform.isWindows && _trayReady) {
      _scheduleTrayMenuRefresh();
    }
  }

  void _scheduleTrayMenuRefresh() {
    final c = widget.controller;
    final u = widget.updates;
    final sig = '${c.state.name}|${c.settings.protocol}|${c.activeProtocol}|${c.settings.systemProxy}|'
        '${c.settings.xraySelectedId}|${c.settings.xrayProfiles.length}|'
        '${c.connectedCity}|${c.connectedCountryLabel}|${u.shouldNotify ? u.latest?.version : ''}';
    if (sig == _lastTraySig) return;
    _trayRebuildDebounce?.cancel();
    _trayRebuildDebounce = Timer(const Duration(milliseconds: 280), () {
      if (!mounted || !_trayReady) return;
      _lastTraySig = sig;
      unawaited(_rebuildTrayMenu());
    });
  }

  Future<void> _checkInternetAndShowDialog() async {
    if (!mounted || _offlineDialogOpen) return;
    final online = await hasInternetAccess();
    if (!mounted || online || _offlineDialogOpen) return;
    final context = _navigatorKey.currentContext;
    if (context == null || !context.mounted) return;

    _offlineDialogOpen = true;
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Internet connection unavailable',
      barrierColor: Colors.black.withValues(alpha: 0.58),
      transitionDuration: const Duration(milliseconds: 240),
      pageBuilder: (context, animation, secondaryAnimation) => const _OfflineDialog(
        onRetry: hasInternetAccess,
      ),
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(scale: Tween<double>(begin: 0.94, end: 1).animate(curved), child: child),
        );
      },
    );
    _offlineDialogOpen = false;
  }

  Future<void> _initTray() async {
    try {
      final exe = File(Platform.resolvedExecutable).parent.path;
      final icon = '$exe\\data\\flutter_assets\\packages\\oryvex_shared\\assets\\app_icon.ico';
      await _systemTray.initSystemTray(iconPath: icon, toolTip: 'OryvexVPN');
      widget.updates.addListener(_scheduleTrayMenuRefresh);
      _trayReady = true;
      await _rebuildTrayMenu();
      _systemTray.registerSystemTrayEventHandler((eventName) {
        if (eventName == kSystemTrayEventClick) unawaited(_showWindow());
        if (eventName == kSystemTrayEventRightClick) {
          unawaited(_openCustomOrNativeTrayMenu());
        }
      });
    } catch (_) {
      _trayReady = false;
      if (!await windowManager.isVisible()) unawaited(_showWindow());
    }
  }

  Future<void> _openCustomOrNativeTrayMenu() async {
    if (!Platform.isWindows) {
      await _rebuildTrayMenu();
      await _systemTray.popUpContextMenu();
      return;
    }
    if (_trayPopupOpen) {
      closeCustomWindowsTrayPopup();
      return;
    }
    _trayPopupOpen = true;
    final c = widget.controller;
    final s = c.settings;
    final u = widget.updates;
    final connected = c.state == CoreState.connected;
    final busy = c.state == CoreState.starting || c.state == CoreState.stopping;
    final stateStr = connected ? 'connected' : (busy ? 'busy' : 'disconnected');
    final routeName = Choices.protocols[c.activeProtocol ?? s.protocol] ?? 'Auto';
    final locParts = <String>[
      if ((c.connectedCity ?? '').trim().isNotEmpty) c.connectedCity!.trim(),
      if ((c.connectedCountryLabel ?? '').trim().isNotEmpty) c.connectedCountryLabel!.trim(),
    ];
    final locStr = locParts.join(', ').replaceAll('|', ' ').replaceAll('\n', ' ');
    final updateAvailable = u.shouldNotify && u.latest != null;
    final updateVer = updateAvailable ? 'v${u.latest!.version}' : '';

    final buf = StringBuffer()
      ..writeln('STATUS|$stateStr|$routeName|$locStr|${s.httpPort}|${s.systemProxy ? 1 : 0}|$updateVer|${updateAvailable ? 1 : 0}');
    for (final entry in Choices.protocols.entries) {
      final cleanLabel = entry.value.replaceAll('|', ' ').replaceAll('\n', ' ');
      buf.writeln('ROUTE|${entry.key}|$cleanLabel|${s.protocol == entry.key ? 1 : 0}');
    }
    if (s.xrayProfiles.isNotEmpty) {
      buf.writeln('XRAY|${XrayEngine.autoProfileId}|Auto (Fastest)|${s.xraySelectedId == XrayEngine.autoProfileId ? 1 : 0}');
      for (final p in s.xrayProfiles.take(30)) {
        final name = p.name.replaceAll('|', ' ').replaceAll('\n', ' ');
        final shortName = name.length > 34 ? '${name.substring(0, 34)}…' : name;
        buf.writeln('XRAY|${p.id}|$shortName|${s.xraySelectedId == p.id ? 1 : 0}');
      }
    }

    String? action;
    try {
      action = await showCustomWindowsTrayPopup(buf.toString());
    } finally {
      _trayPopupOpen = false;
    }
    if (!mounted) return;
    if (action == null) {
      await _rebuildTrayMenu();
      await _systemTray.popUpContextMenu();
      return;
    }
    if (action.isEmpty) return;

    if (action == 'toggle') {
      unawaited(c.toggle());
    } else if (action == 'sysproxy') {
      unawaited(c.updateSettings((st) => st.systemProxy = !st.systemProxy));
    } else if (action.startsWith('route:')) {
      final key = action.substring(6);
      unawaited(c.updateSettings((st) => st.protocol = key));
    } else if (action.startsWith('xray:')) {
      final id = action.substring(5);
      unawaited(c.updateSettings((st) {
        st.protocol = 'xray';
        st.xraySelectedId = id;
      }));
    } else if (action == 'copy_proxy') {
      final proxyAddr = 'http://127.0.0.1:${s.httpPort}';
      unawaited(Clipboard.setData(ClipboardData(text: proxyAddr)));
      unawaited(c.backend.showNotification(
        id: 4102,
        title: 'Proxy Address Copied',
        body: proxyAddr,
      ));
    } else if (action == 'updates') {
      if (updateAvailable) {
        unawaited(_showWindow());
        u.requestDownloadModal();
      } else {
        unawaited(u.check());
      }
    } else if (action == 'show') {
      unawaited(_showWindow());
    } else if (action == 'quit') {
      unawaited(_quitFromTray());
    }
  }

  Future<void> _rebuildTrayMenu() async {
    if (!_trayReady) return;
    try {
      final c = widget.controller;
      final s = c.settings;
      final u = widget.updates;
      final connected = c.state == CoreState.connected;
      final busy = c.state == CoreState.starting || c.state == CoreState.stopping;
      final routeName = Choices.protocols[c.activeProtocol ?? s.protocol] ?? 'Auto';
      final locParts = <String>[
        if ((c.connectedCity ?? '').trim().isNotEmpty) c.connectedCity!.trim(),
        if ((c.connectedCountryLabel ?? '').trim().isNotEmpty) c.connectedCountryLabel!.trim(),
      ];
      final locStr = locParts.isNotEmpty ? ' · ${locParts.join(', ')}' : '';
      final statusLabel = connected
          ? '● Connected · $routeName$locStr'
          : (busy ? '◌ Connecting · $routeName…' : '○ Disconnected · $routeName');

      await _systemTray.setToolTip(
        connected
            ? 'OryvexVPN — Connected ($routeName$locStr) · 127.0.0.1:${s.httpPort}'
            : 'OryvexVPN — Disconnected',
      );

      final routeItems = <MenuItemBase>[
        for (final entry in Choices.protocols.entries)
          MenuItemLabel(
            label: '${s.protocol == entry.key ? '✓ ' : '   '}${entry.value}',
            onClicked: (_) {
              unawaited(c.updateSettings((st) => st.protocol = entry.key));
            },
          ),
      ];

      final xrayItems = <MenuItemBase>[
        MenuItemLabel(
          label: '${s.xraySelectedId == XrayEngine.autoProfileId ? '✓ ' : '   '}Auto (Fastest)',
          onClicked: (_) {
            unawaited(c.updateSettings((st) {
              st.protocol = 'xray';
              st.xraySelectedId = XrayEngine.autoProfileId;
            }));
          },
        ),
        if (s.xrayProfiles.isNotEmpty) MenuSeparator(),
        for (final p in s.xrayProfiles.take(15))
          MenuItemLabel(
            label:
                '${s.xraySelectedId == p.id ? '✓ ' : '   '}${p.name.length > 34 ? '${p.name.substring(0, 34)}…' : p.name}',
            onClicked: (_) {
              unawaited(c.updateSettings((st) {
                st.protocol = 'xray';
                st.xraySelectedId = p.id;
              }));
            },
          ),
      ];

      final updateAvailable = u.shouldNotify && u.latest != null;
      final proxyAddr = 'http://127.0.0.1:${s.httpPort}';

      final menu = Menu();
      await menu.buildFrom(<MenuItemBase>[
        MenuItemLabel(label: statusLabel, enabled: false),
        MenuItemLabel(
          label: connected || busy ? 'Disconnect' : 'Connect',
          onClicked: (_) => unawaited(c.toggle()),
        ),
        MenuSeparator(),
        MenuItemLabel(
          label: s.systemProxy ? '✓  System Proxy: ON' : '    System Proxy: OFF',
          onClicked: (_) => unawaited(c.updateSettings((st) => st.systemProxy = !st.systemProxy)),
        ),
        SubMenu(label: 'Route Mode · $routeName', children: routeItems),
        if (s.xrayProfiles.isNotEmpty)
          SubMenu(label: 'Xray Configs (${s.xrayProfiles.length})', children: xrayItems),
        MenuSeparator(),
        MenuItemLabel(
          label: 'Copy Proxy (127.0.0.1:${s.httpPort})',
          onClicked: (_) {
            unawaited(Clipboard.setData(ClipboardData(text: proxyAddr)));
            unawaited(c.backend.showNotification(
              id: 4102,
              title: 'Proxy Address Copied',
              body: proxyAddr,
            ));
          },
        ),
        MenuItemLabel(
          label: updateAvailable ? 'Update Available (v${u.latest!.version})' : 'Check for Updates',
          onClicked: (_) {
            if (updateAvailable) {
              unawaited(_showWindow());
              u.requestDownloadModal();
            } else {
              unawaited(u.check());
            }
          },
        ),
        MenuSeparator(),
        MenuItemLabel(label: 'Show OryvexVPN', onClicked: (_) => unawaited(_showWindow())),
        MenuItemLabel(label: 'Quit OryvexVPN', onClicked: (_) => unawaited(_quitFromTray())),
      ]);
      await _systemTray.setContextMenu(menu);
    } catch (_) {}
  }

  Future<void> _quitFromTray() async {
    // Hide the window immediately so the user never sees a frozen frame during shutdown.
    if (Platform.isWindows) {
      closeCustomWindowsTrayPopup();
      unawaited(windowManager.hide().catchError((_) {}));
    }
    try {
      await widget.controller.shutdown().timeout(const Duration(seconds: 8));
    } catch (_) {}
    try {
      await _systemTray.destroy().timeout(const Duration(seconds: 1));
    } catch (_) {}
    try {
      await windowManager.setPreventClose(false);
      await windowManager.destroy();
    } catch (_) {}
    exit(0);
  }

  Future<void> _showWindow() async {
    await windowManager.show();
    await windowManager.restore();
    await windowManager.focus();
  }

  @override
  void onWindowClose() => unawaited(_askCloseChoice());

  Future<void> _askCloseChoice() async {
    if (_closeDialogOpen) return;
    final context = _navigatorKey.currentContext;
    if (context == null || !mounted) {
      await _quitFromTray();
      return;
    }
    final remembered = widget.controller.settings.closeAction;
    if (remembered == 'quit' || (remembered == 'tray' && _trayReady)) {
      await _applyCloseChoice(remembered);
      return;
    }
    _closeDialogOpen = true;
    final choice = await showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close options',
      barrierColor: Colors.black.withValues(alpha: 0.55),
      transitionDuration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 240),
      pageBuilder: (context, animation, secondaryAnimation) => _CloseChoiceDialog(trayReady: _trayReady),
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(begin: const Offset(0, 0.03), end: Offset.zero).animate(curved),
            child: ScaleTransition(scale: Tween<double>(begin: 0.95, end: 1).animate(curved), child: child),
          ),
        );
      },
    );
    _closeDialogOpen = false;
    if (choice != null) await _applyCloseChoice(choice);
  }

  Future<void> _applyCloseChoice(String choice) async {
    if (choice == 'tray' && _trayReady) {
      await windowManager.hide();
    } else if (choice == 'quit') {
      await _quitFromTray();
    }
  }

  @override
  void dispose() {
    _trayRebuildDebounce?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.removeListener(_onControllerNotification);
    if (Platform.isWindows) {
      widget.updates.removeListener(_scheduleTrayMenuRefresh);
      windowManager.removeListener(this);
    }
    widget.updates.dispose();
    widget.controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const dark = true;
    if (Platform.isAndroid) {
      SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.light,
        systemNavigationBarContrastEnforced: false,
      ));
    }
    final selectedTheme = buildOxTheme(dark: dark);
    return MaterialApp(
      scrollBehavior: const _OxScrollBehavior(),
      title: kAppName,
      navigatorKey: _navigatorKey,
      debugShowCheckedModeBanner: false,
      theme: selectedTheme,
      darkTheme: selectedTheme,
      themeMode: ThemeMode.dark,
      home: Platform.isWindows
          ? DragToResizeArea(
              child: Shell(
                controller: widget.controller,
                updates: widget.updates,
                maintenance: widget.maintenance,
                onBeforeExit: _quitFromTray,
                onCloseRequest: _askCloseChoice,
              ),
            )
          : Shell(
              controller: widget.controller,
              updates: widget.updates,
              maintenance: widget.maintenance,
            ),
    );
  }
}

class _OfflineDialog extends StatefulWidget {
  const _OfflineDialog({required this.onRetry});

  final Future<bool> Function() onRetry;

  @override
  State<_OfflineDialog> createState() => _OfflineDialogState();
}

class _OfflineDialogState extends State<_OfflineDialog> {
  bool _checking = false;
  String? _status;

  Future<void> _retry() async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _status = null;
    });
    final online = await widget.onRetry();
    if (!mounted) return;
    setState(() {
      _checking = false;
      _status = online ? null : 'Still offline. Check your connection and try again.';
    });
    if (online) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(maxWidth: 410),
          margin: const EdgeInsets.all(24),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Ox.card,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: Ox.hairlineSoft),
            boxShadow: const <BoxShadow>[],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(color: Ox.danger.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(15)),
                child: const Icon(Icons.wifi_off_rounded, color: Ox.danger, size: 25),
              ),
              const SizedBox(height: 18),
              Text('No internet connection', style: Ox.headline(22)),
              const SizedBox(height: 8),
              Text(
                'OryvexVPN can’t reach the internet. Check your network connection, then try again.',
                style: Ox.body(14, color: Ox.secondary),
              ),
              if (_status != null) ...[
                const SizedBox(height: 12),
                Text(_status!, style: Ox.body(13, color: Ox.warn)),
              ],
              const SizedBox(height: 22),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _checking ? null : () => Navigator.of(context).pop(),
                    child: Text('Continue offline', style: Ox.body(14, color: Ox.secondary, weight: FontWeight.w600)),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: _checking ? null : _retry,
                    icon: _checking
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(_checking ? 'Checking…' : 'Try again'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CloseChoiceDialog extends StatelessWidget {
  const _CloseChoiceDialog({required this.trayReady});
  final bool trayReady;

  @override
  Widget build(BuildContext context) {
    final options = <Widget>[
      if (trayReady)
        const _CloseOption(icon: Icons.dock_rounded, title: 'Keep running in the system tray', subtitle: 'Hide this window and leave OryvexVPN running', value: 'tray'),
      const _CloseOption(icon: Icons.power_settings_new_rounded, title: 'Quit OryvexVPN', subtitle: 'Disconnect your VPN and close the app', value: 'quit'),
      const _CloseOption(icon: Icons.arrow_back_rounded, title: 'Cancel', subtitle: 'Return to OryvexVPN', value: 'cancel'),
    ];
    return Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(maxWidth: 390),
          margin: const EdgeInsets.all(24),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Ox.card,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: Ox.hairlineSoft),
            boxShadow: const <BoxShadow>[],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Close OryvexVPN?', style: Ox.headline(22)),
              const SizedBox(height: 7),
              Text('Choose what happens to your VPN connection.', style: Ox.body(14, color: Ox.secondary)),
              const SizedBox(height: 18),
              ...options.map((option) => Padding(padding: const EdgeInsets.only(top: 8), child: option)),
            ],
          ),
        ),
      ),
    );
  }
}

class _CloseOption extends StatelessWidget {
  const _CloseOption({required this.icon, required this.title, required this.subtitle, required this.value});
  final IconData icon;
  final String title, subtitle, value;

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => Navigator.of(context).pop(value == 'cancel' ? null : value),
        child: Container(
          padding: EdgeInsets.all(13),
          decoration: BoxDecoration(color: Ox.nav, borderRadius: BorderRadius.circular(14), border: Border.all(color: Ox.hairlineSoft)),
          child: Row(
            children: [
              Icon(icon, color: Ox.blue, size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Ox.body(14, weight: FontWeight.w600)),
                    const SizedBox(height: 3),
                    Text(subtitle, style: Ox.body(12, color: Ox.secondary)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: Ox.secondary, size: 19),
            ],
          ),
        ),
      );
}

class _Dest {
  const _Dest(this.icon, this.selectedIcon, this.label);

  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

const _destinations = <_Dest>[
  _Dest(Icons.shield_outlined, Icons.shield_rounded, 'Connect'),
  _Dest(Icons.cell_tower_outlined, Icons.cell_tower_rounded, 'Remote Share'),
  _Dest(Icons.build_outlined, Icons.build_rounded, 'Tools'),
  _Dest(Icons.receipt_long_outlined, Icons.receipt_long_rounded, 'Activity'),
  _Dest(Icons.tune_outlined, Icons.tune_rounded, 'Settings'),
  _Dest(Icons.article_outlined, Icons.article_rounded, 'Changelog'),
];

/// How the three pages are reached at the current size.
enum _NavStyle { rail, top, bottom }

/// The frame around the three pages: navigation, the Windows caption, the update notice, and a
/// shared-axis transition between pages that keeps each page's state.
class Shell extends StatefulWidget {
  const Shell({super.key, required this.controller, required this.updates, this.maintenance, this.onBeforeExit, this.onCloseRequest});

  final CoreController controller;
  final UpdateService updates;
  final MaintenanceController? maintenance;
  final Future<void> Function()? onBeforeExit;
  final VoidCallback? onCloseRequest;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = 0;
  String? _dismissedUpdateVersion;
  String? _shownUpdateModalVersion;
  bool _updateModalOpen = false;
  bool _downloadModalOpen = false;
  int _handledDownloadModalSeq = 0;
  int _handledUpdateModalSeq = 0;
  int _seenExitFailModal = 0;
  bool _exitFailModalOpen = false;
  int _seenPortConflictModal = 0;
  bool _portConflictModalOpen = false;
  late final RemoteShareController _remoteShare;
  late final CloudflareIpScannerController _cfScanner;
  String? _pendingToolId;

  @override
  void initState() {
    super.initState();
    _remoteShare = RemoteShareController(widget.controller);
    _cfScanner = CloudflareIpScannerController();
    unawaited(_remoteShare.init());
    unawaited(_cfScanner.init());
    _seenExitFailModal = widget.controller.exitNodeFailModalVersion;
    _seenPortConflictModal = widget.controller.portConflictModalVersion;
    widget.controller.addListener(_onControllerChanged);
    widget.updates.addListener(_onUpdatesChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onUpdatesChanged());
  }

  @override
  void didUpdateWidget(Shell old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_onControllerChanged);
      _seenExitFailModal = widget.controller.exitNodeFailModalVersion;
    _seenPortConflictModal = widget.controller.portConflictModalVersion;
      widget.controller.addListener(_onControllerChanged);
    }
    if (old.updates != widget.updates) {
      old.updates.removeListener(_onUpdatesChanged);
      widget.updates.addListener(_onUpdatesChanged);
      WidgetsBinding.instance.addPostFrameCallback((_) => _onUpdatesChanged());
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    widget.updates.removeListener(_onUpdatesChanged);
    _remoteShare.dispose();
    _cfScanner.dispose();
    super.dispose();
  }

  void _openUpdateDownloader() {
    if (!mounted || _downloadModalOpen) return;
    _downloadModalOpen = true;
    unawaited(_showUpdateDownloadModal(
      context,
      widget.updates,
      onBeforeExit: widget.onBeforeExit,
    ).whenComplete(() {
      _downloadModalOpen = false;
    }));
  }

  void _onUpdatesChanged() {
    if (!mounted) return;
    final updates = widget.updates;
    if (updates.downloadModalRequestSeq != _handledDownloadModalSeq) {
      _handledDownloadModalSeq = updates.downloadModalRequestSeq;
      WidgetsBinding.instance.addPostFrameCallback((_) => _openUpdateDownloader());
      return;
    }
    final explicitModalReq = updates.updateModalRequestSeq != _handledUpdateModalSeq;
    if (explicitModalReq) {
      _handledUpdateModalSeq = updates.updateModalRequestSeq;
      _shownUpdateModalVersion = null;
    }
    if (widget.maintenance?.enabled == true) return;
    final latest = updates.latest;
    if ((!updates.shouldNotify && !explicitModalReq) || !updates.updateAvailable || latest == null) return;
    if (_shownUpdateModalVersion == latest.version || _updateModalOpen || _downloadModalOpen) return;
    _shownUpdateModalVersion = latest.version;
    _updateModalOpen = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.maintenance?.enabled == true) {
        _updateModalOpen = false;
        return;
      }
      unawaited(_showUpdateAvailableModal(
        context,
        latest,
        bestAsset: updates.bestAsset,
        assetSizeLabel: updates.formattedAssetSize,
        fromMirror: updates.resolvedFromMirror,
        onStartUpdate: _openUpdateDownloader,
        onSkip: () => unawaited(updates.skipLatest()),
        onOpenRelease: () => unawaited(updates.openReleasePage()),
        onOpenChecksums: latest.checksumUrl != null ? () => unawaited(updates.openChecksumPage()) : null,
      ).whenComplete(() {
        _updateModalOpen = false;
      }));
    });
  }

  void _onControllerChanged() {
    final c = widget.controller;
    if (c.exitNodeFailModalVersion > _seenExitFailModal && !_exitFailModalOpen) {
      _seenExitFailModal = c.exitNodeFailModalVersion;
      _exitFailModalOpen = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          _exitFailModalOpen = false;
          return;
        }
        unawaited(_showExitNodeFailureModal(context, c).whenComplete(() {
          _exitFailModalOpen = false;
        }));
      });
    }
    if (c.portConflictModalVersion > _seenPortConflictModal && !_portConflictModalOpen) {
      _seenPortConflictModal = c.portConflictModalVersion;
      final conflictPort = c.portConflictPort;
      if (conflictPort != null) {
        final conflictAddress = c.portConflictAddress ?? '127.0.0.1:$conflictPort';
        final conflictError = c.portConflictRawError ?? c.lastError ?? '';
        _portConflictModalOpen = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) {
            _portConflictModalOpen = false;
            return;
          }
          unawaited(showPortConflictModal(
            context,
            controller: c,
            port: conflictPort,
            address: conflictAddress,
            rawError: conflictError,
          ).whenComplete(() {
            _portConflictModalOpen = false;
          }));
        });
      }
    }
  }

  void _go(int i) {
    if (i == _tab) return;
    setState(() => _tab = i);
  }

  Widget _updateBanner(String version, {required bool rail, required double topInset}) {
    final side = rail ? 24.0 : 12.0;
    return Padding(
      padding: EdgeInsets.fromLTRB(side, 10 + topInset, side, 0),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: HomePage.maxContent),
          child: _UpdateAvailableBanner(
            updates: widget.updates,
            version: version,
            onOpenDownloader: _openUpdateDownloader,
            onViewNotes: () => widget.updates.requestUpdateModal(),
            onDismiss: () => setState(() => _dismissedUpdateVersion = version),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final updates = widget.updates;
    final maintenance = widget.maintenance;

    return ListenableBuilder(
      listenable: maintenance == null ? Listenable.merge(<Listenable>[c, updates]) : Listenable.merge(<Listenable>[c, updates, maintenance]),
      builder: (context, _) {
        if (maintenance != null && maintenance.enabled) {
          return Scaffold(
            backgroundColor: Ox.canvas,
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (Platform.isWindows) _TitleBar(title: 'Maintenance', onClose: widget.onCloseRequest),
                Expanded(
                  child: MaintenanceScreen(
                    state: maintenance.state,
                    checking: maintenance.checking,
                    onCheckAgain: () => unawaited(maintenance.checkNow(force: true)),
                  ),
                ),
              ],
            ),
          );
        }
        final latest = updates.latest;
        final String? updateVersion =
            updates.shouldNotify && latest != null && _dismissedUpdateVersion != latest.version
                ? latest.version
                : null;

        Ox.applyAccentTheme(c.settings.accentTheme);
        Ox.reducedMotionOverride = c.settings.reduceAnimations;
        final mq = MediaQuery.of(context);
        final width = mq.size.width;
        final style = width >= 900
            ? _NavStyle.rail
            : (c.backend.isAndroid && width < 760 ? _NavStyle.bottom : _NavStyle.top);
        final hasTopBar = style == _NavStyle.top || (style == _NavStyle.rail && Platform.isWindows);

        final pages = <Widget>[
          HomePage(controller: c, onOpenActivity: () => _go(3), showHeader: style == _NavStyle.bottom, showPingCard: style != _NavStyle.rail),
          RemoteSharePage(
            controller: _remoteShare,
            onOpenScanner: () {
              setState(() {
                _pendingToolId = ToolsRegistry.cloudflareScannerId;
                _tab = 2;
              });
            },
          ),
          ToolsPage(
            scannerController: _cfScanner,
            initialToolId: _pendingToolId,
            onUseCleanIpInRemoteShare: (ip, port) {
              setState(() => _tab = 1);
              unawaited(_remoteShare.connectGuestWithCleanIp(ip, port: port));
            },
          ),
          LogsPage(controller: c),
          SettingsPage(controller: c, updates: updates, remoteShare: _remoteShare),
          ChangelogPage(controller: c),
        ];

        final Widget? banner = updateVersion == null
            ? null
            : _updateBanner(updateVersion, rail: style == _NavStyle.rail, topInset: hasTopBar ? 0 : mq.padding.top);

        final pageData = mq.copyWith(
          padding: mq.padding.copyWith(
            top: hasTopBar || banner != null ? 0 : mq.padding.top,
            bottom: style == _NavStyle.bottom ? mq.padding.bottom + Ox.tabBarHeight + 30 : mq.padding.bottom,
          ),
        );
        final Widget content = ColoredBox(
          color: Ox.canvas,
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 260),
              reverseDuration: const Duration(milliseconds: 200),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, animation) {
                return SizeTransition(
                  sizeFactor: animation,
                  axisAlignment: -1,
                  child: FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: Tween<Offset>(begin: const Offset(0, -0.10), end: Offset.zero).animate(animation),
                      child: ScaleTransition(
                        scale: Tween<double>(begin: 0.97, end: 1.0).animate(animation),
                        child: child,
                      ),
                    ),
                  ),
                );
              },
              child: banner == null
                  ? const SizedBox.shrink(key: ValueKey<String>('update-banner-hidden'))
                  : KeyedSubtree(
                      key: ValueKey<String>('update-banner-$updateVersion'),
                      child: banner,
                    ),
            ),
            Expanded(
              child: MediaQuery(data: pageData, child: PageSwitcher(index: _tab, children: pages)),
            ),
          ],
        ),
        );

        final Widget body = switch (style) {
          _NavStyle.rail => Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _SideNav(controller: c, index: _tab, onSelect: _go),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (Platform.isWindows) _TitleBar(title: _destinations[_tab].label, onClose: widget.onCloseRequest),
                      Expanded(child: content),
                    ],
                  ),
                ),
              ],
            ),
          _NavStyle.top => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _TopBar(controller: c, index: _tab, onSelect: _go, topInset: mq.padding.top, width: width, onClose: widget.onCloseRequest),
                Expanded(child: content),
              ],
            ),
          _NavStyle.bottom => Stack(
              children: [
                Positioned.fill(child: content),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: _TabBar(index: _tab, onSelect: _go, bottomInset: mq.padding.bottom),
                ),
              ],
            ),
        };

        return CallbackShortcuts(
          bindings: <ShortcutActivator, VoidCallback>{
            const SingleActivator(LogicalKeyboardKey.digit1, control: true): () => _go(0),
            const SingleActivator(LogicalKeyboardKey.digit2, control: true): () => _go(1),
            const SingleActivator(LogicalKeyboardKey.digit3, control: true): () => _go(2),
            const SingleActivator(LogicalKeyboardKey.digit4, control: true): () => _go(3),
            const SingleActivator(LogicalKeyboardKey.digit5, control: true): () => _go(4),
            const SingleActivator(LogicalKeyboardKey.digit6, control: true): () => _go(5),
            const SingleActivator(LogicalKeyboardKey.keyK, control: true, shift: true): () {
              if (c.canToggle) unawaited(c.toggle());
            },
            const SingleActivator(LogicalKeyboardKey.keyD, control: true): () {
              unawaited(showNetworkDoctorModal(context, c));
            },
            const SingleActivator(LogicalKeyboardKey.keyL, control: true): () {
              unawaited(showLanShareModal(context, c));
            },
          },
          child: Focus(
            autofocus: true,
            child: Scaffold(
              backgroundColor: Ox.canvas,
              body: TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: 1),
                duration: const Duration(milliseconds: 520),
                curve: Ox.easeOut,
                builder: (context, v, child) {
                  if (v >= 1) return child!;
                  return Opacity(
                    opacity: v,
                    child: Transform.scale(scale: 0.985 + 0.015 * v, child: child),
                  );
                },
                child: Stack(
                  children: [
                    body,
                    if (!c.settings.onboardingDone || c.settings.onboardingVersion < CoreSettings.kCurrentOnboardingVersion)
                      Positioned.fill(
                        child: OnboardingWizard(
                          controller: c,
                          onComplete: () => setState(() {}),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The desktop sidebar: brand, the three pages, and a live connection card with its own
/// Connect / Disconnect button, so the tunnel can be controlled from any page.
class _SideNav extends StatelessWidget {
  const _SideNav({required this.controller, required this.index, required this.onSelect});

  final CoreController controller;
  final int index;
  final ValueChanged<int> onSelect;

  static const width = 252.0;

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    Widget brand = Container(
      height: pad.top + Ox.navHeight + 6,
      padding: EdgeInsets.only(top: pad.top, left: 18, right: 16),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: Ox.hairlineSoft, width: 0.8)),
      ),
      alignment: Alignment.centerLeft,
      child: Row(
        children: [
          const OxMark(size: 28),
          const SizedBox(width: 10),
          const Flexible(child: OxWordmark(size: 18.5)),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: Ox.blue.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: Ox.blue.withValues(alpha: 0.36)),
            ),
            child: Text(
              'v$kAppVersion',
              style: Ox.code(9, weight: FontWeight.w700, color: Ox.link).copyWith(letterSpacing: 0.6),
            ),
          ),
        ],
      ),
    );
    if (Platform.isWindows) brand = DragToMoveArea(child: brand);
    final desktop = !controller.backend.isAndroid;
    return Container(
      width: width,
      decoration: BoxDecoration(
        color: Ox.nav,
        border: Border(right: BorderSide(color: Ox.hairlineSoft, width: 1.0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          brand,
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 16, 8),
            child: Text(
              'WORKSPACE',
              style: Ox.code(10, weight: FontWeight.w700, color: Ox.tertiary).copyWith(letterSpacing: 1.1),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < _destinations.length; i++)
                    _SideNavItem(
                      dest: _destinations[i],
                      selected: i == index,
                      shortcut: desktop ? 'Ctrl ${i + 1}' : null,
                      onTap: () => onSelect(i),
                    ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: ListenableBuilder(
              listenable: controller,
              builder: (context, _) => PingCard(controller: controller, compact: true),
            ),
          ),
          ListenableBuilder(
            listenable: controller,
            builder: (context, _) => _SideStatus(controller: controller),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(18, 12, 18, 16 + pad.bottom),
            child: Row(
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(color: Ox.blue, shape: BoxShape.circle),
                ),
                const SizedBox(width: 8),
                Text('OryvexVPN', style: Ox.body(12, weight: FontWeight.w600, color: Ox.secondary)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SideNavItem extends StatelessWidget {
  const _SideNavItem({required this.dest, required this.selected, required this.onTap, this.shortcut});

  final _Dest dest;
  final bool selected;
  final VoidCallback onTap;
  final String? shortcut;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
      child: Pressable(
        onTap: onTap,
        scale: 0.98,
        semanticLabel: dest.label,
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: Ox.medium,
          curve: Ox.easeOut,
          height: 44,
          padding: const EdgeInsets.only(left: 8, right: 10),
          decoration: BoxDecoration(
            color: selected ? Ox.blue.withValues(alpha: 0.13) : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? Ox.blue.withValues(alpha: 0.36) : Colors.transparent,
              width: 1.0,
            ),
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: Ox.medium,
                curve: Ox.easeOut,
                width: 3,
                height: selected ? 20 : 0,
                decoration: BoxDecoration(
                  color: Ox.blue,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              const SizedBox(width: 9),
              Icon(
                selected ? dest.selectedIcon : dest.icon,
                size: 19,
                color: selected ? Ox.link : Ox.secondary,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  dest.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Ox.body(
                    14.5,
                    weight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected ? Ox.text : Ox.secondary,
                  ),
                ),
              ),
              if (shortcut != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: selected
                        ? Ox.blue.withValues(alpha: 0.16)
                        : Ox.field,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: selected
                          ? Ox.blue.withValues(alpha: 0.34)
                          : Ox.hairline,
                    ),
                  ),
                  child: Text(
                    shortcut!,
                    style: Ox.code(
                      10,
                      weight: FontWeight.w600,
                      color: selected ? Ox.link : Ox.tertiary,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The sidebar's connection card: live state, route/location telemetry, and quick toggle.
class _SideStatus extends StatelessWidget {
  const _SideStatus({required this.controller});

  final CoreController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final stopped = c.state == CoreState.stopped;
    final connected = c.state == CoreState.connected;
    final label = switch (c.state) {
      CoreState.stopped => 'Connect',
      CoreState.connected => 'Disconnect',
      CoreState.stopping => 'Disconnecting',
      _ => 'Cancel',
    };
    final ping = c.pingMs;
    final pingColor = ping == null
        ? Ox.tertiary
        : (ping <= 1000 ? Ox.ok : (ping <= 2000 ? Ox.warn : Ox.danger));

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Ox.tile,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: connected ? Ox.ok.withValues(alpha: 0.32) : Ox.hairline,
          width: 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              StatusPill(state: c.state, vpnUp: c.vpnUp, dense: true),
              const Spacer(),
              if (connected && ping != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: pingColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: pingColor.withValues(alpha: 0.35)),
                  ),
                  child: Text(
                    '$ping ms',
                    style: Ox.code(10, weight: FontWeight.w700, color: pingColor),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            c.routeLabel,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Ox.body(12.5, weight: FontWeight.w500, color: Ox.secondary),
          ),
          if (connected && c.connectedCountryLabel != null) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                if ((c.connectedCountryCode ?? '').isNotEmpty)
                  CountryFlag(code: c.connectedCountryCode!, size: 14)
                else
                  const Icon(Icons.public_rounded, size: 13, color: Ox.ok),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    (c.connectedCity ?? '').isNotEmpty
                        ? '${c.connectedCity}, ${c.connectedCountryLabel!}'
                        : c.connectedCountryLabel!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Ox.body(11.5, weight: FontWeight.w600, color: Ox.text),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Pressable(
            onTap: c.canToggle ? () => unawaited(handleConnectTap(context, c)) : null,
            semanticLabel: label,
            borderRadius: BorderRadius.circular(11),
            child: AnimatedContainer(
              duration: Ox.medium,
              curve: Ox.easeInOut,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: stopped
                    ? Ox.blueCta
                    : (connected ? Ox.danger.withValues(alpha: 0.14) : Ox.tileHi),
                borderRadius: BorderRadius.circular(11),
                border: Border.all(
                  color: stopped
                      ? Ox.blueSoft
                      : (connected ? Ox.danger.withValues(alpha: 0.45) : Ox.hairline),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    stopped
                        ? Icons.power_settings_new_rounded
                        : (connected ? Icons.link_off_rounded : Icons.close_rounded),
                    size: 15,
                    color: stopped ? Ox.onAccent : (connected ? Ox.danger : Ox.text),
                  ),
                  const SizedBox(width: 7),
                  Text(
                    label,
                    style: Ox.body(
                      13.5,
                      weight: FontWeight.w600,
                      color: stopped ? Ox.onAccent : (connected ? Ox.danger : Ox.text),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}


/// Custom real-time Update Download modal: starts downloading automatically on open,
/// displays live percentage + download speed, shows "Downloaded" on completion, and
/// provides an "Open" (Windows/desktop) or "Install" (Android) button.
Future<void> _showUpdateDownloadModal(
  BuildContext context,
  UpdateService updates, {
  Future<void> Function()? onBeforeExit,
}) {
  unawaited(updates.startDownload());
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierLabel: 'Downloading update',
    barrierColor: Colors.black.withValues(alpha: 0.76),
    transitionDuration: const Duration(milliseconds: 240),
    transitionBuilder: (_, anim, __, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
    pageBuilder: (dialogCtx, _, __) {
      return Center(
        child: Material(
          color: Colors.transparent,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 460,
              maxHeight: MediaQuery.sizeOf(dialogCtx).height * 0.88,
            ),
            child: ListenableBuilder(
              listenable: updates,
              builder: (_, __) {
                final phase = updates.downloadPhase;
                final isDownloading = phase == UpdateDownloadPhase.downloading;
                final isPaused = phase == UpdateDownloadPhase.paused;
                final isDownloaded = phase == UpdateDownloadPhase.downloaded;
                final isInstalling = phase == UpdateDownloadPhase.installing;
                final isFailed = phase == UpdateDownloadPhase.failed;
                final progress = isDownloaded || isInstalling ? 1.0 : updates.downloadProgress;
                final pct = isDownloaded || isInstalling ? 100 : updates.downloadPercent;
                final ver = updates.latest?.version ?? updates.downloadedVersion ?? '';
                final accentColor = isDownloaded || isInstalling
                    ? Ox.success
                    : (isPaused ? Ox.warn : (isFailed ? Ox.danger : Ox.blue));
                final titleText = isDownloaded
                    ? 'Downloaded'
                    : (isInstalling
                        ? (Platform.isAndroid ? 'Opening Installer...' : 'Launching Installer...')
                        : (isPaused
                            ? 'Download Paused'
                            : (isFailed ? 'Download Failed' : 'Downloading Update')));
                final subtitleText = isDownloaded
                    ? (updates.installNotice ??
                        (Platform.isAndroid
                            ? 'OryvexVPN${ver.isNotEmpty ? ' v$ver' : ''} APK is ready to install.'
                            : 'OryvexVPN${ver.isNotEmpty ? ' v$ver' : ''} installer is ready. Click Open to launch and close OryvexVPN.'))
                    : (isPaused
                        ? 'Paused at ${updates.formattedDownloadSize}. Tap Resume to continue.'
                        : (isFailed
                            ? (updates.downloadError ?? 'Could not download the update package.')
                            : (updates.downloadFileName ?? 'OryvexVPN${ver.isNotEmpty ? ' v$ver' : ''}')));
                final fileLocation = updates.downloadedFilePath ?? updates.targetFilePath;

                return AnimatedContainer(
                  duration: const Duration(milliseconds: 360),
                  curve: Curves.easeOutCubic,
                  margin: const EdgeInsets.symmetric(horizontal: 20),
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: Ox.field,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: accentColor.withValues(alpha: 0.58), width: 1.3),
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 360),
                            curve: Curves.easeOutCubic,
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: accentColor.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(13),
                              border: Border.all(color: accentColor.withValues(alpha: 0.45)),
                            ),
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 300),
                              switchInCurve: Curves.easeOutBack,
                              switchOutCurve: Curves.easeInCubic,
                              transitionBuilder: (child, anim) => FadeTransition(
                                opacity: anim,
                                child: ScaleTransition(
                                  scale: Tween<double>(begin: 0.65, end: 1.0).animate(anim),
                                  child: child,
                                ),
                              ),
                              child: Icon(
                                isDownloaded || isInstalling
                                    ? Icons.check_circle_rounded
                                    : (isPaused
                                        ? Icons.pause_circle_rounded
                                        : (isFailed
                                            ? Icons.error_outline_rounded
                                            : Icons.downloading_rounded)),
                                key: ValueKey<UpdateDownloadPhase>(phase),
                                size: 22,
                                color: accentColor,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 280),
                              switchInCurve: Curves.easeOutCubic,
                              switchOutCurve: Curves.easeInCubic,
                              layoutBuilder: (currentChild, previousChildren) => Stack(
                                alignment: Alignment.centerLeft,
                                children: <Widget>[
                                  ...previousChildren,
                                  if (currentChild != null) currentChild,
                                ],
                              ),
                              transitionBuilder: (child, anim) => FadeTransition(
                                opacity: anim,
                                child: SlideTransition(
                                  position: Tween<Offset>(
                                    begin: const Offset(0, 0.16),
                                    end: Offset.zero,
                                  ).animate(anim),
                                  child: child,
                                ),
                              ),
                              child: Column(
                                key: ValueKey<String>('$phase-$titleText'),
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    titleText,
                                    style: Ox.body(17, weight: FontWeight.w700, color: Ox.text),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    subtitleText,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: Ox.body(12.5, color: Ox.secondary, height: 1.35),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (ver.isNotEmpty)
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 360),
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                              decoration: BoxDecoration(
                                color: accentColor.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: accentColor.withValues(alpha: 0.4)),
                              ),
                              child: Text(
                                updates.resolvedFromMirror ? 'v$ver · Mirror' : 'v$ver',
                                style: Ox.body(12, weight: FontWeight.w600, color: accentColor)
                                    .copyWith(fontFamily: Ox.mono),
                              ),
                            ),
                          if (isDownloading || isPaused) ...[
                            const SizedBox(width: 4),
                            Tooltip(
                              message: 'Minimize to background',
                              child: IconButton(
                                onPressed: () => Navigator.of(dialogCtx).pop(),
                                visualDensity: VisualDensity.compact,
                                constraints: const BoxConstraints.tightFor(width: 30, height: 30),
                                padding: EdgeInsets.zero,
                                icon: Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: Ox.secondary),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 16),
                      if (!isFailed) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Ox.tile,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Ox.hairline),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    pct != null ? '$pct%' : '...',
                                    style: Ox.body(20, weight: FontWeight.w700, color: Ox.text)
                                        .copyWith(fontFamily: Ox.mono),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      updates.formattedDownloadSize,
                                      style: Ox.body(12.5, color: Ox.secondary)
                                          .copyWith(fontFamily: Ox.mono),
                                    ),
                                  ),
                                  AnimatedContainer(
                                    duration: const Duration(milliseconds: 320),
                                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: accentColor.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: accentColor.withValues(alpha: 0.3)),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          isDownloaded || isInstalling
                                              ? Icons.verified_rounded
                                              : (isPaused
                                                  ? Icons.pause_rounded
                                                  : Icons.speed_rounded),
                                          size: 13,
                                          color: accentColor,
                                        ),
                                        const SizedBox(width: 5),
                                        Text(
                                          isDownloaded || isInstalling
                                              ? 'Complete'
                                              : (isPaused
                                                  ? 'Paused'
                                                  : updates.formattedDownloadSpeed),
                                          style: Ox.body(12, weight: FontWeight.w600, color: accentColor)
                                              .copyWith(fontFamily: Ox.mono),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(999),
                                child: progress == null
                                    ? LinearProgressIndicator(
                                        minHeight: 8,
                                        backgroundColor: Ox.darkMode
                                            ? Ox.iconWell
                                            : Ox.hairline,
                                        valueColor: AlwaysStoppedAnimation<Color>(accentColor),
                                      )
                                    : TweenAnimationBuilder<double>(
                                        tween: Tween<double>(end: progress),
                                        duration: const Duration(milliseconds: 240),
                                        curve: Curves.easeOutCubic,
                                        builder: (_, val, __) => LinearProgressIndicator(
                                          value: val,
                                          minHeight: 8,
                                          backgroundColor: Ox.darkMode
                                              ? Ox.iconWell
                                              : Ox.hairline,
                                          valueColor: AlwaysStoppedAnimation<Color>(accentColor),
                                        ),
                                      ),
                              ),
                            ],
                          ),
                        ),
                        if (fileLocation != null && fileLocation.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(
                              color: Ox.field,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Ox.hairline),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.folder_outlined, size: 16, color: accentColor),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        isDownloaded ? 'Saved Location' : 'Save Location',
                                        style: Ox.body(10.5, weight: FontWeight.w600, color: Ox.muted),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        fileLocation,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: Ox.code(11, color: Ox.secondary, height: 1.3),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Tooltip(
                                  message: 'Copy path',
                                  child: Pressable(
                                    onTap: () => unawaited(Clipboard.setData(ClipboardData(text: fileLocation))),
                                    borderRadius: BorderRadius.circular(8),
                                    child: Container(
                                      padding: const EdgeInsets.all(7),
                                      decoration: BoxDecoration(
                                        color: Ox.tileHi,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: Ox.hairline),
                                      ),
                                      child: Icon(Icons.copy_rounded, size: 14, color: Ox.secondary),
                                    ),
                                  ),
                                ),
                                if (!Platform.isAndroid) ...[
                                  const SizedBox(width: 6),
                                  Tooltip(
                                    message: 'Open folder',
                                    child: Pressable(
                                      onTap: () => unawaited(updates.openDownloadedFolder()),
                                      borderRadius: BorderRadius.circular(8),
                                      child: Container(
                                        padding: const EdgeInsets.all(7),
                                        decoration: BoxDecoration(
                                          color: Ox.tileHi,
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(color: Ox.hairline),
                                        ),
                                        child: Icon(Icons.folder_open_rounded, size: 14, color: accentColor),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                      ],
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 280),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (child, anim) => FadeTransition(
                          opacity: anim,
                          child: ScaleTransition(
                            scale: Tween<double>(begin: 0.96, end: 1.0).animate(anim),
                            child: child,
                          ),
                        ),
                        child: isDownloading || isPaused
                            ? Row(
                                key: ValueKey<String>('actions-${isPaused ? 'paused' : 'dl'}'),
                                children: [
                                  Expanded(
                                    child: Pressable(
                                      onTap: () {
                                        updates.cancelDownload();
                                        Navigator.of(dialogCtx).pop();
                                      },
                                      borderRadius: BorderRadius.circular(12),
                                      child: Container(
                                        height: 44,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: Ox.field,
                                          borderRadius: BorderRadius.circular(12),
                                          border: Border.all(color: Ox.hairline, width: 1.1),
                                        ),
                                        child: Text(
                                          'Cancel',
                                          style: Ox.body(14, weight: FontWeight.w600, color: Ox.secondary),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Pressable(
                                      onTap: isPaused
                                          ? () => unawaited(updates.resumeDownload())
                                          : updates.pauseDownload,
                                      borderRadius: BorderRadius.circular(12),
                                      child: Container(
                                        height: 44,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: isPaused ? Ox.blue : Ox.warn.withValues(alpha: 0.16),
                                          borderRadius: BorderRadius.circular(12),
                                          border: isPaused
                                              ? null
                                              : Border.all(color: Ox.warn.withValues(alpha: 0.55), width: 1.1),
                                        ),
                                        child: Row(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                                              size: 18,
                                              color: isPaused ? Colors.white : Ox.warn,
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              isPaused ? 'Resume' : 'Pause',
                                              style: Ox.body(
                                                14,
                                                weight: FontWeight.w700,
                                                color: isPaused ? Colors.white : Ox.warn,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            : (isDownloaded || isInstalling)
                                ? Row(
                                    key: const ValueKey<String>('actions-done'),
                                    children: [
                                      Expanded(
                                        child: Pressable(
                                          onTap: isInstalling ? null : () => Navigator.of(dialogCtx).pop(),
                                          borderRadius: BorderRadius.circular(12),
                                          child: Container(
                                            height: 44,
                                            alignment: Alignment.center,
                                            decoration: BoxDecoration(
                                              color: Ox.field,
                                              borderRadius: BorderRadius.circular(12),
                                              border: Border.all(color: Ox.hairline, width: 1.1),
                                            ),
                                            child: Text(
                                              'Close',
                                              style: Ox.body(14, weight: FontWeight.w600, color: Ox.secondary),
                                            ),
                                          ),
                                        ),
                                      ),
                                      if (updates.latest?.checksumUrl != null) ...[
                                        const SizedBox(width: 8),
                                        Tooltip(
                                          message: 'Verify SHA-256 Checksums',
                                          child: Pressable(
                                            onTap: isInstalling ? null : () => unawaited(updates.openChecksumPage()),
                                            borderRadius: BorderRadius.circular(12),
                                            child: Container(
                                              height: 44,
                                              padding: const EdgeInsets.symmetric(horizontal: 12),
                                              alignment: Alignment.center,
                                              decoration: BoxDecoration(
                                                color: Ox.field,
                                                borderRadius: BorderRadius.circular(12),
                                                border: Border.all(color: Ox.hairline, width: 1.1),
                                              ),
                                              child: Icon(Icons.verified_user_outlined, size: 18, color: Ox.link),
                                            ),
                                          ),
                                        ),
                                      ],
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Pressable(
                                          onTap: isInstalling
                                              ? null
                                              : () => unawaited(
                                                    updates.openDownloadedInstaller(beforeExit: onBeforeExit),
                                                  ),
                                          borderRadius: BorderRadius.circular(12),
                                          child: Container(
                                            height: 44,
                                            alignment: Alignment.center,
                                            decoration: BoxDecoration(
                                              color: Ox.success,
                                              borderRadius: BorderRadius.circular(12),
                                            ),
                                            child: Row(
                                              mainAxisAlignment: MainAxisAlignment.center,
                                              children: [
                                                Icon(
                                                  Platform.isAndroid
                                                      ? Icons.install_mobile_rounded
                                                      : Icons.open_in_new_rounded,
                                                  size: 17,
                                                  color: Colors.white,
                                                ),
                                                const SizedBox(width: 6),
                                                Text(
                                                  Platform.isAndroid ? 'Install' : 'Open',
                                                  style: Ox.body(14, weight: FontWeight.w700, color: Colors.white),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  )
                                : Row(
                                    key: const ValueKey<String>('actions-failed'),
                                    children: [
                                      Expanded(
                                        child: Pressable(
                                          onTap: () => Navigator.of(dialogCtx).pop(),
                                          borderRadius: BorderRadius.circular(12),
                                          child: Container(
                                            height: 44,
                                            alignment: Alignment.center,
                                            decoration: BoxDecoration(
                                              color: Ox.field,
                                              borderRadius: BorderRadius.circular(12),
                                              border: Border.all(color: Ox.hairline, width: 1.1),
                                            ),
                                            child: Text(
                                              'Close',
                                              style: Ox.body(14, weight: FontWeight.w600, color: Ox.secondary),
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Pressable(
                                          onTap: () {
                                            Navigator.of(dialogCtx).pop();
                                            unawaited(updates.openDownload());
                                          },
                                          borderRadius: BorderRadius.circular(12),
                                          child: Container(
                                            height: 44,
                                            alignment: Alignment.center,
                                            decoration: BoxDecoration(
                                              color: Ox.field,
                                              borderRadius: BorderRadius.circular(12),
                                              border: Border.all(color: Ox.hairline, width: 1.1),
                                            ),
                                            child: Text(
                                              'Browser',
                                              style: Ox.body(14, weight: FontWeight.w600, color: Ox.text),
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Pressable(
                                          onTap: () => unawaited(updates.startDownload(forceRestart: true)),
                                          borderRadius: BorderRadius.circular(12),
                                          child: Container(
                                            height: 44,
                                            alignment: Alignment.center,
                                            decoration: BoxDecoration(
                                              color: Ox.blue,
                                              borderRadius: BorderRadius.circular(12),
                                            ),
                                            child: Text(
                                              'Retry',
                                              style: Ox.body(14, weight: FontWeight.w700, color: Colors.white),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                      ),
                    ],
                  ),
                  ),
                );
              },
            ),
          ),
        ),
      );
    },
  );
}

Future<void> _showUpdateAvailableModal(
  BuildContext context,
  ReleaseInfo release, {
  ReleaseAsset? bestAsset,
  String assetSizeLabel = '',
  bool fromMirror = false,
  required VoidCallback onStartUpdate,
  VoidCallback? onSkip,
  VoidCallback? onOpenRelease,
  VoidCallback? onOpenChecksums,
}) {
  final fullNotes = release.notes.trim();
  final pubDate = release.formattedPublishedDate;

  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'New update available',
    barrierColor: Colors.black.withValues(alpha: 0.72),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (dialogCtx, _, __) {
      return Center(
        child: Material(
          color: Colors.transparent,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 460,
              maxHeight: MediaQuery.sizeOf(dialogCtx).height * 0.86,
            ),
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 20),
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: Ox.field,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Ox.blue.withValues(alpha: 0.55), width: 1.25),
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: Ox.blueWash,
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(color: Ox.blue.withValues(alpha: 0.45)),
                          ),
                          child: Icon(Icons.system_update_rounded, size: 22, color: Ox.blue),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'New Update Available',
                                style: Ox.body(17, weight: FontWeight.w700, color: Ox.text),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                pubDate != null
                                    ? 'OryvexVPN v${release.version} · $pubDate'
                                    : 'OryvexVPN v${release.version} is ready to install',
                                style: Ox.body(12.5, color: Ox.secondary),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                          decoration: BoxDecoration(
                            color: Ox.blueWash,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: Ox.blue.withValues(alpha: 0.4)),
                          ),
                          child: Text(
                            fromMirror ? 'v${release.version} · Mirror' : 'v${release.version}',
                            style: Ox.body(12, weight: FontWeight.w600, color: Ox.link).copyWith(fontFamily: Ox.mono),
                          ),
                        ),
                      ],
                    ),
                    if (bestAsset != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                        decoration: BoxDecoration(
                          color: Ox.field,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Ox.hairline),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Platform.isAndroid ? Icons.android_rounded : Icons.laptop_windows_rounded,
                              size: 15,
                              color: Ox.link,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                bestAsset.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Ox.code(11.5, color: Ox.text),
                              ),
                            ),
                            if (assetSizeLabel.isNotEmpty) ...[
                              const SizedBox(width: 8),
                              Text(
                                assetSizeLabel,
                                style: Ox.code(11, weight: FontWeight.w600, color: Ox.secondary),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    if (fullNotes.isNotEmpty) ...[
                      Container(
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: Ox.tile,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Ox.hairline),
                        ),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 300),
                          child: Scrollbar(
                            thumbVisibility: true,
                            radius: const Radius.circular(8),
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.all(14),
                              child: RichMarkdownBlock(fullNotes, selectable: true),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ] else ...[
                      Text(
                        'A newer version of OryvexVPN is available with fixes and performance improvements.',
                        style: Ox.body(13.5, color: Ox.secondary, height: 1.45),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (onOpenRelease != null || onOpenChecksums != null || onSkip != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Wrap(
                          spacing: 14,
                          runSpacing: 6,
                          children: [
                            if (onOpenRelease != null)
                              OxLink('Release Page', size: 13, onTap: onOpenRelease),
                            if (onOpenChecksums != null)
                              OxLink('SHA-256 Checksums', size: 13, onTap: onOpenChecksums),
                            if (onSkip != null)
                              OxLink(
                                'Skip v${release.version}',
                                size: 13,
                                onTap: () {
                                  Navigator.of(dialogCtx).pop();
                                  onSkip();
                                },
                              ),
                          ],
                        ),
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: Pressable(
                            onTap: () => Navigator.of(dialogCtx).pop(),
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              height: 44,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: Ox.field,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Ox.hairline, width: 1.1),
                              ),
                              child: Text(
                                'Dismiss',
                                style: Ox.body(14, weight: FontWeight.w600, color: Ox.secondary),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Pressable(
                            onTap: () {
                              Navigator.of(dialogCtx).pop();
                              onStartUpdate();
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              height: 44,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: Ox.blue,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(Icons.download_rounded, size: 17, color: Colors.white),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Update Now',
                                    style: Ox.body(14, weight: FontWeight.w700, color: Colors.white),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (_, anim, __, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

Future<void> _showExitNodeFailureModal(BuildContext context, CoreController c) {
  final target = c.exitNodeFailTarget ?? 'Exit Node';
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierLabel: 'Exit node connection issue',
    barrierColor: Colors.black.withValues(alpha: 0.72),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (dialogCtx, _, __) {
      return Center(
        child: Material(
          color: Colors.transparent,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 20),
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: const Color(0xFF06090F),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Ox.warn.withValues(alpha: 0.45), width: 1.2),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: Ox.warn.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Ox.warn.withValues(alpha: 0.40)),
                        ),
                        child: Icon(Icons.wifi_tethering_error_rounded, size: 22, color: Ox.warn),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Exit Node Unreachable',
                              style: Ox.headline(17.5, weight: FontWeight.w700),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '5 failed attempts · $target',
                              style: Ox.code(11, weight: FontWeight.w600, color: Ox.warn),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(13),
                    decoration: BoxDecoration(
                      color: Ox.field,
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(color: Ox.hairline),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'OryvexVPN could not establish a working circuit to this exit node after 5 tries.',
                          style: Ox.body(13, color: Ox.text, height: 1.45),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'This is likely caused by either an OryvexVPN server issue or your internet connection — with a much higher probability on your internet / ISP side (filtering, blocked ports, or unstable routing).',
                          style: Ox.body(12.5, color: Ox.secondary, height: 1.48),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: Pressable(
                          onTap: () => Navigator.of(dialogCtx).pop(),
                          borderRadius: BorderRadius.circular(11),
                          child: Container(
                            height: 40,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: Ox.field,
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(color: Ox.hairline),
                            ),
                            child: Text('Keep Trying', style: Ox.body(13.5, weight: FontWeight.w600, color: Ox.secondary)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Pressable(
                          onTap: () {
                            Navigator.of(dialogCtx).pop();
                            unawaited(() async {
                              if (c.usesTor) {
                                await c.updateSettings((s) => s.torExit = 'auto');
                              } else {
                                await c.updateSettings((s) => s.protocol = 'auto');
                              }
                              await c.reconnect();
                            }());
                          },
                          borderRadius: BorderRadius.circular(11),
                          child: Container(
                            height: 40,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: Ox.accent,
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(color: Ox.accentHi),
                            ),
                            child: Text('Change to Auto', style: Ox.body(13.5, weight: FontWeight.w600, color: Ox.onAccent)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (_, anim, __, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.92, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// The Windows caption above the pages in the sidebar layout: the page name, room to drag the
/// window, and the caption buttons.
class _TitleBar extends StatelessWidget {
  const _TitleBar({required this.title, this.onClose});

  final String title;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Container(
      height: Ox.navHeight,
      decoration: BoxDecoration(
        color: Ox.canvas,
        border: Border(bottom: BorderSide(color: Ox.hairlineSoft, width: 0.6)),
      ),
      child: Row(
        children: [
          Expanded(
            child: DragToMoveArea(
              child: Container(
                height: Ox.navHeight,
                padding: const EdgeInsets.only(left: 24),
                alignment: Alignment.centerLeft,
                color: Colors.transparent,
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Ox.body(14, weight: FontWeight.w600, color: Ox.secondary),
                ),
              ),
            ),
          ),
          _WindowControls(onClose: onClose),
        ],
      ),
    ),
    );
  }
}

/// The compact top bar for narrow windows: brand, icon tabs (with labels once there is room),
/// the connection dot, and on Windows the caption buttons.
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.controller,
    required this.index,
    required this.onSelect,
    required this.topInset,
    required this.width,
    this.onClose,
  });

  final CoreController controller;
  final int index;
  final ValueChanged<int> onSelect;
  final double topInset;
  final double width;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    Widget brandArea = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const OxMark(size: 22),
        if (width >= 520) ...[
          const SizedBox(width: 9),
          const OxWordmark(size: 17),
        ],
      ],
    );
    if (Platform.isWindows) {
      brandArea = DragToMoveArea(
        child: Container(
          height: Ox.navHeight,
          alignment: Alignment.centerLeft,
          color: Colors.transparent,
          child: brandArea,
        ),
      );
    }
    return Container(
      height: topInset + Ox.navHeight,
      padding: EdgeInsets.only(top: topInset, left: width < 460 ? 12 : 18, right: Platform.isWindows ? 0 : 14),
      decoration: BoxDecoration(
        color: Ox.nav,
        border: Border(bottom: BorderSide(color: Ox.hairlineSoft, width: 0.6)),
      ),
      child: Row(
        children: [
          brandArea,
          const SizedBox(width: 12),
          Expanded(
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (Platform.isWindows)
                  const Positioned.fill(child: DragToMoveArea(child: ColoredBox(color: Colors.transparent))),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: _NavTabs(index: index, onSelect: onSelect, compact: width < 760),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          ListenableBuilder(
            listenable: controller,
            builder: (context, _) {
              final ms = controller.pingMs;
              final connected = controller.state == CoreState.connected;
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (connected && ms != null && ms > 0 && width >= 420) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Ox.tile,
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(color: Ox.hairlineSoft, width: 0.75),
                      ),
                      child: Text(
                        '${ms}ms',
                        style: Ox.code(11, weight: FontWeight.w600, color: Ox.secondary),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  StatusPill(state: controller.state, vpnUp: controller.vpnUp, dense: true, showLabel: false),
                ],
              );
            },
          ),
          if (Platform.isWindows) ...[
            const SizedBox(width: 10),
            Container(width: 1, height: 20, color: Ox.hairlineSoft),
            const SizedBox(width: 4),
            _WindowControls(compact: width < 520, onClose: onClose),
          ],
        ],
      ),
    );
  }
}

/// The page switcher in the top bar: a capsule of tabs, icons only when space is short.
class _NavTabs extends StatelessWidget {
  const _NavTabs({required this.index, required this.onSelect, required this.compact});

  final int index;
  final ValueChanged<int> onSelect;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final items = <Widget>[];
    for (var i = 0; i < _destinations.length; i++) {
      final d = _destinations[i];
      final selected = i == index;
      Widget item = Pressable(
        onTap: () => onSelect(i),
        scale: 0.95,
        semanticLabel: d.label,
        borderRadius: BorderRadius.circular(99),
        child: AnimatedContainer(
          duration: Ox.medium,
          curve: Ox.easeOut,
          height: 34,
          padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 14),
          decoration: BoxDecoration(
            color: selected ? Ox.tileTop : Colors.transparent,
            borderRadius: BorderRadius.circular(99),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(selected ? d.selectedIcon : d.icon, size: 18, color: selected ? Ox.link : Ox.secondary),
              if (!compact) ...[
                const SizedBox(width: 7),
                Text(
                  d.label,
                  style: Ox.body(
                    14,
                    weight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected ? Ox.text : Ox.secondary,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
      if (compact) item = Tooltip(message: d.label, child: item);
      items.add(item);
    }
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Ox.field,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: Ox.hairlineSoft),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: items),
    );
  }
}

/// A compact, non-blocking update card pinned beneath the app's top bar,
/// reflecting live download/pause/ready/failed progress from [UpdateService].
class _UpdateAvailableBanner extends StatelessWidget {
  const _UpdateAvailableBanner({
    required this.updates,
    required this.version,
    required this.onOpenDownloader,
    required this.onViewNotes,
    required this.onDismiss,
  });

  final UpdateService updates;
  final String version;
  final VoidCallback onOpenDownloader;
  final VoidCallback onViewNotes;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final phase = updates.downloadPhase;
    final isDownloading = phase == UpdateDownloadPhase.downloading;
    final isPaused = phase == UpdateDownloadPhase.paused;
    final isDownloaded = phase == UpdateDownloadPhase.downloaded;
    final isInstalling = phase == UpdateDownloadPhase.installing;
    final isFailed = phase == UpdateDownloadPhase.failed;

    final accent = (isDownloaded || isInstalling)
        ? Ox.success
        : (isPaused ? Ox.warn : (isFailed ? Ox.danger : Ox.blue));

    final titleText = isDownloaded
        ? 'Ready to install'
        : (isInstalling
            ? 'Opening installer…'
            : (isDownloading
                ? 'Downloading update'
                : (isPaused
                    ? 'Download paused'
                    : (isFailed ? 'Update download failed' : 'Update available'))));

    final assetSize = updates.formattedAssetSize;
    final subtitleText = isDownloading
        ? '${updates.downloadPercent != null ? '${updates.downloadPercent}% · ' : ''}${updates.formattedDownloadSize} · ${updates.formattedDownloadSpeed}'
        : (isPaused
            ? 'Paused at ${updates.formattedDownloadSize}'
            : (isDownloaded
                ? (Platform.isAndroid ? 'Tap Install to update OryvexVPN.' : 'Tap Open to launch installer.')
                : (isFailed
                    ? (updates.downloadError ?? 'Tap Retry to try again.')
                    : (assetSize.isNotEmpty
                        ? 'A newer release ($assetSize) is ready to install.'
                        : 'A newer release is ready to install.'))));

    final ctaLabel = isDownloading
        ? 'View'
        : (isPaused
            ? 'Resume'
            : (isDownloaded || isInstalling
                ? (Platform.isAndroid ? 'Install' : 'Open')
                : (isFailed ? 'Retry' : 'Update')));

    final VoidCallback ctaAction = isDownloading
        ? onOpenDownloader
        : (isPaused
            ? () => unawaited(updates.resumeDownload())
            : (isDownloaded
                ? () => unawaited(updates.openDownloadedInstaller())
                : (isFailed
                    ? () {
                        unawaited(updates.startDownload(forceRestart: true));
                        onOpenDownloader();
                      }
                    : onOpenDownloader)));

    return Container(
      decoration: BoxDecoration(
        color: Ox.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: Ox.darkMode ? 0.34 : 0.28)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
            child: LayoutBuilder(
              builder: (context, box) {
                final narrow = box.maxWidth < 430;
                return Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        isDownloaded || isInstalling
                            ? Icons.check_circle_rounded
                            : (isPaused
                                ? Icons.pause_circle_rounded
                                : (isFailed
                                    ? Icons.error_outline_rounded
                                    : (isDownloading ? Icons.downloading_rounded : Icons.system_update_alt_rounded))),
                        color: accent,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  titleText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Ox.body(14, color: Ox.text, weight: FontWeight.w600),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: accent.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: Text(
                                  updates.resolvedFromMirror ? 'v$version · Mirror' : 'v$version',
                                  style: Ox.code(11, weight: FontWeight.w600, color: accent),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitleText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Ox.body(12.5, color: Ox.secondary),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (!narrow && !isDownloading && !isPaused && !isDownloaded && !isInstalling) ...[
                      TextButton(
                        onPressed: onViewNotes,
                        style: TextButton.styleFrom(
                          foregroundColor: Ox.secondary,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          minimumSize: const Size(0, 34),
                          textStyle: Ox.body(12.5, weight: FontWeight.w600),
                        ),
                        child: const Text('Notes'),
                      ),
                      const SizedBox(width: 4),
                    ],
                    if (isDownloading) ...[
                      IconButton(
                        tooltip: 'Pause download',
                        onPressed: updates.pauseDownload,
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                        padding: EdgeInsets.zero,
                        icon: Icon(Icons.pause_rounded, color: Ox.warn, size: 18),
                      ),
                      const SizedBox(width: 4),
                    ],
                    FilledButton(
                      onPressed: isInstalling ? null : ctaAction,
                      style: FilledButton.styleFrom(
                        backgroundColor: isDownloaded ? Ox.success : (isFailed ? Ox.danger : Ox.blueCta),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        minimumSize: const Size(0, 34),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(99)),
                        textStyle: Ox.body(12.5, color: Colors.white, weight: FontWeight.w600),
                      ),
                      child: Text(ctaLabel),
                    ),
                    const SizedBox(width: 2),
                    IconButton(
                      tooltip: 'Dismiss',
                      onPressed: onDismiss,
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                      padding: EdgeInsets.zero,
                      icon: Icon(Icons.close_rounded, color: Ox.tertiary, size: 18),
                    ),
                  ],
                );
              },
            ),
          ),
          if (isDownloading || isPaused)
            LinearProgressIndicator(
              value: updates.downloadProgress,
              minHeight: 3,
              backgroundColor: Ox.darkMode ? Ox.iconWell : Ox.hairline,
              valueColor: AlwaysStoppedAnimation<Color>(accent),
            ),
        ],
      ),
    );
  }
}

class _WindowControls extends StatefulWidget {
  const _WindowControls({this.compact = false, this.onClose});
  final bool compact;
  final VoidCallback? onClose;
  @override
  State<_WindowControls> createState() => _WindowControlsState();
}

/// OryvexVPN's own caption buttons.
class _WindowControlsState extends State<_WindowControls> with WindowListener {
  bool _maximized = false;
  bool _focused = true;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    unawaited(_syncMaximized());
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    super.dispose();
  }

  Future<void> _syncMaximized() async {
    final value = await windowManager.isMaximized();
    if (mounted && value != _maximized) setState(() => _maximized = value);
  }

  @override
  void onWindowMaximize() => setState(() => _maximized = true);
  @override
  void onWindowUnmaximize() => setState(() => _maximized = false);
  @override
  void onWindowRestore() => unawaited(_syncMaximized());
  @override
  void onWindowFocus() => setState(() => _focused = true);
  @override
  void onWindowBlur() => setState(() => _focused = false);

  void _toggleMaximize() {
    final next = !_maximized;
    setState(() => _maximized = next);
    unawaited(next ? windowManager.maximize() : windowManager.unmaximize());
  }

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
        duration: Ox.fast,
        opacity: _focused ? 1 : 0.55,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _CaptionButton(glyph: _Glyph.minimize, label: 'Minimize', onPressed: () => unawaited(windowManager.minimize()), compact: widget.compact),
            _CaptionButton(
              glyph: _maximized ? _Glyph.restore : _Glyph.maximize,
              label: _maximized ? 'Restore down' : 'Maximize',
              onPressed: _toggleMaximize,
              compact: widget.compact,
            ),
            _CaptionButton(
              glyph: _Glyph.close,
              label: 'Close',
              onPressed: widget.onClose ?? () => unawaited(windowManager.close()),
              close: true,
              compact: widget.compact,
            ),
          ],
        ),
      );
}

enum _Glyph { minimize, maximize, restore, close }

class _CaptionButton extends StatefulWidget {
  const _CaptionButton({required this.glyph, required this.label, required this.onPressed, this.close = false, this.compact = false});
  final _Glyph glyph;
  final String label;
  final VoidCallback onPressed;
  final bool close;
  final bool compact;

  @override
  State<_CaptionButton> createState() => _CaptionButtonState();
}

class _CaptionButtonState extends State<_CaptionButton> {
  static const _closeRed = Color(0xFFE81123);
  bool _hover = false;
  bool _down = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final Color fill;
    if (widget.close) {
      fill = _down ? const Color(0xFFF1707A) : ((_hover || _focused) ? _closeRed : Colors.transparent);
    } else {
      fill = _down ? Ox.text.withValues(alpha: 0.14) : ((_hover || _focused) ? Ox.text.withValues(alpha: 0.08) : Colors.transparent);
    }
    final ink = widget.close && (_hover || _down || _focused) ? Colors.white : Ox.text;
    return Semantics(
      button: true,
      label: widget.label,
      child: FocusableActionDetector(
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
            widget.onPressed();
            return null;
          }),
        },
        child: Tooltip(
          message: widget.label,
          waitDuration: const Duration(milliseconds: 600),
          child: MouseRegion(
            onEnter: (_) => setState(() => _hover = true),
            onExit: (_) => setState(() {
              _hover = false;
              _down = false;
            }),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (_) => setState(() => _down = true),
              onTapCancel: () => setState(() => _down = false),
              onTap: () {
                setState(() => _down = false);
                widget.onPressed();
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 100),
                width: widget.compact ? 34 : 46,
                height: 32,
                decoration: BoxDecoration(
                  color: fill,
                  border: _focused ? Border.all(color: Ox.link, width: 1.4) : null,
                ),
                alignment: Alignment.center,
                child: CustomPaint(size: const Size(10, 10), painter: _GlyphPainter(widget.glyph, ink)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GlyphPainter extends CustomPainter {
  const _GlyphPainter(this.glyph, this.color);
  final _Glyph glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.05
      ..isAntiAlias = true;
    final w = size.width, h = size.height;
    switch (glyph) {
      case _Glyph.minimize:
        canvas.drawLine(Offset(0, h / 2), Offset(w, h / 2), p);
      case _Glyph.maximize:
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0.5, 0.5, w - 1, h - 1), const Radius.circular(1.5)), p);
      case _Glyph.restore:
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0.5, 2.5, w - 3, h - 3), const Radius.circular(1.2)), p);
        final back = Path()
          ..moveTo(2.5, 2.5)
          ..lineTo(2.5, 0.5)
          ..lineTo(w - 0.5, 0.5)
          ..lineTo(w - 0.5, h - 2.5)
          ..lineTo(w - 2.5, h - 2.5);
        canvas.drawPath(back, p);
      case _Glyph.close:
        canvas.drawLine(Offset.zero, Offset(w, h), p);
        canvas.drawLine(Offset(w, 0), Offset(0, h), p);
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter old) => old.glyph != glyph || old.color != color;
}

class _TabBar extends StatelessWidget {
  const _TabBar({required this.index, required this.onSelect, required this.bottomInset});

  final int index;
  final ValueChanged<int> onSelect;
  final double bottomInset;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Padding(
        padding: EdgeInsets.fromLTRB(18, 0, 18, bottomInset + 12),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Container(
              height: Ox.tabBarHeight,
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: Ox.darkMode ? Ox.tile.withValues(alpha: 0.96) : const Color(0xFAFFFFFF),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Ox.hairline, width: 0.85),
              ),
              child: LayoutBuilder(
                builder: (context, box) {
                  final seg = box.maxWidth / _destinations.length;
                  return Stack(
                    children: [
                      AnimatedPositioned(
                        duration: context.reduceMotion ? Duration.zero : Ox.medium,
                        curve: Ox.easeOut,
                        left: seg * index,
                        top: 0,
                        bottom: 0,
                        width: seg,
                        child: Container(
                          decoration: BoxDecoration(
                            color: Ox.darkMode ? Ox.tileTop : Ox.field,
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(color: Ox.hairlineSoft, width: 0.8),
                          ),
                          alignment: Alignment.topCenter,
                          child: Container(
                            width: 18,
                            height: 2,
                            margin: const EdgeInsets.only(top: 1),
                            decoration: BoxDecoration(
                              color: Ox.blue,
                              borderRadius: BorderRadius.circular(99),
                            ),
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          for (var i = 0; i < _destinations.length; i++)
                            Expanded(
                              child: Pressable(
                                onTap: () => onSelect(i),
                                scale: 0.92,
                                semanticLabel: _destinations[i].label,
                                borderRadius: BorderRadius.circular(26),
                                child: _TabItem(dest: _destinations[i], selected: i == index),
                              ),
                            ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TabItem extends StatelessWidget {
  const _TabItem({required this.dest, required this.selected});

  final _Dest dest;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final color = selected ? Ox.link : Ox.secondary;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        AnimatedScale(
          scale: selected ? 1.08 : 1.0,
          duration: Ox.medium,
          curve: Ox.easeOut,
          child: AnimatedSwitcher(
            duration: Ox.fast,
            child: Icon(
              selected ? dest.selectedIcon : dest.icon,
              key: ValueKey<bool>(selected),
              size: 22,
              color: color,
            ),
          ),
        ),
        const SizedBox(height: 3),
        AnimatedDefaultTextStyle(
          duration: Ox.fast,
          style: Ox.body(
            12,
            weight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? Ox.text : Ox.secondary,
            height: 1.1,
          ),
          child: Text(dest.label),
        ),
      ],
    );
  }
}


class _OxScrollBehavior extends MaterialScrollBehavior {
  const _OxScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const <PointerDeviceKind>{
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
        PointerDeviceKind.unknown,
      };
}
