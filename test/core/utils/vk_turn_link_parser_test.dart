import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/errors/exceptions.dart';
import 'package:vless_vpn_app/core/utils/vk_turn_link_parser.dart';

void main() {
  const parser = VkTurnLinkParser();

  Map<String, dynamic> samplePayload() => {
        'server_ip': '88.218.122.81',
        'turn_port': 56000,
        'turn_mode': 'vk_link',
        'vk_link': 'https://vk.com/call/join/abc',
        'session_uuid': 'a1b2c3d4-e5f6-7890-abcd-ef1234567890',
        'wg_private_key': 'clientPrivateKeyBase64==',
        'wg_peer_public_key': 'serverPublicKeyBase64==',
        'wg_local_address': '10.0.0.2/32',
        'mtu': 1280,
        'stream_count': 4,
        'turn_udp': false,
        'turn_peer_type': 'proxy_v2',
      };

  String encodeLink(Map<String, dynamic> json, {String fragment = 'MyTunnel'}) {
    final b64 = base64Url.encode(utf8.encode(jsonEncode(json)));
    return '${AppConstants.vkTurnScheme}://$b64#$fragment';
  }

  group('VkTurnLinkParser', () {
    test('parses vk-turn link with WG fields', () {
      final link = encodeLink(samplePayload());
      expect(VkTurnLinkParser.isVkTurnLink(link), isTrue);

      final config = parser.parse(link);
      expect(config.serverAddress, '88.218.122.81');
      expect(config.wgPrivateKey, 'clientPrivateKeyBase64==');
      expect(config.wgPeerPublicKey, 'serverPublicKeyBase64==');
      expect(config.turnPort, 56000);
      expect(config.profileName, 'MyTunnel');
      expect(config.isWgProfile, isTrue);
      expect(config.bridgeV1, isFalse);
      expect(config.bridgeNoDtls, isFalse);
    });

    test('maps proxy_v1 to bridgeV1', () {
      final payload = samplePayload()..['turn_peer_type'] = 'proxy_v1';
      final config = parser.parse(encodeLink(payload));
      expect(config.bridgeV1, isTrue);
      expect(config.bridgeNoDtls, isFalse);
    });

    test('maps wireguard peer type to noDtls', () {
      final payload = samplePayload()..['turn_peer_type'] = 'wireguard';
      final config = parser.parse(encodeLink(payload));
      expect(config.bridgeNoDtls, isTrue);
    });

    test('parses optional dns server', () {
      final payload = samplePayload()..['dns'] = '9.9.9.9';
      final config = parser.parse(encodeLink(payload));
      expect(config.dnsServer, '9.9.9.9');
    });

    test('defaults dns to 1.1.1.1', () {
      final config = parser.parse(encodeLink(samplePayload()));
      expect(config.dnsServer, '1.1.1.1');
    });

    test('rejects missing wg_private_key', () {
      final payload = samplePayload()..remove('wg_private_key');
      expect(
        () => parser.parse(encodeLink(payload)),
        throwsA(isA<InvalidLinkException>()),
      );
    });

    test('rejects invalid base64 payload', () {
      const link = '${AppConstants.vkTurnScheme}://not-valid-base64!!!';
      expect(
        () => parser.parse(link),
        throwsA(isA<InvalidLinkException>()),
      );
    });

    test('rejects empty payload after scheme', () {
      const link = '${AppConstants.vkTurnScheme}://';
      expect(
        () => parser.parse(link),
        throwsA(isA<InvalidLinkException>()),
      );
    });
  });
}
