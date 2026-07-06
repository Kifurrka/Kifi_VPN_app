import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/core/utils/trojan_parser.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';

void main() {
  const parser = TrojanParser();

  test('parses trojan:// with sni and ws transport', () {
    const link =
        'trojan://pass@trojan.example.com:443?sni=trojan.example.com'
        '&type=ws&path=/ws&host=trojan.example.com&allowInsecure=1#Trojan';

    final server = parser.parse(link);

    expect(server.protocol, Server.protocolTrojan);
    expect(server.password, 'pass');
    expect(server.serverName, 'trojan.example.com');
    expect(server.tlsInsecure, isTrue);
    expect(server.network, 'ws');
    expect(server.wsPath, '/ws');
    expect(server.wsHost, 'trojan.example.com');
    expect(server.isQuicProtocol, isFalse);
  });
}
