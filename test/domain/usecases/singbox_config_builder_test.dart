import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/core/utils/singbox_config_builder.dart';
import 'package:vless_vpn_app/domain/entities/connection_settings.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';

void main() {
  const builder = SingBoxConfigBuilder();

  final testServer = Server(
    id: 'test-id',
    name: 'Test Server',
    address: 'example.com',
    port: 443,
    uuid: '550e8400-e29b-41d4-a716-446655440000',
    flow: 'xtls-rprx-vision',
    security: 'reality',
    publicKey: 'testPublicKey123',
    shortId: 'abc123',
    fingerprint: 'chrome',
    serverName: 'apple.com',
    network: 'tcp',
  );

  group('SingBoxConfigBuilder', () {
    test('generates valid JSON', () {
      final json = builder.build(testServer);
      expect(() => jsonDecode(json), returnsNormally);
    });

    test('config contains vless outbound', () {
      final json = builder.build(testServer);
      final map = jsonDecode(json) as Map<String, dynamic>;
      final outbounds = map['outbounds'] as List;
      final vless = outbounds.firstWhere((o) => o['type'] == 'vless');

      expect(vless['server'], 'example.com');
      expect(vless['server_port'], 443);
      expect(vless['uuid'], '550e8400-e29b-41d4-a716-446655440000');
      expect(vless['flow'], 'xtls-rprx-vision');
    });

    test('config contains reality TLS settings', () {
      final json = builder.build(testServer);
      final map = jsonDecode(json) as Map<String, dynamic>;
      final outbounds = map['outbounds'] as List;
      final vless = outbounds.firstWhere((o) => o['type'] == 'vless');
      final tls = vless['tls'] as Map<String, dynamic>;
      final reality = tls['reality'] as Map<String, dynamic>;

      expect(tls['enabled'], isTrue);
      expect(tls['server_name'], 'apple.com');
      expect(reality['public_key'], 'testPublicKey123');
      expect(reality['short_id'], 'abc123');
    });

    test('config contains TUN inbound', () {
      final json = builder.build(testServer);
      final map = jsonDecode(json) as Map<String, dynamic>;
      final inbounds = map['inbounds'] as List;
      final tun = inbounds.firstWhere((i) => i['type'] == 'tun');

      expect(tun['auto_route'], isTrue);
    });

    test('applies custom MTU from connection settings', () {
      final json = builder.build(
        testServer,
        connectionSettings: const ConnectionSettings(mtu: 1300),
      );
      final map = jsonDecode(json) as Map<String, dynamic>;
      final tun = (map['inbounds'] as List).firstWhere((i) => i['type'] == 'tun');

      expect(tun['mtu'], 1300);
    });

    test('omits tls_fragment when fragment disabled', () {
      final json = builder.build(testServer);
      final map = jsonDecode(json) as Map<String, dynamic>;
      final vless =
          (map['outbounds'] as List).firstWhere((o) => o['type'] == 'vless');

      expect(vless.containsKey('tls_fragment'), isFalse);
    });

    test('injects tls_fragment when fragment enabled', () {
      final json = builder.build(
        testServer,
        connectionSettings: const ConnectionSettings(
          fragmentEnabled: true,
          fragmentLength: '15-30',
          fragmentInterval: '5-10',
        ),
      );
      final map = jsonDecode(json) as Map<String, dynamic>;
      final vless =
          (map['outbounds'] as List).firstWhere((o) => o['type'] == 'vless');
      final fragment = vless['tls_fragment'] as Map<String, dynamic>;

      expect(fragment['enabled'], isTrue);
      expect(fragment['size'], '15-30');
      expect(fragment['sleep'], '5-10');
    });
  });
}
