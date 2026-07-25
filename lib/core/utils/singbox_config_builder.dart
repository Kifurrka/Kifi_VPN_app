import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/platform/platform_utils.dart';
import 'package:vless_vpn_app/core/utils/xhttp_transport_extra.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';

/// Builds sing-box JSON for proxy outbounds (VLESS, VMess, Trojan, Hysteria2, TUIC).
class SingBoxConfigBuilder {
  const SingBoxConfigBuilder();

  static const String vlessPrimaryTag = 'vless-primary';
  static const String vmessBackupTag = 'cloudflare-backup';
  static const String vkTurnTunnelTag = 'vk-turn-tunnel';

  static const String urlTestGroupTag = AppConstants.urlTestGroupTag;

  /// Hidden loopback mixed inbound so libbox creates command.sock on Android.
  static const String probeCommandInboundTag = 'probe-command';
  static const int probeCommandInboundPort = 10001;

  static const String _dnsDirectTag = 'dns-direct';
  static const String _dnsRemoteTag = 'dns-remote';
  /// Concrete upstream for tunnel DNS — server hijacks 1.1.1.1 on :5353.
  static const String _tunnelDnsUpstream = '1.1.1.1';
  /// DoH via IP — avoids resolving the DoH hostname before the tunnel is ready.
  static const String _dohUpstream = 'https://1.1.1.1/dns-query';
  static const List<String> _bootstrapDomains = [
    'vpn.k1f1.xyz',
    'safe.k1f1.xyz',
  ];
  static const String _vmessTransportHost = 'safe.k1f1.xyz';

  static const List<String> _cloudflareCleanIps = [
    '104.16.132.229',
    '104.16.133.229',
    '172.67.73.4',
  ];
  static const int _vmessCleanPort = 2053;

  String build(
    Server server, {
    String splitMode = 'none',
    List<String> allowedApps = const [],
    List<String> disallowedApps = const [],
    List<String> turnBypassIps = const [],
    int? vkTurnProxyMtu,
    String? vkTurnProxyDns,
    String? vkTurnListenAddr,
    bool vkTurnBootstrap = false,
  }) {
    final isDesktop = isDesktopVpn;
    final proxyTag = _proxyTagFor(server);
    final config = {
      'log': {'level': 'info', 'timestamp': true},
      'dns': _buildDns(
        isDesktop,
        splitMode,
        allowedApps,
        disallowedApps,
        proxyTag: proxyTag,
        server: server,
        vkTurnProxyDns: vkTurnProxyDns,
        vkTurnBootstrap: vkTurnBootstrap,
      ),
      'inbounds': _buildInbounds(
        isDesktop,
        server: server,
        vkTurnProxyMtu: vkTurnProxyMtu,
      ),
      'outbounds': _buildOutbounds(
        server,
        proxyTag: proxyTag,
        vkTurnProxyMtu: vkTurnProxyMtu,
        vkTurnListenAddr: vkTurnListenAddr,
        vkTurnBootstrap: vkTurnBootstrap,
      ),
      'route': _buildRoute(
        isDesktop: isDesktop,
        splitMode: splitMode,
        allowedApps: allowedApps,
        disallowedApps: disallowedApps,
        proxyTag: proxyTag,
        server: server,
        turnBypassIps: turnBypassIps,
        vkTurnProxyDns: vkTurnProxyDns,
        vkTurnListenAddr: vkTurnListenAddr,
        vkTurnBootstrap: vkTurnBootstrap,
      ),
    };
    return jsonEncode(config);
  }

  /// Builds a sing-box config that routes the whole TUN through olcRTC's local
  /// SOCKS5 listener (`127.0.0.1:<socksPort>`), reusing sing-box as tun2socks.
  ///
  /// The olcRTC engine runs inside this app's process and keeps its own
  /// WebRTC/ICE sockets off the TUN via `exclude_package` (Android) — the same
  /// mechanism VK TURN uses — so those sockets are not looped back through the
  /// tunnel. Per-fd `protect()` (via OlcSetProtector on Android) is a secondary
  /// safety net on top of this.
  String buildOlcrtc({
    required int socksPort,
    String dns = '8.8.8.8',
    String socksHost = '127.0.0.1',
    bool? isDesktopOverride,
  }) {
    final isDesktop = isDesktopOverride ?? isDesktopVpn;
    const proxyTag = 'olcrtc-socks';

    final socksOutbound = <String, dynamic>{
      'type': 'socks',
      'tag': proxyTag,
      'server': socksHost,
      'server_port': socksPort,
      'version': '5',
      // olcRTC's SOCKS is TCP-only (like olcbox's `udp: 'tcp'`): tunnel UDP
      // over TCP so UDP flows and the handshake don't rely on UDP ASSOCIATE.
      'udp_over_tcp': true,
    };

    final config = <String, dynamic>{
      'log': {'level': 'warn', 'timestamp': true},
      // FakeIP, mirroring olcbox's hev `mapdns`: we never resolve domains
      // ourselves — sing-box answers app DNS with a synthetic IP from
      // 100.64.0.0/10, then hands the recovered DOMAIN to the SOCKS proxy so the
      // olcRTC engine resolves it (SOCKS5 domain CONNECT). No DNS traffic needs
      // to cross the TCP-only tunnel. WB domains resolve directly (off-tunnel).
      'dns': {
        'servers': [
          {'tag': 'dns-fakeip', 'address': 'fakeip'},
          {'tag': _dnsDirectTag, 'address': dns, 'detour': 'direct'},
        ],
        'rules': [
          {
            'domain_suffix': [..._wbDomainSuffixes],
            'server': _dnsDirectTag,
          },
          // Everything else is answered with a fake IP so the domain is sent to
          // the proxy. sing-box forbids fakeip as the default server, so it is
          // reached via this rule while `final` stays a real resolver.
          {
            'query_type': const ['A', 'AAAA'],
            'server': 'dns-fakeip',
          },
        ],
        'fakeip': {
          'enabled': true,
          'inet4_range': '100.64.0.0/10',
        },
        // The olcRTC TUN carries no IPv6, so only ever hand out A records.
        'strategy': 'ipv4_only',
        'final': _dnsDirectTag,
        'independent_cache': true,
      },
      // sing-box persists the fakeip domain↔IP map here; without it the domain
      // cannot be recovered when the connection to the fake IP arrives.
      'experimental': {
        'cache_file': {'enabled': true, 'store_fakeip': true},
      },
      'inbounds': [_buildOlcrtcTun(isDesktop)],
      'outbounds': [
        socksOutbound,
        {'type': 'direct', 'tag': 'direct'},
        {'type': 'block', 'tag': 'block'},
        {'type': 'dns', 'tag': 'dns-out'},
      ],
      'route': {
        'rules': [
          {'protocol': 'dns', 'outbound': 'dns-out'},
          // olcRTC SOCKS is TCP-only: block QUIC so browsers fall back to
          // TCP/HTTP2 instead of stalling on unreachable UDP:443.
          {'protocol': 'quic', 'outbound': 'block'},
          // Keep the loopback SOCKS hop and WB signalling off the tunnel.
          {'ip_cidr': const ['127.0.0.0/8'], 'outbound': 'direct'},
          {
            'domain_suffix': [..._wbDomainSuffixes],
            'outbound': 'direct',
          },
        ],
        'final': proxyTag,
        // No auto_detect_interface: the app (com.vpnapp) is excluded from the
        // TUN, so sing-box's own outbounds already egress off-tunnel, and the
        // SOCKS hop to 127.0.0.1 must go via loopback — binding it to the
        // physical interface fails with "no available network interface".
      },
    };
    return jsonEncode(config);
  }

  Map<String, dynamic> _buildOlcrtcTun(bool isDesktop) {
    if (!isDesktop) {
      // IPv4-only TUN; exclude this app (which hosts the olcRTC engine) so its
      // RTC/SOCKS sockets bypass the tunnel.
      return {
        'type': 'tun',
        'tag': 'tun-in',
        'address': [AppConstants.tunAddress],
        'mtu': AppConstants.tunMtu,
        'auto_route': true,
        'strict_route': true,
        'stack': 'gvisor',
        'sniff': true,
        'sniff_override_destination': false,
        'exclude_package': [_androidAppPackage],
      };
    }
    return {
      'type': 'tun',
      'tag': 'tun-in',
      'inet4_address': AppConstants.tunAddress,
      'inet6_address': AppConstants.tunAddress6,
      'mtu': AppConstants.tunMtu,
      'auto_route': true,
      'strict_route': true,
      'stack': 'mixed',
      'sniff': true,
      'sniff_override_destination': false,
    };
  }

  /// Single-server probe: mixed inbound routes all traffic through one outbound.
  String buildSingleOutboundProbeConfig(Server server) {
    final tag = proxyOutboundTag(server);
    final config = {
      'log': {'level': 'warn', 'timestamp': true},
      'dns': _buildBatchProbeDns([server]),
      'inbounds': [_buildProbeCommandInbound()],
      'outbounds': [
        _buildProxyOutbound(server),
        {'type': 'direct', 'tag': 'direct'},
        {'type': 'block', 'tag': 'block'},
        {'type': 'dns', 'tag': 'dns-out'},
      ],
      'route': {
        'rules': [
          {'protocol': 'dns', 'outbound': 'dns-out'},
        ],
        'final': tag,
      },
    };
    return jsonEncode(config);
  }

  /// JSON map for one proxy outbound (config inspector / debugging).
  Map<String, dynamic> buildOutboundMap(Server server) =>
      _buildProxyOutbound(server);

  /// Batch urltest probe: proxy outbounds + one urltest group.
  ///
  /// When [allowXhttp] is true, VLESS XHTTP servers are included (pilot path).
  String buildBatchUrlTestProbeConfig(
    List<Server> servers, {
    required String testUrl,
    bool allowXhttp = false,
  }) {
    final probeServers = allowXhttp
        ? servers.toList(growable: false)
        : servers
            .where((s) => !s.needsHeadProbeLatency)
            .toList(growable: false);
    if (probeServers.isEmpty) {
      throw ArgumentError('No servers eligible for batch urltest');
    }

    final proxyTags = probeServers.map(proxyOutboundTag).toList();
    final outbounds = <Map<String, dynamic>>[
      ...probeServers.map(_buildProxyOutbound),
      {
        'type': 'urltest',
        'tag': urlTestGroupTag,
        'outbounds': proxyTags,
        'url': testUrl,
        'interval': '1m',
        'idle_timeout': '0m',
        'tolerance': 1,
      },
      {'type': 'direct', 'tag': 'direct'},
      {'type': 'block', 'tag': 'block'},
      {'type': 'dns', 'tag': 'dns-out'},
    ];

    final config = {
      'log': {'level': 'warn', 'timestamp': true},
      'dns': _buildBatchProbeDns(probeServers),
      'inbounds': [_buildProbeCommandInbound()],
      'outbounds': outbounds,
      'route': {
        'rules': [
          {'protocol': 'dns', 'outbound': 'dns-out'},
        ],
        'final': 'direct',
      },
    };
    return jsonEncode(config);
  }

  static String proxyOutboundTag(Server server) => 'node-${server.id}';

  int _vkTurnProxyMtu(int? override) =>
      override ?? AppConstants.vkTurnProxyMtu;

  Map<String, dynamic> _buildProxyOutbound(
    Server server, {
    int? vkTurnProxyMtu,
  }) {
    final tag = proxyOutboundTag(server);
    return switch (server.protocol) {
      Server.protocolVless => _buildVlessOutbound(server, tag: tag),
      Server.protocolVmess => _buildVmessOutbound(server, tag: tag),
      Server.protocolTrojan => _buildTrojanOutbound(server, tag: tag),
      Server.protocolHysteria2 => _buildHysteria2Outbound(server, tag: tag),
      Server.protocolTuic => _buildTuicOutbound(server, tag: tag),
      Server.protocolVkTurnProxy => _buildVkTurnProxyOutbound(
          server,
          tag: tag,
          vkTurnProxyMtu: vkTurnProxyMtu,
        ),
      _ => throw UnsupportedError('Unsupported protocol: ${server.protocol}'),
    };
  }

  /// WireGuard outbound → local vk-turn-proxy UDP listener (single port).
  Map<String, dynamic> _buildVkTurnProxyOutbound(
    Server server, {
    required String tag,
    int? vkTurnProxyMtu,
    String? vkTurnListenAddr,
    int? serverPort,
  }) {
    final listenRaw = (vkTurnListenAddr?.trim().isNotEmpty ?? false)
        ? vkTurnListenAddr!.trim()
        : AppConstants.vkTurnProxyListenAddr;
    final listenHostPort = listenRaw.split(':');
    final listenHost = listenHostPort.first;
    final listenPort = serverPort ??
        int.parse(
          listenHostPort.length > 1
              ? listenHostPort[1].split('-').first
              : listenHostPort.last,
        );
    final localAddress = _normalizeWgLocalAddress(
      server.wsHost.isNotEmpty ? server.wsHost : '10.0.0.2/32',
    );

    return {
      'type': 'wireguard',
      'tag': tag,
      // /32 local_address + system_interface on Android tries to configure a
      // second TUN address and fails with "configure tun interface: cannot set address".
      'system_interface': false,
      // Dial local vk-turn-proxy UDP without re-entering the WG tunnel (loop-break).
      'detour': 'direct',
      'network_strategy': 'default',
      'domain_strategy': 'prefer_ipv4',
      'gso': false,
      'local_address': [localAddress],
      'private_key': server.password,
      'server': listenHost,
      'server_port': listenPort,
      'peer_public_key': server.publicKey,
      'mtu': _vkTurnProxyMtu(vkTurnProxyMtu),
    };
  }

  List<String> _vkTurnDnsResolverPinCidrs(String? customDns) {
    final cidrs = <String>[
      '1.1.1.1/32',
      '1.0.0.1/32',
      '8.8.8.8/32',
      '8.8.4.4/32',
      '77.88.8.8/32',
      '77.88.8.1/32',
    ];
    final custom = _parseIpHost(customDns ?? '');
    if (custom != null) {
      cidrs.add('$custom/32');
    }
    return cidrs;
  }

  String _normalizeWgLocalAddress(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '10.0.0.2/32';
    if (trimmed.contains('/')) return trimmed;
    return '$trimmed/32';
  }

  /// Probe DNS: direct resolvers first, DoH as secondary.
  Map<String, dynamic> _buildProbeDns() => {
        'servers': [
          {
            'tag': _dnsDirectTag,
            'address': '1.1.1.1',
            'detour': 'direct',
          },
          {
            'tag': 'dns-direct-2',
            'address': '8.8.8.8',
            'detour': 'direct',
          },
          {
            'tag': _dnsRemoteTag,
            'address': 'https://dns.google/dns-query',
            'detour': 'direct',
          },
        ],
        'final': _dnsDirectTag,
      };

  /// Batch probe DNS: resolve proxy bootstrap hostnames directly (matches VPN logic).
  Map<String, dynamic> _buildBatchProbeDns(List<Server> servers) {
    final bootstrapDomains = <String>{};
    for (final server in servers) {
      bootstrapDomains.addAll(_bootstrapDomainsFor(server));
    }

    final dns = _buildProbeDns();
    if (bootstrapDomains.isEmpty) return dns;

    return {
      ...dns,
      'rules': [
        {
          'domain': bootstrapDomains.toList(),
          'server': _dnsDirectTag,
        },
      ],
    };
  }

  Map<String, dynamic> _buildProbeCommandInbound() => {
        'type': 'mixed',
        'tag': probeCommandInboundTag,
        'listen': '127.0.0.1',
        'listen_port': probeCommandInboundPort,
      };

  String proxyTagFor(Server server) {
    if (server.isVkTurnProxy) return vkTurnTunnelTag;
    if (server.isVmess) return vmessBackupTag;
    return vlessPrimaryTag;
  }

  String _proxyTagFor(Server server) => proxyTagFor(server);

  Map<String, dynamic> _buildDns(
    bool isDesktop,
    String splitMode,
    List<String> allowedApps,
    List<String> disallowedApps, {
    required String proxyTag,
    required Server server,
    String? vkTurnProxyDns,
    bool vkTurnBootstrap = false,
  }) {
    if (server.isVkTurnProxy) {
      return _buildVkTurnProxyDns(
        vkTurnProxyDns ?? AppConstants.vkTurnProxyDefaultDns,
        vkTurnBootstrap: vkTurnBootstrap,
      );
    }

    final bootstrapDomains = _bootstrapDomainsFor(server);
    final dns = {
      'servers': [
        {
          'tag': _dnsDirectTag,
          'address': '1.1.1.1',
          'detour': 'direct',
        },
        _buildDnsRemoteServer(proxyTag, server),
      ],
      'rules': [
        {
          'domain': bootstrapDomains,
          'server': _dnsDirectTag,
        },
        {
          'outbound': 'any',
          'server': _dnsRemoteTag,
        },
      ],
      'final': _dnsRemoteTag,
      'strategy': 'prefer_ipv4',
      'independent_cache': true,
    };

    if (isDesktop) {
      final processRule = _buildProcessRule(
        splitMode: splitMode,
        allowedApps: allowedApps,
        disallowedApps: disallowedApps,
        outbound: _dnsRemoteTag,
      );
      if (processRule != null) {
        (dns['rules'] as List<Map<String, dynamic>>).insert(0, processRule);
      }
    }

    return dns;
  }

  /// VK TURN DNS: resolvers use detour wg-out-0; TUN DNS hits dns-out via route rule.
  Map<String, dynamic> _buildVkTurnProxyDns(
    String upstream, {
    bool vkTurnBootstrap = false,
  }) {
    final tunnelDetour =
        vkTurnBootstrap ? 'direct' : AppConstants.vkTurnWgOutboundTag(0);
    return {
        'servers': [
          {
            'tag': _dnsDirectTag,
            'address': upstream,
            'detour': tunnelDetour,
          },
          {
            'tag': 'dns-direct-2',
            'address': '8.8.8.8',
            'detour': tunnelDetour,
          },
          {
            'tag': 'dns-direct-yandex',
            'address': '77.88.8.8',
            'detour': tunnelDetour,
          },
        ],
        'rules': [
          {
            'domain_suffix': [
              ..._vkDomainSuffixes,
              ..._wbDomainSuffixes,
            ],
            'server': _dnsDirectTag,
          },
        ],
        'final': _dnsDirectTag,
        'strategy': 'prefer_ipv4',
        'independent_cache': true,
      };
  }

  Map<String, dynamic> _buildDnsRemoteServer(String proxyTag, Server server) {
    // QUIC-based outbounds need DoH through the proxy — plain UDP DNS often fails on TUN.
    if (server.network == 'xhttp' ||
        server.protocol == Server.protocolHysteria2 ||
        server.protocol == Server.protocolTuic) {
      return {
        'tag': _dnsRemoteTag,
        'address': _dohUpstream,
        'detour': proxyTag,
      };
    }
    return {
      'tag': _dnsRemoteTag,
      'address': _tunnelDnsUpstream,
      'detour': proxyTag,
    };
  }

  List<String> _bootstrapDomainsFor(Server server) {
    final domains = List<String>.from(_bootstrapDomains);
    for (final candidate in [server.serverName, server.address, server.wsHost]) {
      final trimmed = candidate.trim();
      if (trimmed.isEmpty || !_isDomainName(trimmed)) continue;
      if (!domains.contains(trimmed)) {
        domains.add(trimmed);
      }
    }
    return domains;
  }

  bool _isDomainName(String host) {
    try {
      InternetAddress(host);
      return false;
    } catch (_) {
      return true;
    }
  }

  /// Parses `host` or `host:port` into a literal IPv4/IPv6 address, if any.
  String? _parseIpHost(String address) {
    final trimmed = address.trim();
    if (trimmed.isEmpty) return null;

    final host = trimmed.contains(':') && !trimmed.startsWith('[')
        ? trimmed.split(':').first
        : trimmed;

    try {
      return InternetAddress(host).address;
    } catch (_) {
      return null;
    }
  }

  List<String> _vkTurnProxyDirectBypassCidrs(
    Server server,
    List<String> turnBypassIps, {
    String? dnsServer,
    String? vkTurnListenAddr,
    bool excludeDnsResolvers = false,
  }) {
    final cidrs = <String>{
      '127.0.0.1/32',
      '127.0.0.0/8',
    };

    final listenHost = _parseVkTurnListenHost(vkTurnListenAddr);
    if (listenHost != null && listenHost != '127.0.0.1') {
      cidrs.add('$listenHost/32');
    }

    final vpsIp = _parseIpHost(server.address);
    if (vpsIp != null) {
      cidrs.add('$vpsIp/32');
    }

    for (final raw in turnBypassIps) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) continue;
      cidrs.add(trimmed.contains('/') ? trimmed : '$trimmed/32');
    }

    if (!excludeDnsResolvers) {
      cidrs.addAll([
        '1.1.1.1/32',
        '1.0.0.1/32',
        '8.8.8.8/32',
        '8.8.4.4/32',
      ]);
      final customDns = _parseIpHost(dnsServer ?? '');
      if (customDns != null) {
        cidrs.add('$customDns/32');
      }
    }

    return cidrs.toList();
  }

  String? _parseVkTurnListenHost(String? vkTurnListenAddr) {
    final raw = (vkTurnListenAddr?.trim().isNotEmpty ?? false)
        ? vkTurnListenAddr!.trim()
        : AppConstants.vkTurnProxyListenAddr;
    final host = raw.split(':').first.trim();
    if (host.isEmpty || host == 'localhost') return '127.0.0.1';
    return _parseIpHost(host) ?? host;
  }

  List<Map<String, dynamic>> _buildInbounds(
    bool isDesktop, {
    Server? server,
    int? vkTurnProxyMtu,
  }) {
    // VK TURN TUN must match the carrying WG MTU; everything else uses the
    // stock TUN MTU.
    final mtu = (!isDesktop && server?.isVkTurnTunnel == true)
        ? _vkTurnProxyMtu(vkTurnProxyMtu)
        : AppConstants.tunMtu;

    if (!isDesktop && server?.isVkTurnTunnel == true) {
      // IPv4-only TUN for VK TURN — avoids Android IPv6 TUN setup edge cases.
      // exclude_package keeps the Go bridge + WebView captcha off the TUN fd.
      return [
        {
          'type': 'tun',
          'tag': 'tun-in',
          'address': [AppConstants.tunAddress],
          'mtu': mtu,
          'auto_route': true,
          'strict_route': true,
          'stack': 'gvisor',
          'sniff': true,
          'sniff_override_destination': false,
          'exclude_package': [
            _androidAppPackage,
            ..._vkPackages,
          ],
        },
      ];
    }

    return [
      {
        'type': 'tun',
        'tag': 'tun-in',
        'inet4_address': AppConstants.tunAddress,
        'inet6_address': AppConstants.tunAddress6,
        'mtu': mtu,
        'auto_route': true,
        'strict_route': true,
        'stack': 'mixed',
        'sniff': true,
        'sniff_override_destination': false,
      },
    ];
  }

  List<Map<String, dynamic>> _buildOutbounds(
    Server server, {
    required String proxyTag,
    int? vkTurnProxyMtu,
    String? vkTurnListenAddr,
    bool vkTurnBootstrap = false,
  }) {
    final utility = <Map<String, dynamic>>[
      {
        'type': 'direct',
        'tag': 'direct',
        if (server.isVkTurnTunnel) 'network_strategy': 'default',
      },
      {'type': 'block', 'tag': 'block'},
      {
        'type': 'dns',
        'tag': 'dns-out',
      },
    ];

    if (server.isVkTurnTunnel && vkTurnBootstrap) {
      return utility;
    }

    if (server.isVkTurnTunnel && !vkTurnBootstrap) {
      return [
        _buildVkTurnProxyOutbound(
          server,
          tag: AppConstants.vkTurnWgOutboundTag(0),
          vkTurnProxyMtu: vkTurnProxyMtu,
          vkTurnListenAddr: vkTurnListenAddr,
        ),
        ...utility,
      ];
    }

    final proxy = switch (server.protocol) {
      Server.protocolVless => _buildVlessOutbound(server, tag: proxyTag),
      Server.protocolVmess => _buildVmessOutbound(server, tag: proxyTag),
      Server.protocolTrojan => _buildTrojanOutbound(server, tag: proxyTag),
      Server.protocolHysteria2 =>
        _buildHysteria2Outbound(server, tag: proxyTag),
      Server.protocolTuic => _buildTuicOutbound(server, tag: proxyTag),
      Server.protocolVkTurnProxy =>
        _buildVkTurnProxyOutbound(
          server,
          tag: proxyTag,
          vkTurnProxyMtu: vkTurnProxyMtu,
          vkTurnListenAddr: vkTurnListenAddr,
        ),
      _ => throw UnsupportedError('Unsupported protocol: ${server.protocol}'),
    };

    return [proxy, ...utility];
  }

  Map<String, dynamic> _buildVlessOutbound(
    Server server, {
    required String tag,
  }) {
    final outbound = <String, dynamic>{
      'type': 'vless',
      'tag': tag,
      'server': server.address,
      'server_port': server.port,
      'uuid': server.uuid,
    };

    if (server.flow.isNotEmpty &&
        server.network != 'grpc' &&
        server.security != 'reality') {
      outbound['flow'] = server.flow;
    }

    if (server.security == 'reality' || server.security == 'tls') {
      outbound['tls'] = _buildVlessTls(server);
    }

    final transport = _buildVlessTransport(server);
    if (transport.isNotEmpty) {
      outbound['transport'] = transport;
    }

    return outbound;
  }

  Map<String, dynamic> _buildVmessOutbound(
    Server server, {
    required String tag,
  }) {
    final outbound = <String, dynamic>{
      'type': 'vmess',
      'tag': tag,
      'server': server.address.isNotEmpty
          ? server.address
          : _pickCloudflareCleanIp(),
      'server_port': server.port > 0 ? server.port : _vmessCleanPort,
      'uuid': server.uuid,
      'security': server.encryption.isNotEmpty ? server.encryption : 'auto',
      'alter_id': server.alterId,
    };

    final transport = _buildVmessTransport(server);
    if (transport.isNotEmpty) {
      outbound['transport'] = transport;
    }

    if (server.security == 'tls') {
      outbound['tls'] = _buildVmessTls(server);
    }

    return outbound;
  }

  Map<String, dynamic> _buildTrojanOutbound(
    Server server, {
    required String tag,
  }) {
    final outbound = <String, dynamic>{
      'type': 'trojan',
      'tag': tag,
      'server': server.address,
      'server_port': server.port,
      'password': server.password,
      'tls': {
        'enabled': true,
        'server_name': server.serverName.isNotEmpty
            ? server.serverName
            : server.address,
        'insecure': server.tlsInsecure,
      },
    };

    final transport = _buildTrojanTransport(server);
    if (transport.isNotEmpty) {
      outbound['transport'] = transport;
    }

    return outbound;
  }

  Map<String, dynamic> _buildHysteria2Outbound(
    Server server, {
    required String tag,
  }) {
    final outbound = <String, dynamic>{
      'type': 'hysteria2',
      'tag': tag,
      'server': server.address,
      'server_port': server.port,
      'password': server.password,
      'tls': {
        'enabled': true,
        'server_name': server.serverName.isNotEmpty
            ? server.serverName
            : server.address,
        'insecure': server.tlsInsecure,
      },
    };

    if (server.serverPorts.isNotEmpty) {
      outbound['server_ports'] = server.serverPorts
          .split(',')
          .map((p) => p.trim())
          .where((p) => p.isNotEmpty)
          .toList();
    }
    // Bandwidth only when the link declares it: any value here switches the
    // client to Brutal CC, which ignores loss and stalls uploads on lossy links.
    // Omitting both keeps BBR, which the server expects (ignoreClientBandwidth).
    if (server.upMbps > 0) {
      outbound['up_mbps'] = server.upMbps;
    }
    if (server.downMbps > 0) {
      outbound['down_mbps'] = server.downMbps;
    }

    if (server.obfsType.isNotEmpty && server.obfsPassword.isNotEmpty) {
      outbound['obfs'] = {
        'type': server.obfsType,
        'password': server.obfsPassword,
      };
    }

    final tls = outbound['tls'] as Map<String, dynamic>;
    if (server.pinSha256.isNotEmpty) {
      tls['pin_sha256'] = server.pinSha256;
    }
    final alpnList = _parseAlpnList(
      server.alpn.isNotEmpty ? server.alpn : 'h3',
    );
    if (alpnList.isNotEmpty) {
      tls['alpn'] = alpnList;
    }

    return outbound;
  }

  Map<String, dynamic> _buildTuicOutbound(
    Server server, {
    required String tag,
  }) {
    final alpnList = _parseAlpnList(
      server.alpn.isNotEmpty ? server.alpn : 'h3',
    );

    return {
      'type': 'tuic',
      'tag': tag,
      'server': server.address,
      'server_port': server.port,
      'uuid': server.uuid,
      'password': server.password,
      'congestion_control': server.congestionControl,
      'udp_relay_mode': server.udpOverStream ? 'stream' : 'native',
      'zero_rtt_handshake': server.zeroRttHandshake,
      'tls': {
        'enabled': true,
        'server_name': server.serverName.isNotEmpty
            ? server.serverName
            : server.address,
        'alpn': alpnList,
        'insecure': server.tlsInsecure,
      },
    };
  }

  String _pickCloudflareCleanIp() {
    return _cloudflareCleanIps[Random().nextInt(_cloudflareCleanIps.length)];
  }

  Map<String, dynamic> _buildVlessTransport(Server server) {
    switch (server.network) {
      case 'ws':
        return {
          'type': 'ws',
          'path': server.wsPath.isNotEmpty ? server.wsPath : '/',
          'headers': {
            'Host': server.wsHost.isNotEmpty ? server.wsHost : server.serverName,
          },
        };
      case 'http':
        return {
          'type': 'http',
          'host': [
            server.wsHost.isNotEmpty ? server.wsHost : server.serverName,
          ],
          'path': server.wsPath.isNotEmpty ? server.wsPath : '/',
          'method': 'GET',
        };
      case 'grpc':
        return {
          'type': 'grpc',
          'service_name':
              server.serviceName.isNotEmpty ? server.serviceName : 'grpc',
          'idle_timeout': '15s',
          'ping_timeout': '15s',
        };
      case 'xhttp':
        final transport = <String, dynamic>{
          'type': 'xhttp',
          'host': server.wsHost.isNotEmpty ? server.wsHost : server.serverName,
          'path': _normalizeXhttpPath(server.wsPath),
        };
        final mode = _resolveXhttpMode(server);
        if (mode.isNotEmpty) {
          transport['mode'] = mode;
        }
        return XhttpTransportExtra.apply(transport, server.xhttpExtra);
      default:
        return {};
    }
  }

  /// XHTTP auto: packet-up for upload-heavy traffic; stream-up when split CDN download.
  String _resolveXhttpMode(Server server) {
    final raw = server.xhttpMode.trim().toLowerCase();
    if (raw.isEmpty || raw == 'auto') {
      if (_xhttpHasDownloadSettings(server.xhttpExtra)) {
        return 'stream-up';
      }
      return 'packet-up';
    }
    return raw;
  }

  bool _xhttpHasDownloadSettings(String? rawExtra) {
    if (rawExtra == null || rawExtra.trim().isEmpty) return false;
    try {
      final decoded = jsonDecode(rawExtra);
      if (decoded is! Map) return false;
      return decoded['downloadSettings'] != null;
    } catch (_) {
      return false;
    }
  }

  /// Matches hiddify-sing-box GetNormalizedPath: ensure leading `/`.
  String _normalizeXhttpPath(String raw) {
    var path = raw.trim();
    if (path.isEmpty) return '/';
    if (!path.startsWith('/')) path = '/$path';
    return path;
  }

  Map<String, dynamic> _buildTrojanTransport(Server server) {
    if (server.network != 'ws') return {};
    return {
      'type': 'ws',
      'path': server.wsPath.isNotEmpty ? server.wsPath : '/',
      'headers': {
        'Host': server.wsHost.isNotEmpty ? server.wsHost : server.serverName,
      },
    };
  }

  Map<String, dynamic> _buildVmessTransport(Server server) {
    switch (server.network) {
      case 'ws':
        return {
          'type': 'ws',
          'path': server.wsPath.isNotEmpty ? server.wsPath : '/',
          'headers': {
            'Host': server.wsHost.isNotEmpty
                ? server.wsHost
                : _vmessTransportHost,
          },
        };
      case 'http':
      case 'h2':
        return {
          'type': 'http',
          'host': [
            server.wsHost.isNotEmpty ? server.wsHost : server.serverName,
          ],
          'path': server.wsPath.isNotEmpty ? server.wsPath : '/',
        };
      case 'grpc':
        return {
          'type': 'grpc',
          'service_name':
              server.serviceName.isNotEmpty ? server.serviceName : 'grpc',
        };
      default:
        return {};
    }
  }

  List<String> _vmessTlsAlpn(Server server) {
    switch (server.network) {
      case 'ws':
        return const ['http/1.1'];
      case 'http':
      case 'h2':
        return const ['h2', 'http/1.1'];
      case 'grpc':
        return const ['h2'];
      default:
        return const [];
    }
  }

  Map<String, dynamic> _buildVlessTls(Server server) {
    final tls = <String, dynamic>{
      'enabled': true,
      'server_name': server.serverName,
      'insecure': server.tlsInsecure,
    };

    if (server.fingerprint.isNotEmpty) {
      tls['utls'] = {
        'enabled': true,
        'fingerprint': server.fingerprint,
      };
    }

    if (server.security == 'reality') {
      tls['reality'] = {
        'enabled': true,
        'public_key': server.publicKey,
        'short_id': server.shortId,
        if (server.spiderX.isNotEmpty) 'spider_x': server.spiderX,
      };
    }

    final alpnFromLink = _parseAlpnList(server.alpn);
    if (alpnFromLink.isNotEmpty) {
      tls['alpn'] = alpnFromLink;
    } else if (server.network == 'ws') {
      tls['alpn'] = const ['http/1.1'];
    } else if (server.network == 'xhttp') {
      tls['alpn'] = const ['h2', 'http/1.1'];
    }

    return tls;
  }

  Map<String, dynamic> _buildVmessTls(Server server) {
    final serverName = server.serverName.isNotEmpty
        ? server.serverName
        : (server.wsHost.isNotEmpty ? server.wsHost : _vmessTransportHost);

    final tls = <String, dynamic>{
      'enabled': true,
      'server_name': serverName,
      'insecure': server.tlsInsecure,
    };

    final alpn = _vmessTlsAlpn(server);
    if (alpn.isNotEmpty) {
      tls['alpn'] = alpn;
    }

    if (server.fingerprint.isNotEmpty) {
      tls['utls'] = {
        'enabled': true,
        'fingerprint': server.fingerprint,
      };
    } else {
      tls['utls'] = {'enabled': false};
    }

    return tls;
  }

  List<String> _parseAlpnList(String csv) {
    return csv
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }

  /// VK / OK.ru package names that should bypass the tunnel when using the
  /// WebRTC bridge – the bridge itself depends on VK TURN servers.
  static const _vkPackages = [
    'com.vkontakte.android',
    'ru.max.messenger',
    'com.vk.im',
  ];

  /// This app's Android package — excluded from TUN at OS level when possible.
  static const _androidAppPackage = 'com.vpnapp';

  /// VK-related domains routed direct so in-app WebView auth (m.vk.com/login)
  /// and TURN handshakes bypass an inactive or misconfigured proxy outbound.
  static const _vkDomainSuffixes = [
    'vk.com',
    'vk.ru',
    'api.vk.ru',
    'login.vk.ru',
    'vkuserphoto.ru',
    'okcdn.ru',
    'calls.okcdn.ru',
  ];

  /// Wildberries endpoints used by the Go bridge in WB mode.
  static const _wbDomainSuffixes = [
    'wb.ru',
    'wildberries.ru',
  ];

  /// Public resolvers the Go bridge dials directly on Android (see engine.go).
  static const _bridgeSystemDnsBypassCidrs = [
    '1.1.1.1/32',
    '1.0.0.1/32',
    '8.8.8.8/32',
    '8.8.4.4/32',
    '77.88.8.8/32',
    '77.88.8.1/32',
  ];

  Map<String, dynamic> _buildRoute({
    required bool isDesktop,
    required String proxyTag,
    String splitMode = 'none',
    List<String> allowedApps = const [],
    List<String> disallowedApps = const [],
    Server? server,
    List<String> turnBypassIps = const [],
    String? vkTurnProxyDns,
    String? vkTurnListenAddr,
    bool vkTurnBootstrap = false,
  }) {
    final isVkTurnTunnel =
        !isDesktop && server?.isVkTurnTunnel == true;
    final rules = <Map<String, dynamic>>[];

    if (isVkTurnTunnel) {
      // VK TURN: bridge auth must leave sing-box before dns-out / WG catch-all.
      rules.add({
        'domain_suffix': [
          ..._vkDomainSuffixes,
          ..._wbDomainSuffixes,
        ],
        'outbound': 'direct',
      });
      // Bridge dials public resolvers directly only during bootstrap (direct final).
      // In full WG mode the same IPs are pinned to wg-out-0 for DNS — no duplicate rule.
      if (vkTurnBootstrap) {
        rules.add({
          'ip_cidr': List<String>.from(_bridgeSystemDnsBypassCidrs),
          'outbound': 'direct',
        });
      }
      rules.add({
        'ip_cidr': ['127.0.0.0/8'],
        'outbound': 'direct',
      });
      rules.add({
        'package_name': [_androidAppPackage, ..._vkPackages],
        'outbound': 'direct',
      });
      final bypassCidrs = _vkTurnProxyDirectBypassCidrs(
        server!,
        turnBypassIps,
        dnsServer: vkTurnProxyDns ?? AppConstants.vkTurnProxyDefaultDns,
        vkTurnListenAddr: vkTurnListenAddr,
        excludeDnsResolvers: !vkTurnBootstrap,
      );
      if (bypassCidrs.isNotEmpty) {
        rules.add({
          'ip_cidr': bypassCidrs,
          'outbound': 'direct',
        });
      }

      if (!vkTurnBootstrap) {
        rules.add({
          'protocol': 'dns',
          'outbound': 'dns-out',
        });
        rules.add({
          'ip_cidr': _vkTurnDnsResolverPinCidrs(vkTurnProxyDns),
          'outbound': AppConstants.vkTurnWgOutboundTag(0),
        });
      }
    } else if (!isDesktop) {
      rules.add({
        'domain_suffix': List<String>.from(_vkDomainSuffixes),
        'outbound': 'direct',
      });
    }

    if (!isVkTurnTunnel || vkTurnBootstrap) {
      rules.add({
        'protocol': 'dns',
        'outbound': 'dns-out',
      });
    }

    rules.addAll([
      {
        'ip_cidr': [
          '10.0.0.0/8',
          '127.0.0.0/8',
          '169.254.0.0/16',
          '172.16.0.0/12',
          '192.168.0.0/16',
          '224.0.0.0/4',
          '240.0.0.0/4',
        ],
        'outbound': 'direct',
      },
      {
        'ip_cidr': [
          '::/128',
          '::1/128',
          'fc00::/7',
          'fe80::/10',
        ],
        'outbound': 'direct',
      },
    ]);

    if (isDesktop) {
      final splitRule = _buildProcessRule(
        splitMode: splitMode,
        allowedApps: allowedApps,
        disallowedApps: disallowedApps,
        outbound: splitMode == 'include' ? proxyTag : 'direct',
      );
      if (splitRule != null) {
        rules.insert(0, splitRule);
      }
    }

    return {
      'rules': rules,
      'final': (server?.isVkTurnTunnel == true && vkTurnBootstrap) ||
              (isDesktop && splitMode == 'include')
          ? 'direct'
          : (server?.isVkTurnTunnel == true && !vkTurnBootstrap)
              ? AppConstants.vkTurnWgOutboundTag(0)
              : proxyTag,
      if (isVkTurnTunnel) 'override_android_vpn': true,
      if (isDesktop) ...{
        'auto_detect_interface': true,
        'find_process': true,
      },
    };
  }

  Map<String, dynamic>? _buildProcessRule({
    required String splitMode,
    required List<String> allowedApps,
    required List<String> disallowedApps,
    required String outbound,
  }) {
    final List<String> raw = switch (splitMode) {
      'include' => allowedApps,
      'exclude' => disallowedApps,
      _ => const [],
    };

    if (raw.isEmpty) return null;

    final processNames = raw.map(_normalizeProcessName).toSet().toList();
    return {
      'process_name': processNames,
      'outbound': outbound,
    };
  }

  String _normalizeProcessName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return trimmed;

    if (Platform.isWindows) {
      final lower = trimmed.toLowerCase();
      return lower.endsWith('.exe') ? lower : '$lower.exe';
    }

    var normalized = trimmed;
    if (normalized.toLowerCase().endsWith('.app')) {
      normalized = normalized.substring(0, normalized.length - 4);
    }
    return normalized;
  }
}
