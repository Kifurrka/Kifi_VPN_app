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

    test('parses VLESS WS path and host', () {
      const wsLink =
          'vless://uuid@host.com:443?security=tls&type=ws&path=/ws&host=ws.host#WS';
      final server = parser.parse(wsLink);
      expect(server.network, 'ws');
      expect(server.wsPath, '/ws');
      expect(server.wsHost, 'ws.host');
      expect(server.security, 'tls');
    });

    test('infers TLS when type=ws without explicit security', () {
      const wsLink =
          'vless://uuid@1.2.3.4:443?encryption=none&type=ws'
          '&host=cdn.example.com&sni=cdn.example.com&path=/ws';
      final server = parser.parse(wsLink);
      expect(server.security, 'tls');
      expect(server.network, 'ws');
      expect(server.serverName, 'cdn.example.com');
    });

    test('parses XHTTP Reality link with path, host, and mode', () {
      const xhttpLink =
          'vless://550e8400-e29b-41d4-a716-446655440000@example.com:443'
          '?security=reality&type=xhttp&pbk=testKey&fp=chrome'
          '&sni=apple.com&sid=abc123&path=/api&host=cdn.example.com'
          '&mode=auto#XHTTP%20Reality';

      final server = parser.parse(xhttpLink);

      expect(VlessParser.isXhttpLink(xhttpLink), isTrue);
      expect(server.network, 'xhttp');
      expect(server.security, 'reality');
      expect(server.wsPath, '/api');
      expect(server.wsHost, 'cdn.example.com');
      expect(server.xhttpMode, 'auto');
      expect(server.flow, isEmpty);
      expect(server.name, 'XHTTP Reality');
    });

    test('parses XHTTP extra JSON from share link', () {
      const extra = '{"scMaxEachPostBytes":"1000000","xmux":{"maxConcurrency":4}}';
      final link =
          'vless://550e8400-e29b-41d4-a716-446655440000@example.com:443'
          '?security=reality&type=xhttp&pbk=testKey&sid=abc'
          '&extra=${Uri.encodeComponent(extra)}#XHTTP';

      final server = parser.parse(link);
      expect(server.xhttpExtra, extra);
    });

    test('normalizes splithttp to xhttp', () {
      const splitLink =
          'vless://uuid@host.com:443?security=reality&type=splithttp'
          '&pbk=key&sid=abc&path=/x#Split';
      final server = parser.parse(splitLink);

      expect(server.network, 'xhttp');
      expect(VlessParser.isXhttpLink(splitLink), isTrue);
    });

    test('detects xhttp from headerType when type is tcp', () {
      const link =
          'vless://uuid@host.com:443?security=reality&type=tcp&headerType=xhttp'
          '&pbk=key&sid=abc&path=/api&mode=auto#XHTTP';
      final server = parser.parse(link);

      expect(server.network, 'xhttp');
      expect(server.xhttpMode, 'auto');
      expect(VlessParser.isXhttpLink(link), isTrue);
    });

    test('parses unbracketed IPv6 authority', () {
      const ipv6Link =
          'vless://uuid@2001:db8::1:443?security=reality&pbk=key&sid=abc';
      final server = parser.parse(ipv6Link);
      expect(server.address, '2001:db8::1');
      expect(server.port, 443);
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
