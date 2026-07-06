import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/core/utils/tuic_parser.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';

void main() {
  const parser = TuicParser();

  test('parses tuic://uuid:password@host', () {
    const link =
        'tuic://550e8400-e29b-41d4-a716-446655440000:secret@tuic.example.com:443'
        '?congestion_control=bbr&alpn=h3&sni=tuic.example.com#TUIC';

    final server = parser.parse(link);

    expect(server.protocol, Server.protocolTuic);
    expect(server.uuid, '550e8400-e29b-41d4-a716-446655440000');
    expect(server.password, 'secret');
    expect(server.congestionControl, 'bbr');
    expect(server.alpn, 'h3');
    expect(server.isQuicProtocol, isTrue);
  });

  test('parses tuic:// with password in query', () {
    const link =
        'tuic://550e8400-e29b-41d4-a716-446655440000@tuic.example.com:443'
        '?password=querypass';

    final server = parser.parse(link);
    expect(server.password, 'querypass');
  });
}
