import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/core/utils/subscription_fetcher.dart';
import 'package:vless_vpn_app/core/utils/vless_parser.dart';

void main() {
  const parser = VlessParser();

  const k1f1SubscriptionUrl =
      'https://vpn.k1f1.xyz/sub/dGdfMTM4NDA0MTQ1OF8xNzgwNjc1MzQ3LDE3ODA2NzUzNDgi15Jizlb9F';

  // Body returned by the k1f1 Marzban subscription endpoint.
  const k1f1SubscriptionBody =
      'dmxlc3M6Ly8yMTJiOTBmYi0wOGE1LTQ0ZmYtODhkYy0zMzYyNmU3ODM3ODhAODguMjE4LjEyMi44MTo4NDQ3P3NlY3VyaXR5PXJlYWxpdHkmdHlwZT10Y3AmaGVhZGVyVHlwZT0mZmxvdz14dGxzLXJwcngtdmlzaW9uJnBhdGg9Jmhvc3Q9JnNuaT1saW5rLnNwcmluZ2VyLmNvbSZmcD1jaHJvbWUmcGJrPVMwQ1QyRnREaldfbDBuZXc4aVFzV0Rfd2FWdWhpeWNlRUlEZ0dlankzaW8mc2lkPSMlRTIlODklQkQlREMlQUIlRTIlODklQkMlMjAlMjh0Z18xMzg0MDQxNDU4XzE3ODA2NzUzNDclMjklMjAlNUJWTEVTUyUyMC0lMjB0Y3AlNUQ=';

  List<String> decodeSubscriptionBody(String body) {
    final trimmed = body.trim();
    String padded = trimmed.replaceAll('\n', '').replaceAll('\r', '');
    while (padded.length % 4 != 0) {
      padded += '=';
    }
    final decoded = utf8.decode(base64.decode(padded));
    return decoded
        .split(RegExp(r'[\r\n]+'))
        .where((l) => l.isNotEmpty)
        .toList();
  }

  group('SubscriptionFetcher', () {
    test('recognises k1f1 https subscription URL', () {
      expect(SubscriptionFetcher.isSubscriptionUrl(k1f1SubscriptionUrl), isTrue);
      expect(
        SubscriptionFetcher.isSubscriptionUrl('  $k1f1SubscriptionUrl  '),
        isTrue,
      );
    });

    test('decodes k1f1 base64 subscription body', () {
      final lines = decodeSubscriptionBody(k1f1SubscriptionBody);
      expect(lines, hasLength(1));
      expect(lines.first, startsWith('vless://'));
    });

    test('parses vless link from k1f1 subscription', () {
      final lines = decodeSubscriptionBody(k1f1SubscriptionBody);
      final server = parser.parse(lines.first);

      expect(server.address, '88.218.122.81');
      expect(server.port, 8447);
      expect(server.security, 'reality');
      expect(server.network, 'tcp');
      expect(server.flow, 'xtls-rprx-vision');
      expect(server.serverName, 'link.springer.com');
      expect(server.fingerprint, 'chrome');
      expect(server.publicKey, isNotEmpty);
      // Marzban puts the display name in the URI fragment: sid=#<name>
      expect(server.shortId, isEmpty);
      expect(server.name, contains('VLESS'));
      expect(server.name, contains('tg_1384041458_1780675347'));
    });
  });
}
