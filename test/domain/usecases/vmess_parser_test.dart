import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/core/errors/exceptions.dart';
import 'package:vless_vpn_app/core/utils/vmess_parser.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';

void main() {
  const parser = VmessParser();

  final vmessJson = {
    'v': '2',
    'ps': 'CF Backup',
    'add': 'backup.example.com',
    'port': '8443',
    'id': '550e8400-e29b-41d4-a716-446655440000',
    'aid': '0',
    'scy': 'auto',
    'net': 'ws',
    'type': 'none',
    'host': 'backup.example.com',
    'path': '/ws-path',
    'tls': 'tls',
    'sni': 'backup.example.com',
  };

  final validLink =
      'vmess://${base64.encode(utf8.encode(jsonEncode(vmessJson)))}';

  group('VmessParser', () {
    test('parses valid vmess:// link with WS and TLS', () {
      final server = parser.parse(validLink);

      expect(server.protocol, Server.protocolVmess);
      expect(server.isVmess, isTrue);
      expect(server.name, 'CF Backup');
      expect(server.address, 'backup.example.com');
      expect(server.port, 8443);
      expect(server.uuid, '550e8400-e29b-41d4-a716-446655440000');
      expect(server.security, 'tls');
      expect(server.serverName, 'backup.example.com');
      expect(server.network, 'ws');
      expect(server.wsPath, '/ws-path');
      expect(server.wsHost, 'backup.example.com');
      expect(server.alterId, 0);
      expect(server.encryption, 'auto');
    });

    test('parses allowInsecure and fp from VMess JSON', () {
      final json = Map<String, dynamic>.from(vmessJson)
        ..['allowInsecure'] = 1
        ..['fp'] = 'chrome';
      final link =
          'vmess://${base64.encode(utf8.encode(jsonEncode(json)))}';

      final server = parser.parse(link);

      expect(server.tlsInsecure, isTrue);
      expect(server.fingerprint, 'chrome');
    });

    test('decodes URL-encoded path', () {
      final json = Map<String, dynamic>.from(vmessJson)
        ..['path'] = '%2Fws%2Fpath';
      final link =
          'vmess://${base64.encode(utf8.encode(jsonEncode(json)))}';

      final server = parser.parse(link);
      expect(server.wsPath, '/ws/path');
    });

    test('serverName priority sni > host > add', () {
      final json = Map<String, dynamic>.from(vmessJson)
        ..remove('sni')
        ..['host'] = 'ws.host.example';
      final link =
          'vmess://${base64.encode(utf8.encode(jsonEncode(json)))}';

      final server = parser.parse(link);
      expect(server.serverName, 'ws.host.example');
    });

    test('throws on invalid base64 payload', () {
      expect(
        () => parser.parse('vmess://not-valid-base64!!!'),
        throwsA(isA<InvalidLinkException>()),
      );
    });

    test('throws when required fields are missing', () {
      final broken = base64.encode(utf8.encode('{"ps":"x"}'));
      expect(
        () => parser.parse('vmess://$broken'),
        throwsA(isA<InvalidLinkException>()),
      );
    });
  });
}
