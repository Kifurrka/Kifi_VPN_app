import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/core/errors/exceptions.dart';
import 'package:vless_vpn_app/core/utils/vless_parser.dart';

void main() {
  const parser = VlessParser();

  group('VlessParser', () {
    const validLink =
        'vless://550e8400-e29b-41d4-a716-446655440000@example.com:443'
        '?security=reality&pbk=AbCdEfGhIjKlMnOpQrStUvWxYz0123456789='
        '&fp=chrome&sni=apple.com&sid=abc123&type=tcp#My%20Server';

    test('parses a valid vless:// link', () {
      final server = parser.parse(validLink);

      expect(server.uuid, '550e8400-e29b-41d4-a716-446655440000');
      expect(server.address, 'example.com');
      expect(server.port, 443);
      expect(server.security, 'reality');
      expect(server.publicKey, 'AbCdEfGhIjKlMnOpQrStUvWxYz0123456789=');
      expect(server.fingerprint, 'chrome');
      expect(server.serverName, 'apple.com');
      expect(server.shortId, 'abc123');
      expect(server.name, 'My Server');
      expect(server.network, 'tcp');
    });

    test('uses host:port as name when fragment is absent', () {
      const noFragment =
          'vless://uuid@host.com:8443?security=reality&pbk=key&sid=id';
      final server = parser.parse(noFragment);
      expect(server.name, 'host.com:8443');
    });

    test('throws InvalidLinkException for non-vless link', () {
      expect(
        () => parser.parse('https://example.com'),
        throwsA(isA<InvalidLinkException>()),
      );
    });

    test('throws InvalidLinkException for empty string', () {
      expect(
        () => parser.parse(''),
        throwsA(isA<InvalidLinkException>()),
      );
    });

    test('extractVlessFromDeepLink extracts encoded vless link', () {
      final deepLink = Uri.parse(
        'vpnapp://add?link=vless%3A%2F%2Fuuid%40host.com%3A443',
      );
      final extracted = parser.extractVlessFromDeepLink(deepLink);
      expect(extracted, 'vless://uuid@host.com:443');
    });

    test('extractVlessFromDeepLink returns null when link param missing', () {
      final deepLink = Uri.parse('vpnapp://add');
      expect(parser.extractVlessFromDeepLink(deepLink), isNull);
    });

    test('parses Marzban link when sid contains unencoded hash', () {
      const marzbanSidHash =
          'vless://7dd5f351-d949-412a-9af2-630a37323595@88.218.122.81:8447'
          '?security=reality&type=tcp&sni=link.springer.com&fp=chrome'
          '&pbk=S0CT2FtDjW_l0new8iQsWD_waVuhiyceEIDgGejy3io'
          '&sid=#%E2%89%BD%DC%AB%E2%89%BC%20Node#%E2%89%BD%DC%AB%E2%89%BC%20%28new%29';

      final server = parser.parse(marzbanSidHash);

      expect(server.shortId, isEmpty);
      expect(server.address, '88.218.122.81');
      expect(server.port, 8447);
      expect(server.name, contains('new'));
    });

    test('parses uppercase VLESS:// prefix', () {
      const upper =
          'VLESS://550e8400-e29b-41d4-a716-446655440000@example.com:443'
          '?security=reality&pbk=key&sid=abc#Test';
      final server = parser.parse(upper);
      expect(server.address, 'example.com');
      expect(server.name, 'Test');
    });

    const k1f1SubscriptionBody =
        'dmxlc3M6Ly8yMTJiOTBmYi0wOGE1LTQ0ZmYtODhkYy0zMzYyNmU3ODM3ODhAODguMjE4LjEyMi44MTo4NDQ3P3NlY3VyaXR5PXJlYWxpdHkmdHlwZT10Y3AmaGVhZGVyVHlwZT0mZmxvdz14dGxzLXJwcngtdmlzaW9uJnBhdGg9Jmhvc3Q9JnNuaT1saW5rLnNwcmluZ2VyLmNvbSZmcD1jaHJvbWUmcGJrPVMwQ1QyRnREaldfbDBuZXc4aVFzV0Rfd2FWdWhpeWNlRUlEZ0dlankzaW8mc2lkPSMlRTIlODklQkQlREMlQUIlRTIlODklQkMlMjAlMjh0Z18xMzg0MDQxNDU4XzE3ODA2NzUzNDclMjklMjAlNUJWTEVTUyUyMC0lMjB0Y3AlNUQ=';

    test('parses real k1f1 Marzban subscription VLESS link', () {
      final padded = k1f1SubscriptionBody.trim();
      final decoded = utf8.decode(base64.decode(padded));
      final link = decoded.trim();

      final server = parser.parse(link);

      expect(server.address, '88.218.122.81');
      expect(server.port, 8447);
      expect(server.security, 'reality');
      expect(server.network, 'tcp');
      expect(server.flow, isEmpty);
      expect(server.serverName, 'link.springer.com');
      expect(server.shortId, isEmpty);
      expect(server.name, contains('tg_1384041458_1780675347'));
      expect(server.name, contains('VLESS'));
    });

    test('does not drop server when fragment has malformed percent-encoding', () {
      const malformedFragment =
          'vless://550e8400-e29b-41d4-a716-446655440000@example.com:443'
          '?security=reality&pbk=key&sid=abc#Bad%ZZName';

      final server = parser.parse(malformedFragment);

      expect(server.address, 'example.com');
      expect(server.port, 443);
      expect(server.name, 'Bad%ZZName');
    });

    test('parses Marzban Reality TCP link with short_id and fragment name', () {
      const marzbanLink =
          'vless://7dd5f351-d949-412a-9af2-630a37323595@88.218.122.81:8447'
          '?security=reality&type=tcp&headerType=&path=&host='
          '&sni=link.springer.com&fp=chrome'
          '&pbk=S0CT2FtDjW_l0new8iQsWD_waVuhiyceEIDgGejy3io'
          '&sid=1a2b3c4d#%E2%89%BD%DC%AB%E2%89%BC%20%28new%29%20%5BVLESS%20-%20tcp%5D';

      final server = parser.parse(marzbanLink);

      expect(server.uuid, '7dd5f351-d949-412a-9af2-630a37323595');
      expect(server.address, '88.218.122.81');
      expect(server.port, 8447);
      expect(server.security, 'reality');
      expect(server.network, 'tcp');
      expect(server.serverName, 'link.springer.com');
      expect(server.publicKey, 'S0CT2FtDjW_l0new8iQsWD_waVuhiyceEIDgGejy3io');
      expect(server.shortId, '1a2b3c4d');
      expect(server.flow, isEmpty);
      expect(server.name, contains('new'));
      expect(server.name, contains('VLESS'));
    });

  });
}
