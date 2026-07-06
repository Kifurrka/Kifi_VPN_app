import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/models/tunnel_config.dart';

void main() {
  test('forConnect preserves profile settings', () {
    const cfg = TunnelConfig(
      serverAddress: '88.218.122.81',
      sessionUuid: 'uuid',
      vkCallLink: 'https://vk.ru/call/join/test',
      wgPrivateKey: 'client-key',
      wgPeerPublicKey: 'server-key',
      manualCaptcha: false,
      turnHostOverride: '1.2.3.4',
      turnPortOverride: '3478',
      turnPort: 56000,
    );

    final resolved = cfg.forConnect();

    expect(resolved.manualCaptcha, isFalse);
    expect(resolved, same(cfg));
  });

  test('peerAddr uses VPS turn_port, not turn_port_override', () {
    const cfg = TunnelConfig(
      serverAddress: '88.218.122.81',
      sessionUuid: 'uuid',
      vkCallLink: 'link',
      wgPrivateKey: 'priv',
      wgPeerPublicKey: 'pub',
      turnPort: 56000,
      turnPortOverride: '3478',
    );

    expect(cfg.peerAddr, '88.218.122.81:56000');
  });

  test('bridgeV1 and bridgeNoDtls map turn_peer_type', () {
    const v2 = TunnelConfig(
      serverAddress: '1.2.3.4',
      sessionUuid: 'uuid',
      vkCallLink: 'link',
      wgPrivateKey: 'priv',
      wgPeerPublicKey: 'pub',
      turnPeerType: 'proxy_v2',
    );
    expect(v2.bridgeV1, isFalse);
    expect(v2.bridgeNoDtls, isFalse);

    const v1 = TunnelConfig(
      serverAddress: '1.2.3.4',
      sessionUuid: 'uuid',
      vkCallLink: 'link',
      wgPrivateKey: 'priv',
      wgPeerPublicKey: 'pub',
      turnPeerType: 'proxy_v1',
    );
    expect(v1.bridgeV1, isTrue);
    expect(v1.bridgeNoDtls, isFalse);

    const wg = TunnelConfig(
      serverAddress: '1.2.3.4',
      sessionUuid: 'uuid',
      vkCallLink: 'link',
      wgPrivateKey: 'priv',
      wgPeerPublicKey: 'pub',
      turnPeerType: 'wireguard',
    );
    expect(wg.bridgeNoDtls, isTrue);
  });

  test('forConnect leaves incomplete profile unchanged', () {
    const cfg = TunnelConfig(
      serverAddress: '1.2.3.4',
      sessionUuid: 'uuid',
      vkCallLink: 'link',
      turnUdp: true,
      noDtls: true,
    );

    expect(cfg.forConnect(), same(cfg));
    expect(cfg.isWgProfile, isFalse);
  });
}
