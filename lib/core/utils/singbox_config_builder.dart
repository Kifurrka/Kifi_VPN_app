import 'dart:convert';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';

/// Builds a sing-box JSON configuration for VLESS + gRPC + Reality under
/// Hiddify-Core.
///
/// ── Transport ──────────────────────────────────────────────────────────────
/// The Marzban server uses VLESS + gRPC + Reality.  Key rules:
///   • network == 'grpc'  → add transport{type:grpc, service_name, timeouts}
///   • flow MUST be empty for gRPC (xtls-rprx-vision is TCP-only)
///   • network == 'tcp'   → no transport block; flow may be set
///
/// ── IPv6 (critical) ────────────────────────────────────────────────────────
/// Modern apps (AyuGram, WhatsApp, Telegram) prefer IPv6.  Without an IPv6
/// TUN address and the ::/0 default route, ALL IPv6 traffic is silently
/// dropped by strict_route, causing apps to endlessly retry → the connection
/// owner spam seen in Logcat.
///
///   inet4_address  172.19.0.1/30          → IPv4 TUN
///   inet6_address  fdfe:dcba:9876::1/126  → IPv6 TUN (critical!)
///
/// ── DNS ────────────────────────────────────────────────────────────────────
/// All DNS uses dns-direct (223.5.5.5 UDP via physical interface).
/// DNS-over-proxy is unreliable: DoT conflicts with gRPC/XTLS, UDP frames
/// break, TCP connections drop after first reply.
///
/// ── Route rules ────────────────────────────────────────────────────────────
/// 1. DNS traffic  → dns-out  (intercepted by the DNS engine)
/// 2. Private IPv4 CIDRs → direct
/// 3. Private IPv6 CIDRs → direct
/// 4. Everything else → proxy
///
/// auto_detect_interface is NOT used — see _buildRoute() for explanation.
///
/// ── TUN ────────────────────────────────────────────────────────────────────
/// strict_route: true  ensures Android routes ALL packets through the TUN fd.
/// stack: gvisor       userspace TCP/IP stack; required for reliable DNS sniff
///                     on Android 14+ (kernel stack drops UDP reassembly).
class SingBoxConfigBuilder {
  const SingBoxConfigBuilder();

  String build(Server server) {
    final config = {
      'log': {'level': 'info', 'timestamp': true},
      'dns': _buildDns(),
      'inbounds': _buildInbounds(),
      'outbounds': _buildOutbounds(server),
      'route': _buildRoute(),
    };
    return jsonEncode(config);
  }

  // ── DNS ───────────────────────────────────────────────────────────────────

  Map<String, dynamic> _buildDns() {
    return {
      'servers': [
        {
          // Bootstrap DNS — plain UDP/53, bypasses the tunnel (detour: direct).
          // Used via the "outbound: any" rule so the proxy outbound itself can
          // resolve its server hostname without routing through the tunnel.
          'tag': 'dns-direct',
          'address': 'udp://223.5.5.5',
          'detour': 'direct',
        },
      ],
      // DNS routing rules (evaluated in order).
      // Rule 1 — Bootstrap: any outbound resolving a hostname (e.g. the VLESS
      //           server itself) uses dns-direct so there's no chicken-and-egg
      //           problem at startup.
      //
      // final: 'dns-direct' — ALL other app DNS (Google, Telegram, etc.) also
      //   uses dns-direct (223.5.5.5 UDP via the physical interface).  We do NOT
      //   route DNS through the VLESS proxy because:
      //     • DoT (tls://)  → "first record does not look like TLS" (Vision TLS-in-TLS conflict)
      //     • UDP (udp://)  → "unexpected frame: 0" (VLESS UDP framing incompatibility)
      //     • TCP (tcp://)  → "unexpected EOF" (server closes after 1st reply;
      //                        sing-box reuses the connection and gets EOF)
      //   Using dns-direct keeps DNS reliable.  All non-DNS app traffic still
      //   routes through the VLESS proxy via route.final = proxy.
      'rules': [
        {
          'outbound': 'any',
          'server': 'dns-direct',
          'disable_cache': true,
        },
      ],
      'final': 'dns-direct',
      'strategy': 'prefer_ipv4',
      // independent_cache: true prevents cache-racing when many DNS queries
      // arrive simultaneously (e.g. apps retrying in a loop).
      'independent_cache': true,
    };
  }

  // ── Inbounds ──────────────────────────────────────────────────────────────

  List<Map<String, dynamic>> _buildInbounds() {
    return [
      {
        'type': 'tun',
        'tag': 'tun-in',
        // IPv4 TUN address (must match what openTun() addAddress() sets).
        'inet4_address': AppConstants.tunAddress,   // '172.19.0.1/30'
        // IPv6 TUN address — REQUIRED for apps that prefer IPv6 (AyuGram,
        // WhatsApp, Telegram).  Without it, strict_route drops all IPv6
        // traffic and apps enter an infinite retry loop.
        'inet6_address': AppConstants.tunAddress6,  // 'fdfe:dcba:9876::1/126'
        'mtu': AppConstants.tunMtu,                 // 9000
        // auto_route: true → core tells openTun() to add 0.0.0.0/0 and ::/0.
        'auto_route': true,
        // strict_route: true → forces ALL traffic through TUN on Android.
        'strict_route': true,
        // gvisor: userspace TCP/IP stack required for reliable DNS packet
        // interception on Android 14+ (kernel stack silently drops UDP
        // reassembly before the sniff layer sees it).
        'stack': 'gvisor',
        'sniff': true,
        'sniff_override_destination': false,
      },
    ];
  }

  // ── Outbounds ─────────────────────────────────────────────────────────────

  List<Map<String, dynamic>> _buildOutbounds(Server server) {
    return [
      _buildVlessOutbound(server),
      {'type': 'direct', 'tag': 'direct'},
      {'type': 'block',  'tag': 'block'},
      {'type': 'dns',    'tag': 'dns-out'},
    ];
  }

  Map<String, dynamic> _buildVlessOutbound(Server server) {
    final outbound = <String, dynamic>{
      'type': 'vless',
      'tag': 'proxy',
      'server': server.address,
      'server_port': server.port,
      'uuid': server.uuid,
    };

    // flow is only valid for TCP+XTLS-Vision.
    // For gRPC (and any other transport) it must be omitted entirely.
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

    return outbound;
  }

  /// Returns the transport block for the given server network type.
  /// Returns an empty map for plain TCP (no transport block needed).
  Map<String, dynamic> _buildTransport(Server server) {
    switch (server.network) {
      case 'grpc':
        return {
          'type': 'grpc',
          'service_name': server.serviceName.isNotEmpty
              ? server.serviceName
              : 'grpc',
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

  // ── Route ─────────────────────────────────────────────────────────────────

  Map<String, dynamic> _buildRoute() {
    return {
      'rules': [
        // 1. Intercept ALL DNS packets — sing-box handles them internally.
        //    This rule must come first so it takes priority over ip_cidr.
        {
          'protocol': 'dns',
          'outbound': 'dns-out',
        },

        // 2. Private / reserved IPv4 address spaces → bypass the tunnel.
        //    Without this, LAN and Android system services try to route
        //    through the proxy and fail.
        {
          'ip_cidr': [
            '10.0.0.0/8',        // Private class A
            '127.0.0.0/8',       // Loopback
            '169.254.0.0/16',    // Link-local (DHCP, mDNS)
            '172.16.0.0/12',     // Private class B (includes TUN 172.19.x.x)
            '192.168.0.0/16',    // Private class C
            '224.0.0.0/4',       // Multicast
            '240.0.0.0/4',       // Reserved
          ],
          'outbound': 'direct',
        },

        // 3. Private / reserved IPv6 address spaces → bypass the tunnel.
        //    Required after adding inet6_address to the TUN so that ULA and
        //    link-local addresses (used for mDNS, NDP, etc.) aren't proxied.
        {
          'ip_cidr': [
            '::/128',      // Unspecified
            '::1/128',     // Loopback
            'fc00::/7',    // ULA (includes TUN fdfe:dcba:9876::/126)
            'fe80::/10',   // Link-local (NDP, mDNS)
          ],
          'outbound': 'direct',
        },
      ],

      // Everything else (public IPv4 + IPv6 internet) → proxy.
      'final': 'proxy',

      // NOTE: auto_detect_interface is intentionally NOT set here.
      //
      // When auto_detect_interface=true the Go core calls getInterfaces() to
      // explicitly bind each outgoing socket to a specific network interface.
      // Our getInterfaces() returns an empty iterator → the core finds no
      // interface and fails every connection with "no available network
      // interface".
      //
      // We do NOT need explicit interface binding because SingBoxVpnService
      // calls builder.addDisallowedApplication(packageName) inside openTun().
      // That Android-VPN-level exclusion makes ALL sockets originating from
      // com.vpnapp bypass the TUN automatically, so direct/proxy outbound
      // sockets go through the physical interface without any extra work.
    };
  }
}
