import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/core/errors/exceptions.dart';
import 'package:vless_vpn_app/core/utils/proxy_link_parser.dart';
import 'package:vless_vpn_app/core/utils/subscription_fetcher.dart';
import 'package:vless_vpn_app/core/utils/vless_parser.dart';
import 'package:vless_vpn_app/core/utils/vmess_parser.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';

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
      expect(server.flow, isEmpty);
      expect(server.serverName, 'link.springer.com');
      expect(server.fingerprint, 'chrome');
      expect(server.publicKey, isNotEmpty);
      // Marzban puts the display name in the URI fragment: sid=#<name>
      expect(server.shortId, isEmpty);
      expect(server.name, contains('VLESS'));
      expect(server.name, contains('tg_1384041458_1780675347'));
    });

    test('parses mixed vless + vmess subscription body', () {
      final vmessJson = {
        'v': '2',
        'ps': 'VMess Node',
        'add': 'vmess.host',
        'port': '443',
        'id': '550e8400-e29b-41d4-a716-446655440099',
        'aid': '0',
        'scy': 'auto',
        'net': 'ws',
        'path': '/',
        'tls': 'tls',
        'sni': 'vmess.host',
      };
      final vmessLine =
          'vmess://${base64.encode(utf8.encode(jsonEncode(vmessJson)))}';
      final vlessLine = decodeSubscriptionBody(k1f1SubscriptionBody).first;
      final mixedBody = base64.encode(utf8.encode('$vlessLine\n$vmessLine'));

      final lines = decodeSubscriptionBody(mixedBody);
      expect(lines, hasLength(2));

      final servers = <Server>[];
      for (final line in lines) {
        final trimmed = line.trim();
        final lower = trimmed.toLowerCase();
        if (lower.startsWith('vless://')) {
          servers.add(parser.parse(trimmed));
        } else if (lower.startsWith('vmess://')) {
          servers.add(const VmessParser().parse(trimmed));
        }
      }

      expect(servers, hasLength(2));
      expect(servers.where((s) => s.isVless), hasLength(1));
      expect(servers.where((s) => s.isVmess), hasLength(1));
      expect(servers.last.address, 'vmess.host');
    });

    Dio dioWithBody(String body) {
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            handler.resolve(
              Response<String>(
                requestOptions: options,
                data: body,
                statusCode: 200,
              ),
            );
          },
        ),
      );
      return dio;
    }

    test('fetchWithStats imports xhttp and counts unknown skips', () async {
      final vlessLine = decodeSubscriptionBody(k1f1SubscriptionBody).first;
      const xhttpLine =
          'vless://uuid@host:443?security=reality&type=xhttp&pbk=key&sid=abc#xhttp';
      const unknownLine = 'ss://method:pass@host:8388#ss';
      final body = base64.encode(
        utf8.encode('$vlessLine\n$xhttpLine\n$unknownLine'),
      );

      final fetcher = SubscriptionFetcher(dio: dioWithBody(body));
      final result =
          await fetcher.fetchWithStats('https://example.com/sub');

      expect(result.servers, hasLength(2));
      expect(result.servers.any((s) => s.network == 'xhttp'), isTrue);
      expect(result.unknownSkipped, 1);
    });

    test('rejects subscription body over 10MB UTF-8', () async {
      final huge = 'a' * (SubscriptionFetcher.maxBodyBytes + 1);
      expect(
        utf8.encode(huge).length,
        greaterThan(SubscriptionFetcher.maxBodyBytes),
      );

      final fetcher = SubscriptionFetcher(dio: dioWithBody(huge));

      await expectLater(
        fetcher.fetchWithStats('https://example.com/sub'),
        throwsA(
          isA<SubscriptionException>().having(
            (e) => e.message,
            'message',
            'Subscription response too large',
          ),
        ),
      );
    });

    test('ProxyLinkParser parses XHTTP and skips unknown schemes in mixed sub', () {
      final vlessLine = decodeSubscriptionBody(k1f1SubscriptionBody).first;
      const xhttpLine =
          'vless://uuid@host:443?security=reality&type=xhttp&pbk=key&sid=abc#xhttp';
      const unknownLine = 'ss://method:pass@host:8388#ss';
      const linkParser = ProxyLinkParser();

      expect(linkParser.skipReason(xhttpLine), isNull);
      expect(linkParser.parseLink(xhttpLine).network, 'xhttp');
      expect(linkParser.isSupportedScheme(unknownLine), isFalse);
      expect(linkParser.parseLink(vlessLine).isVless, isTrue);
    });

    test('parses uppercase VLESS:// line from subscription body', () {
      final lines = decodeSubscriptionBody(k1f1SubscriptionBody);
      final upperLine = lines.first.replaceFirst('vless://', 'VLESS://');

      final server = parser.parse(upperLine);

      expect(server.address, '88.218.122.81');
      expect(server.port, 8447);
    });
  });
}
