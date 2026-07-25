import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/core/utils/singbox_config_builder.dart';

void main() {
  const builder = SingBoxConfigBuilder();

  Map<String, dynamic> decode(String raw) =>
      jsonDecode(raw) as Map<String, dynamic>;

  test('routes tun through olcRTC socks outbound (desktop)', () {
    final cfg = decode(builder.buildOlcrtc(
      socksPort: 10809,
      isDesktopOverride: true,
    ));

    final outbounds = (cfg['outbounds'] as List).cast<Map<String, dynamic>>();
    final socks = outbounds.firstWhere((o) => o['type'] == 'socks');
    expect(socks['server'], '127.0.0.1');
    expect(socks['server_port'], 10809);
    expect(socks['version'], '5');
    expect(socks['tag'], 'olcrtc-socks');

    final route = cfg['route'] as Map<String, dynamic>;
    expect(route['final'], 'olcrtc-socks');

    final inbounds = (cfg['inbounds'] as List).cast<Map<String, dynamic>>();
    expect(inbounds.single['type'], 'tun');
    // Desktop tun has no exclude_package.
    expect(inbounds.single.containsKey('exclude_package'), isFalse);
  });

  test('android tun excludes the app package', () {
    final cfg = decode(builder.buildOlcrtc(
      socksPort: 11000,
      isDesktopOverride: false,
    ));
    final tun = (cfg['inbounds'] as List).first as Map<String, dynamic>;
    expect(tun['type'], 'tun');
    expect(
      (tun['exclude_package'] as List).contains('com.vpnapp'),
      isTrue,
    );
    // No auto_detect_interface: the loopback SOCKS hop must not bind to a
    // physical interface (would fail with "no available network interface").
    expect(cfg['route'].containsKey('auto_detect_interface'), isFalse);
  });

  test('loopback and WB signalling bypass the tunnel', () {
    final cfg = decode(builder.buildOlcrtc(socksPort: 10809));
    final rules =
        (cfg['route']['rules'] as List).cast<Map<String, dynamic>>();

    final loopback = rules.firstWhere(
      (r) => (r['ip_cidr'] as List?)?.contains('127.0.0.0/8') ?? false,
    );
    expect(loopback['outbound'], 'direct');

    final wb = rules.firstWhere(
      (r) => (r['domain_suffix'] as List?)?.contains('wb.ru') ?? false,
    );
    expect(wb['outbound'], 'direct');
  });
}
