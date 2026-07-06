import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/data/models/server_model.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';

void main() {
  test('toEntity coalesces null new Hive fields to safe defaults', () {
    final model = ServerModel(
      id: 'id-1',
      name: 'Legacy',
      address: 'host.com',
      port: 443,
      uuid: 'uuid',
      flow: '',
      security: 'reality',
      publicKey: '',
      shortId: '',
      fingerprint: 'chrome',
      serverName: 'host.com',
      spiderX: '',
      network: 'tcp',
      addedAt: DateTime(2026, 1, 1),
      password: null,
      tlsInsecure: null,
      obfsType: null,
      obfsPassword: null,
      congestionControl: null,
      alpn: null,
      udpOverStream: null,
      zeroRttHandshake: null,
    );

    final entity = model.toEntity();

    expect(entity.password, '');
    expect(entity.tlsInsecure, isFalse);
    expect(entity.obfsType, '');
    expect(entity.obfsPassword, '');
    expect(entity.congestionControl, 'bbr');
    expect(entity.alpn, '');
    expect(entity.udpOverStream, isFalse);
    expect(entity.zeroRttHandshake, isFalse);
    expect(entity.userEdited, isFalse);
    expect(entity.serverPorts, '');
    expect(entity.upMbps, 0);
    expect(entity.downMbps, 0);
    expect(entity.pinSha256, '');
  });

  test('constructor defaults cover Hive fields 29-33', () {
    final model = ServerModel(
      id: 'id-legacy',
      name: 'Legacy',
      address: 'host.com',
      port: 443,
      uuid: 'uuid',
      flow: '',
      security: 'tls',
      publicKey: '',
      shortId: '',
      fingerprint: '',
      serverName: 'host.com',
      spiderX: '',
      network: 'tcp',
      addedAt: DateTime(2026, 1, 1),
    );

    expect(model.userEdited, isFalse);
    expect(model.serverPorts, '');
    expect(model.upMbps, 0);
    expect(model.downMbps, 0);
    expect(model.pinSha256, '');
    expect(model.xhttpMode, '');
  });

  test('fromEntity round-trip preserves xhttpMode', () {
    final server = Server(
      id: 'id-xhttp',
      name: 'XHTTP',
      address: 'host.com',
      port: 443,
      uuid: 'uuid',
      security: 'reality',
      network: 'xhttp',
      wsPath: '/api',
      wsHost: 'cdn.example.com',
      xhttpMode: 'stream-up',
    );

    final roundTrip = ServerModel.fromEntity(server).toEntity();

    expect(roundTrip.network, 'xhttp');
    expect(roundTrip.wsPath, '/api');
    expect(roundTrip.xhttpMode, 'stream-up');
  });

  test('fromEntity round-trip preserves new fields', () {
    final server = Server(
      id: 'id-2',
      name: 'Hy2',
      address: 'hy2.host',
      port: 443,
      uuid: '',
      protocol: Server.protocolHysteria2,
      password: 'pw',
      tlsInsecure: true,
      obfsType: 'salamander',
      obfsPassword: 'obfs',
    );

    final roundTrip = ServerModel.fromEntity(server).toEntity();

    expect(roundTrip.password, 'pw');
    expect(roundTrip.tlsInsecure, isTrue);
    expect(roundTrip.obfsType, 'salamander');
    expect(roundTrip.obfsPassword, 'obfs');
  });

  test('fromEntity round-trip preserves hysteria2 bandwidth and pin fields', () {
    final server = Server(
      id: 'id-hy2',
      name: 'Hy2 full',
      address: 'hy2.host',
      port: 443,
      uuid: '',
      protocol: Server.protocolHysteria2,
      password: 'pw',
      serverPorts: '443,8443',
      upMbps: 100,
      downMbps: 200,
      pinSha256: 'abc123',
      userEdited: true,
    );

    final roundTrip = ServerModel.fromEntity(server).toEntity();

    expect(roundTrip.serverPorts, '443,8443');
    expect(roundTrip.upMbps, 100);
    expect(roundTrip.downMbps, 200);
    expect(roundTrip.pinSha256, 'abc123');
    expect(roundTrip.userEdited, isTrue);
  });
}
