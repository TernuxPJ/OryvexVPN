import 'package:flutter/material.dart';

import '../core/cloudflare_scanner.dart';
import '../core/tools_registry.dart';
import 'cloudflare_scanner_view.dart';
import 'theme.dart';
import 'widgets/motion.dart';
import 'widgets/section.dart';

/// Modular plugin-driven `Tools` section.
class ToolsPage extends StatefulWidget {
  const ToolsPage({
    super.key,
    required this.scannerController,
    required this.onUseCleanIpInRemoteShare,
    this.initialToolId,
  });

  final CloudflareIpScannerController scannerController;
  final void Function(String ip, int port) onUseCleanIpInRemoteShare;
  final String? initialToolId;

  @override
  State<ToolsPage> createState() => _ToolsPageState();
}

class _ToolsPageState extends State<ToolsPage> {
  String? _activeToolId;

  @override
  void initState() {
    super.initState();
    _activeToolId = widget.initialToolId;
  }

  @override
  void didUpdateWidget(covariant ToolsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialToolId != null && widget.initialToolId != oldWidget.initialToolId) {
      _activeToolId = widget.initialToolId;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isToolOpen = _activeToolId == ToolsRegistry.cloudflareScannerId;
    return OxSlideSwitcher(
      direction: isToolOpen ? 1.0 : -1.0,
      child: isToolOpen
          ? KeyedSubtree(
              key: const ValueKey<String>('tool-cloudflare-scanner'),
              child: CloudflareScannerView(
                controller: widget.scannerController,
                onUseInRemoteShare: widget.onUseCleanIpInRemoteShare,
                onBack: () => setState(() => _activeToolId = null),
              ),
            )
          : KeyedSubtree(
              key: const ValueKey<String>('tool-grid'),
              child: _buildToolsGrid(context),
            ),
    );
  }

  Widget _buildToolsGrid(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final plugins = ToolsRegistry.plugins;
    return Align(
      alignment: Alignment.topCenter,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, pad.top + 12, 16, pad.bottom + 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const PageTitle(
                eyebrow: 'NETWORK UTILITIES',
                title: 'Tools',
              ),
              Wrap(
                spacing: 14,
                runSpacing: 14,
                children: [
                  for (final plugin in plugins)
                    SizedBox(
                      width: 360,
                      child: Pressable(
                        onTap: plugin.isAvailable
                            ? () => setState(() => _activeToolId = plugin.id)
                            : null,
                        semanticLabel: plugin.title,
                        borderRadius: BorderRadius.circular(16),
                        child: OxTile(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: Ox.blueWash,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: Ox.blue.withValues(alpha: 0.35)),
                                    ),
                                    child: Icon(plugin.icon, color: Ox.link, size: 22),
                                  ),
                                  const Spacer(),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: Ox.blue.withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: Ox.blue.withValues(alpha: 0.35)),
                                    ),
                                    child: Text(
                                      plugin.badge,
                                      style: Ox.code(10, weight: FontWeight.w700, color: Ox.link),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              Text(plugin.title, style: Ox.headline(17, weight: FontWeight.w700)),
                              const SizedBox(height: 6),
                              Text(plugin.subtitle, style: Ox.body(13, color: Ox.secondary)),
                              const SizedBox(height: 14),
                              Row(
                                children: [
                                  Text(
                                    'Open Tool',
                                    style: Ox.body(13, weight: FontWeight.w600, color: Ox.link),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(Icons.arrow_forward_rounded, size: 15, color: Ox.link),
                                ],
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
    );
  }
}
