import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/core/utils/hysteria2_parser.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';

void main() {
  const parser = Hysteria2Parser();

  test('parses hy2:// link with obfs and insecure', () {
    const link =
        'hy2://secret@hy2.example.com:443?insecure=1&sni=hy2.example.com'
        '&obfs=salamander&obfs-password=obfspass#Hy2%20Node';

    final server = parser.parse(link);

    expect(server.protocol, Server.protocolHysteria2);
    expect(server.password, 'secret');
    expect(server.address, 'hy2.example.com');
    expect(server.port, 443);
    expect(server.serverName, 'hy2.example.com');
    expect(server.tlsInsecure, isTrue);
    expect(server.obfsType, 'salamander');
    expect(server.obfsPassword, 'obfspass');
    expect(server.name, 'Hy2 Node');
    expect(server.isQuicProtocol, isTrue);
  });

  test('parses hysteria2:// scheme', () {
    const link = 'hysteria2://pass@host:8443#node';
    final server = parser.parse(link);
    expect(server.protocol, Server.protocolHysteria2);
    expect(server.password, 'pass');
  });

  test('parses mport bandwidth and pinSHA256', () {
    const link =
        'hy2://secret@host:443?mport=1000-2000&upmbps=50&downmbps=100'
        '&pinSHA256=abc&alpn=h3';
    final server = parser.parse(link);
    expect(server.serverPorts, '1000-2000');
    expect(server.upMbps, 50);
    expect(server.downMbps, 100);
    expect(server.pinSha256, 'abc');
    expect(server.alpn, 'h3');
  });

  test('normalizes mport colon separator to dash', () {
    const link = 'hy2://secret@host:443?mport=1000:2000';
    final server = parser.parse(link);
    expect(server.serverPorts, '1000-2000');
  });

  test('normalizes mport mixed separators', () {
    const link = 'hy2://secret@host:443?mport=443:8443:9000-9100';
    final server = parser.parse(link);
    expect(server.serverPorts, '443-8443-9000-9100');
  });
}
