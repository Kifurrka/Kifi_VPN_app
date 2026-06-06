import 'dart:convert';
import 'dart:io';

import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/platform/platform_utils.dart';
import 'package:vless_vpn_app/domain/entities/connection_settings.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';

/// Builds sing-box JSON for VLESS + gRPC + Reality.
///
/// Android uses native VpnService split tunneling; desktop platforms inject
/// `process_name` route rules with `find_process: true`.
class SingBoxConfigBuilder {
  const SingBoxConfigBuilder();

  String build(
    Server server, {
    String splitMode = 'none',
    List<String> allowedApps = const [],
    List<String> disallowedApps = const [],
    ConnectionSettings connectionSettings = const ConnectionSettings(),
  }) {
    final isDesktop = isDesktopVpn;
    final config = {
      'log': {'level': 'info', 'timestamp': true},
      'dns': _buildDns(isDesktop, splitMode, allowedApps, disallowedApps),
      'inbounds': _buildInbounds(isDesktop, connectionSettings),
      'outbounds': _buildOutbounds(server, connectionSettings),
      'route': _buildRoute(
        isDesktop: isDesktop,
        splitMode: splitMode,
        allowedApps: allowedApps,
        disallowedApps: disallowedApps,
      ),
    };
    return jsonEncode(config);
  }

  Map<String, dynamic> _buildDns(
    bool isDesktop,
    String splitMode,
    List<String> allowedApps,
    List<String> disallowedApps,
  ) {
    final dns = {
      'servers': [
        {
          'tag': 'dns-direct',
          'address': 'udp://223.5.5.5',
          'detour': 'direct',
        },
      ],
      'rules': [
        {
          'outbound': 'any',
          'server': 'dns-direct',
          'disable_cache': true,
        },
      ],
      'final': 'dns-direct',
      'strategy': 'prefer_ipv4',
      'independent_cache': true,
    };

    if (isDesktop) {
      final processRule = _buildProcessRule(
        splitMode: splitMode,
        allowedApps: allowedApps,
        disallowedApps: disallowedApps,
        outbound: 'dns-direct',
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
    // User MTU takes priority over the built-in default.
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
    ConnectionSettings settings,
  ) {
    return [
      _buildVlessOutbound(server, settings),
      {'type': 'direct', 'tag': 'direct'},
      {'type': 'block', 'tag': 'block'},
      {'type': 'dns', 'tag': 'dns-out'},
    ];
  }

  Map<String, dynamic> _buildVlessOutbound(
    Server server,
    ConnectionSettings settings,
  ) {
    final outbound = <String, dynamic>{
      'type': 'vless',
      'tag': 'proxy',
      'server': server.address,
      'server_port': server.port,
      'uuid': server.uuid,
    };

    if (server.flow.isNotEmpty && server.network != 'grpc') {
      outbound['flow'] = server.flow;
    }

    if (server.security == 'reality' || server.security == 'tls') {
      outbound['tls'] = _buildTls(server);
    }

    final transport = _buildTransport(server);
    if (transport.isNotEmpty) {
      outbound['transport'] = transport;
    }

    // Anti-DPI TLS fragmentation. The hiddify-sing-box fork understands the
    // `tls_fragment` dialer option, where `size` is the fragment packet length
    // and `sleep` is the inter-fragment interval. We map the user's
    // Length -> size and Interval -> sleep. This takes priority over defaults.
    if (settings.fragmentEnabled) {
      outbound['tls_fragment'] = {
        'enabled': true,
        'size': settings.fragmentLength,
        'sleep': settings.fragmentInterval,
      };
    }

    return outbound;
  }

  Map<String, dynamic> _buildTransport(Server server) {
    switch (server.network) {
      case 'grpc':
        return {
          'type': 'grpc',
          'service_name':
              server.serviceName.isNotEmpty ? server.serviceName : 'grpc',
          'idle_timeout': '15s',
          'ping_timeout': '15s',
        };
      case 'ws':
        return {'type': 'ws', 'path': '/'};
      default:
        return {};
    }
  }

  Map<String, dynamic> _buildTls(Server server) {
    final tls = <String, dynamic>{
      'enabled': true,
      'server_name': server.serverName,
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

    return tls;
  }

  Map<String, dynamic> _buildRoute({
    required bool isDesktop,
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
        outbound: splitMode == 'include' ? 'proxy' : 'direct',
      );
      if (splitRule != null) {
        rules.insert(0, splitRule);
      }
    }

    return {
      'rules': rules,
      'final': isDesktop && splitMode == 'include' ? 'direct' : 'proxy',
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
