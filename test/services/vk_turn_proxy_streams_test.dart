import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/models/tunnel_config.dart';
import 'package:vless_vpn_app/services/vk_turn_calibration_overrides.dart';

void main() {
  group('VK TURN stream limits', () {
    test('forConnect clamps stream count to max 22', () {
      const config = TunnelConfig(
        serverAddress: '1.2.3.4',
        sessionUuid: 'uuid',
        vkCallLink: 'https://vk.com/call/join/test',
        wgPrivateKey: 'priv',
        wgPeerPublicKey: 'pub',
        streamCount: 99,
      );

      expect(config.forConnect().streamCount, AppConstants.vkTurnProxyMaxStreams);
    });

    test('calibration overrides clamp streams to 22', () {
      expect(VkTurnCalibrationOverrides.clampStreams(30), 22);
      expect(VkTurnCalibrationOverrides.clampStreams(1), 1);
    });

    test('calibration overrides clamp mtu separately from slider max', () {
      expect(
        VkTurnCalibrationOverrides.clampMtu(AppConstants.vkTurnProxyMaxMtu),
        AppConstants.vkTurnProxyMaxMtu,
      );
      expect(AppConstants.vkTurnCalibrationMaxMtu, lessThan(AppConstants.vkTurnProxyMaxMtu));
    });
  });
}
