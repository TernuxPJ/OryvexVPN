import 'package:flutter/material.dart';

/// Plugin descriptor for modular network tools inside the `Tools` section.
class ToolPluginDescriptor {
  const ToolPluginDescriptor({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.icon,
    this.isAvailable = true,
  });

  final String id;
  final String title;
  final String subtitle;
  final String badge;
  final IconData icon;
  final bool isAvailable;
}

/// Central plugin registry for the modular `Tools` section.
class ToolsRegistry {
  ToolsRegistry._();

  static const String cloudflareScannerId = 'cloudflare_ip_scanner';

  static final List<ToolPluginDescriptor> _plugins = <ToolPluginDescriptor>[
    const ToolPluginDescriptor(
      id: cloudflareScannerId,
      title: 'Cloudflare IP Scanner',
      subtitle:
          'Concurrent TCP+TLS Handshake scanner across official Cloudflare IPv4/IPv6 ranges with Jitter, Packet Loss, Speed Test & 1-click Remote Share handoff.',
      badge: 'PRO',
      icon: Icons.radar_rounded,
      isAvailable: true,
    ),
  ];

  static List<ToolPluginDescriptor> get plugins => List<ToolPluginDescriptor>.unmodifiable(_plugins);

  static void register(ToolPluginDescriptor plugin) {
    _plugins.removeWhere((p) => p.id == plugin.id);
    _plugins.add(plugin);
  }
}
