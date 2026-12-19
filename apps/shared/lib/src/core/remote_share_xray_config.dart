import 'remote_share_crypto.dart';
import 'remote_share_settings.dart';

/// Local upstream proxy protocol exposed by the host's currently active VPN core.
enum ActiveVpnProxyType { socks5, http }

/// Generates dynamic, protocol-agnostic, zero-loop Xray-core JSON configs
/// for both Host and Guest sides of Remote Share.
class RemoteShareXrayConfig {
  RemoteShareXrayConfig._();

  static const List<String> _lanCidrs = <String>[
    '10.0.0.0/8',
    '127.0.0.0/8',
    '169.254.0.0/16',
    '172.16.0.0/12',
    '192.168.0.0/16',
    '::1/128',
    'fc00::/7',
    'fe80::/10',
  ];

  /// Builds the **Host-side** local Xray server configuration:
  ///   Inbound : `VLESS + WS` on `127.0.0.1:<xrayPort>` (ephemeral)
  ///   Outbound: Active VPN local proxy (`SOCKS5` or `HTTP` on `127.0.0.1:<activeVpnPort>`)
  ///   DNS     : Routed strictly through `active-vpn` via DoH or TCP-DNS so cores
  ///             without SOCKS5 `UDP ASSOCIATE` never drop or stall guest DNS.
  static Map<String, dynamic> buildHostConfig({
    required int xrayPort,
    required String uuid,
    required String wsPath,
    required int activeVpnPort,
    required ActiveVpnProxyType activeVpnType,
    required RemoteShareHostSettings settings,
  }) {
    final normalizedPath = wsPath.startsWith('/') ? wsPath : '/$wsPath';
    final dnsServer = _resolveHostDnsServer(settings);

    final Map<String, dynamic> activeVpnOutbound = switch (activeVpnType) {
      ActiveVpnProxyType.socks5 => <String, dynamic>{
          'tag': 'active-vpn',
          'protocol': 'socks',
          'settings': <String, dynamic>{
            'servers': <Map<String, dynamic>>[
              <String, dynamic>{
                'address': '127.0.0.1',
                'port': activeVpnPort,
              },
            ],
          },
        },
      ActiveVpnProxyType.http => <String, dynamic>{
          'tag': 'active-vpn',
          'protocol': 'http',
          'settings': <String, dynamic>{
            'servers': <Map<String, dynamic>>[
              <String, dynamic>{
                'address': '127.0.0.1',
                'port': activeVpnPort,
              },
            ],
          },
        },
    };

    final rules = <Map<String, dynamic>>[
      // Route all DNS queries through the active VPN outbound (prevents local DNS leaks & UDP hangs)
      <String, dynamic>{
        'type': 'field',
        'inboundTag': <String>['rs-vless-in'],
        'port': '53',
        'outboundTag': 'active-vpn',
      },
      // Block guest access to host's loopback/LAN private subnets for host security
      <String, dynamic>{
        'type': 'field',
        'inboundTag': <String>['rs-vless-in'],
        'ip': _lanCidrs,
        'outboundTag': 'block',
      },
      if (!settings.udpForwarding)
        <String, dynamic>{
          'type': 'field',
          'inboundTag': <String>['rs-vless-in'],
          'network': 'udp',
          'outboundTag': 'block',
        },
      <String, dynamic>{
        'type': 'field',
        'inboundTag': <String>['rs-vless-in'],
        'outboundTag': 'active-vpn',
      },
    ];

    return <String, dynamic>{
      'log': <String, dynamic>{
        'loglevel': settings.logLevel,
      },
      'dns': <String, dynamic>{
        'servers': <dynamic>[dnsServer],
        'queryStrategy': 'UseIPv4',
        'tag': 'rs-dns',
      },
      'inbounds': <Map<String, dynamic>>[
        <String, dynamic>{
          'tag': 'rs-vless-in',
          'listen': '127.0.0.1',
          'port': xrayPort,
          'protocol': 'vless',
          'settings': <String, dynamic>{
            'clients': <Map<String, dynamic>>[
              <String, dynamic>{
                'id': uuid,
              },
            ],
            'decryption': 'none',
          },
          'streamSettings': <String, dynamic>{
            'network': 'ws',
            'security': 'none',
            'wsSettings': <String, dynamic>{
              'path': normalizedPath,
            },
          },
          'sniffing': <String, dynamic>{
            'enabled': true,
            'destOverride': <String>['http', 'tls', 'quic'],
            'routeOnly': false,
          },
        },
      ],
      'outbounds': <Map<String, dynamic>>[
        activeVpnOutbound,

        <String, dynamic>{
          'tag': 'block',
          'protocol': 'blackhole',
        },
      ],
      'routing': <String, dynamic>{
        'domainStrategy': 'AsIs',
        'rules': rules,
      },
    };
  }

  /// Builds the **Guest-side** in-memory Xray client configuration.
  ///
  /// When [cleanIp] is provided (non-empty), traffic connects to `cleanIp:cleanPort`
  /// while preserving `<subdomain>.trycloudflare.com` in both TLS `serverName` (SNI)
  /// and WebSocket `Host` header, with optional anti-DPI Fragment, uTLS, ALPN, and Mux.
  static Map<String, dynamic> buildGuestConfig({
    required RemoteShareInvitePayload invite,
    required int localMixedPort,
    required RemoteShareGuestSettings settings,
    String? cleanIp,
    int? cleanPort,
  }) {
    final hostDomain = invite.fullHost;
    final effectiveCleanIp = (cleanIp ?? '').trim();
    final useClean = effectiveCleanIp.isNotEmpty;
    final targetAddress = useClean ? effectiveCleanIp : hostDomain;
    final targetPort = useClean ? (cleanPort ?? settings.defaultCleanPort).clamp(1, 65535) : 443;
    final normalizedPath = invite.path.startsWith('/') ? invite.path : '/${invite.path}';

    // WebSocket Upgrade requires HTTP/1.1; advertising h2 causes Cloudflare Edge
    // to negotiate HTTP/2 and reset Xray's HTTP/1.1 WebSocket handshake.
    final parsedAlpn = settings.alpn
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty && e.toLowerCase() != 'h2')
        .toList(growable: false);
    final alpnList = parsedAlpn.isNotEmpty ? parsedAlpn : const <String>['http/1.1'];

    final streamSettings = <String, dynamic>{
      'network': 'ws',
      'security': 'tls',
      'tlsSettings': <String, dynamic>{
        'serverName': hostDomain,
        'allowInsecure': settings.allowInsecure,
        'fingerprint': settings.utlsFingerprint,
        if (alpnList.isNotEmpty) 'alpn': alpnList,
      },
      'wsSettings': <String, dynamic>{
        'path': normalizedPath,
        'headers': <String, String>{
          'Host': hostDomain,
        },
      },
      if (settings.fragmentEnabled)
        'sockopt': <String, dynamic>{
          'dialerProxy': 'fragment',
          'tcpNoDelay': true,
        },
    };

    final proxyOutbound = <String, dynamic>{
      'tag': 'proxy',
      'protocol': 'vless',
      'settings': <String, dynamic>{
        'vnext': <Map<String, dynamic>>[
          <String, dynamic>{
            'address': targetAddress,
            'port': targetPort,
            'users': <Map<String, dynamic>>[
              <String, dynamic>{
                'id': invite.uuid,
                'encryption': 'none',
              },
            ],
          },
        ],
      },
      'streamSettings': streamSettings,
      if (settings.muxEnabled)
        'mux': <String, dynamic>{
          'enabled': true,
          'concurrency': settings.muxConcurrency,
        },
    };

    final outbounds = <Map<String, dynamic>>[
      proxyOutbound,
      if (settings.fragmentEnabled)
        <String, dynamic>{
          'tag': 'fragment',
          'protocol': 'freedom',
          'settings': <String, dynamic>{
            'fragment': <String, dynamic>{
              'packets': settings.fragmentPackets,
              'length': settings.fragmentLength,
              'interval': settings.fragmentInterval,
            },
          },
          'streamSettings': <String, dynamic>{
            'sockopt': <String, dynamic>{
              'tcpNoDelay': true,
            },
          },
        },
      <String, dynamic>{
        'tag': 'direct',
        'protocol': 'freedom',
      },
      <String, dynamic>{
        'tag': 'block',
        'protocol': 'blackhole',
      },
    ];

    final dnsConfig = _buildGuestDns(settings);

    final rules = <Map<String, dynamic>>[
      // Route Xray's own internal DNS queries directly so resolving the tunnel domain
      // never deadlocks trying to send DoH/UDP DNS through outbounds[0] ('proxy').
      if (dnsConfig != null)
        <String, dynamic>{
          'type': 'field',
          'inboundTag': <String>['rs-guest-dns'],
          'outboundTag': 'direct',
        },
      if (settings.bypassLan)
        <String, dynamic>{
          'type': 'field',
          'ip': _lanCidrs,
          'outboundTag': 'direct',
        },
      <String, dynamic>{
        'type': 'field',
        'inboundTag': <String>['rs-local-in'],
        'outboundTag': 'proxy',
      },
    ];

    return <String, dynamic>{
      'log': <String, dynamic>{
        'loglevel': 'none', // Never write tunnel hostnames or peer info to logs
      },
      if (dnsConfig != null) 'dns': dnsConfig,
      'inbounds': <Map<String, dynamic>>[
        <String, dynamic>{
          'tag': 'rs-local-in',
          'listen': '127.0.0.1',
          'port': localMixedPort,
          'protocol': 'http',
          'sniffing': <String, dynamic>{
            'enabled': true,
            'destOverride': <String>['http', 'tls', 'quic'],
          },
        },
      ],
      'outbounds': outbounds,
      'routing': <String, dynamic>{
        'domainStrategy': 'IPIfNonMatch',
        'rules': rules,
      },
    };
  }

  static dynamic _resolveHostDnsServer(RemoteShareHostSettings settings) {
    final custom = settings.customDnsServer.trim();
    switch (settings.dnsStrategy) {
      case RemoteShareHostDnsStrategy.forceTcpDns:
        final ip = custom.startsWith('http') ? '1.1.1.1' : (custom.isEmpty ? '1.1.1.1' : custom);
        return 'tcp://$ip';
      case RemoteShareHostDnsStrategy.forceDoh:
        return custom.startsWith('https://') ? custom : 'https://1.1.1.1/dns-query';
      case RemoteShareHostDnsStrategy.autoFallback:
        if (custom.startsWith('https://')) return custom;
        if (custom.startsWith('tcp://')) return custom;
        return 'https://1.1.1.1/dns-query';
    }
  }

  static Map<String, dynamic>? _buildGuestDns(RemoteShareGuestSettings settings) {
    final custom = settings.customDns.trim();
    switch (settings.dnsMode) {
      case RemoteShareGuestDnsMode.system:
        return null;
      case RemoteShareGuestDnsMode.udp:
        final server = custom.startsWith('http') ? '1.1.1.1' : (custom.isEmpty ? '1.1.1.1' : custom);
        return <String, dynamic>{
          'tag': 'rs-guest-dns',
          'servers': <String>[server, '8.8.8.8'],
          'queryStrategy': 'UseIPv4',
        };
      case RemoteShareGuestDnsMode.doh:
        final doh = custom.startsWith('https://') ? custom : 'https://1.1.1.1/dns-query';
        return <String, dynamic>{
          'tag': 'rs-guest-dns',
          'servers': <String>[doh, 'https://dns.google/dns-query'],
          'queryStrategy': 'UseIPv4',
        };
    }
  }
}
