import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';

void main() {
  group('Server.needsHeadProbeLatency', () {
    test('is true for vless xhttp', () {
      final server = Server(
        id: '1',
        name: 'XHTTP',
        address: 'host',
        port: 443,
        uuid: 'uuid',
        network: 'xhttp',
      );
      expect(server.needsHeadProbeLatency, isTrue);
    });

    test('is false for vless tcp and hysteria2', () {
      final tcp = Server(
        id: '1',
        name: 'TCP',
        address: 'host',
        port: 443,
        uuid: 'uuid',
      );
      final hy2 = Server(
        id: '2',
        name: 'Hy2',
        address: 'host',
        port: 443,
        uuid: '',
        protocol: Server.protocolHysteria2,
      );

      expect(tcp.needsHeadProbeLatency, isFalse);
      expect(hy2.needsHeadProbeLatency, isFalse);
    });
  });
}
