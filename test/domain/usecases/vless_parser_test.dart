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
  });
}
