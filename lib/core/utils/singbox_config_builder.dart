import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/platform/platform_utils.dart';
import 'package:vless_vpn_app/domain/entities/connection_settings.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';

/// Builds sing-box JSON for a single selected VLESS or VMess outbound.
class SingBoxConfigBuilder {
  const SingBoxConfigBuilder();

  static const String vlessPrimaryTag = 'vless-primary';
  static const String vmessBackupTag = 'cloudflare-backup';

  static const String urlTestGroupTag = AppConstants.urlTestGroupTag;

  /// Hidden loopback mixed inbound so libbox creates command.sock on Android.
  static const String probeCommandInboundTag = 'probe-command';
  static const int probeCommandInboundPort = 10001;

  static const String _dnsDirectTag = 'dns-direct';
  static const String _dnsRemoteTag = 'dns-remote';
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
    ConnectionSettings connectionSettings = const ConnectionSettings(),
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
      ),
      'inbounds': _buildInbounds(isDesktop, connectionSettings),
      'outbounds': _buildOutbounds(
        server,
        connectionSettings,
        proxyTag: proxyTag,
      ),
      'route': _buildRoute(
        isDesktop: isDesktop,
        splitMode: splitMode,
        allowedApps: allowedApps,
        disallowedApps: disallowedApps,
        proxyTag: proxyTag,
      ),
    };
    return jsonEncode(config);
  }

  /// Batch urltest probe: all server outbounds + one urltest group.
  ///
  /// Includes a loopback-only mixed inbound so the native command server
  /// creates command.sock (required for urltest on Android).
  String buildBatchUrlTestProbeConfig(
    List<Server> servers, {
    required String testUrl,
    ConnectionSettings connectionSettings = const ConnectionSettings(),
  }) {
    final proxyTags = servers.map(proxyOutboundTag).toList();
    final outbounds = <Map<String, dynamic>>[
      ...servers.map(
        (s) => _buildProxyOutbound(s, connectionSettings),
      ),
      {
        'type': 'urltest',
        'tag': urlTestGroupTag,
        'outbounds': proxyTags,
        'url': testUrl,
        'interval': '1m',
        'idle_timeout': '0m',
      },
      {'type': 'direct', 'tag': 'direct'},
      {'type': 'block', 'tag': 'block'},
      {'type': 'dns', 'tag': 'dns-out'},
    ];

    final testHost = Uri.parse(testUrl).host;
    if (testHost.isEmpty) {
      throw ArgumentError('Invalid testUrl: $testUrl');
    }

    final config = {
      'log': {'level': 'warn', 'timestamp': true},
      'dns': _buildProbeDns(),
      'inbounds': [_buildProbeCommandInbound()],
      'outbounds': outbounds,
      'route': {
        'rules': [
          {
            'domain': [testHost],
            'outbound': urlTestGroupTag,
          },
        ],
        'final': 'direct',
      },
    };
    return jsonEncode(config);
  }

  static String proxyOutboundTag(Server server) => 'node-${server.id}';

  Map<String, dynamic> _buildProxyOutbound(
    Server server,
    ConnectionSettings settings,
  ) {
    final tag = proxyOutboundTag(server);
    if (server.isVmess) {
      return _buildVmessOutbound(server, tag: tag);
    }
    return _buildVlessOutbound(server, settings, tag: tag);
  }

  /// Lightweight probe DNS: Google DoH over direct (no fakeip, no per-node remote).
  Map<String, dynamic> _buildProbeDns() => {
        'servers': [
          {
            'tag': _dnsRemoteTag,
            'address': 'https://dns.google/dns-query',
            'detour': 'direct',
          },
        ],
      };

  Map<String, dynamic> _buildProbeCommandInbound() => {
        'type': 'mixed',
        'tag': probeCommandInboundTag,
        'listen': '127.0.0.1',
        'listen_port': probeCommandInboundPort,
      };

  String proxyTagFor(Server server) {
    return server.isVmess ? vmessBackupTag : vlessPrimaryTag;
  }

  String _proxyTagFor(Server server) => proxyTagFor(server);

  Map<String, dynamic> _buildDns(
    bool isDesktop,
    String splitMode,
    List<String> allowedApps,
    List<String> disallowedApps, {
    required String proxyTag,
  }) {
    final dns = {
      'servers': [
        {
          'tag': _dnsDirectTag,
          'address': '1.1.1.1',
          'detour': 'direct',
        },
        {
          'tag': _dnsRemoteTag,
          'address': 'remote',
          'detour': proxyTag,
        },
      ],
      'rules': [
        {
          'domain': _bootstrapDomains,
          'server': _dnsDirectTag,
        },
        {
          'outbound': 'any',
          'server': _dnsRemoteTag,
          'disable_cache': true,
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

  List<Map<String, dynamic>> _buildInbounds(
    bool isDesktop,
    ConnectionSettings settings,
  ) {
    final mtu = settings.mtu > 0 ? settings.mtu : AppConstants.tunMtu;
    return [
      {
        'type': 'tun',
        'tag': 'tun-in',
        'inet4_address': AppConstants.tunAddress,
        'inet6_address': AppConstants.tunAddress6,
        'mtu': mtu,
        'auto_route': true,
        'strict_route': true,
        'stack': isDesktop ? 'mixed' : 'gvisor',
        'sniff': true,
        'sniff_override_destination': false,
      },
    ];
  }

  List<Map<String, dynamic>> _buildOutbounds(
    Server server,
    ConnectionSettings settings, {
    required String proxyTag,
  }) {
    final utility = [
      {'type': 'direct', 'tag': 'direct'},
      {'type': 'block', 'tag': 'block'},
      {'type': 'dns', 'tag': 'dns-out'},
    ];

    if (server.isVmess) {
      return [
        _buildVmessOutbound(server, tag: proxyTag),
        ...utility,
      ];
    }

    return [
      _buildVlessOutbound(server, settings, tag: proxyTag),
      ...utility,
    ];
  }

  Map<String, dynamic> _buildVlessOutbound(
    Server server,
    ConnectionSettings settings, {
    required String tag,
  }) {
    final outbound = <String, dynamic>{
      'type': 'vless',
      'tag': tag,
      'server': server.address,
      'server_port': server.port,
      'uuid': server.uuid,
    };

    // Reality uses plain TCP; xtls-rprx-vision from Marzban links breaks the handshake.
    if (server.flow.isNotEmpty &&
        server.network != 'grpc' &&
        server.security != 'reality') {
      outbound['flow'] = server.flow;
    }

    if (server.security == 'reality' || server.security == 'tls') {
      outbound['tls'] = _buildVlessTls(server, settings);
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

  String _pickCloudflareCleanIp() {
    return _cloudflareCleanIps[Random().nextInt(_cloudflareCleanIps.length)];
  }

  Map<String, dynamic> _buildVlessTransport(Server server) {
    switch (server.network) {
      case 'grpc':
        return {
          'type': 'grpc',
          'service_name':
              server.serviceName.isNotEmpty ? server.serviceName : 'grpc',
          'idle_timeout': '15s',
          'ping_timeout': '15s',
        };
      default:
        return {};
    }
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
      default:
        return {};
    }
  }

  Map<String, dynamic> _buildVlessTls(
    Server server,
    ConnectionSettings settings,
  ) {
    final tls = <String, dynamic>{
      'enabled': true,
      'server_name': server.serverName,
      'insecure': false,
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
      };
    }

    if (settings.fragmentEnabled) {
      tls['fragment'] = true;
      tls['record_fragment'] = false;
    }

    return tls;
  }

  Map<String, dynamic> _buildVmessTls(Server server) {
    final serverName = server.serverName.isNotEmpty
        ? server.serverName
        : (server.wsHost.isNotEmpty ? server.wsHost : _vmessTransportHost);

    return {
      'enabled': true,
      'server_name': serverName,
      'insecure': false,
      'utls': {
        'enabled': false,
      },
    };
  }

  Map<String, dynamic> _buildRoute({
    required bool isDesktop,
    required String proxyTag,
    String splitMode = 'none',
    List<String> allowedApps = const [],
    List<String> disallowedApps = const [],
  }) {
    final rules = <Map<String, dynamic>>[
      {
        'protocol': 'dns',
        'outbound': 'dns-out',
      },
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
    ];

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
      'final': isDesktop && splitMode == 'include' ? 'direct' : proxyTag,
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
