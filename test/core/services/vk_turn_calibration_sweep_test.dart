import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/services/vk_turn_calibration_sweep.dart';
import 'package:vless_vpn_app/core/services/vk_turn_traffic_probe.dart';

void main() {
  group('VkTurnCalibrationSweep', () {
    test('mtuCoarseSequence steps up by 100 from min and caps below Ethernet MTU', () {
      final seq = VkTurnCalibrationSweep.mtuCoarseSequence();
      expect(seq.first, AppConstants.vkTurnProxyMinMtu);
      expect(seq.last, AppConstants.vkTurnCalibrationMaxMtu);
      expect(seq.contains(AppConstants.vkTurnProxyMaxMtu), isFalse);
    });

    test('mtuFineSequence fills gap after coarse fail', () {
      expect(
        VkTurnCalibrationSweep.mtuFineSequence(lastSuccess: 776, firstFail: 876),
        [796, 816, 836, 856],
      );
    });
  });

  group('VkTurnTrafficProbe', () {
    test('mtuProbePayloadBytes subtracts path overhead', () {
      expect(VkTurnTrafficProbe.mtuProbePayloadBytes(1280), 1120);
      expect(VkTurnTrafficProbe.mtuProbePayloadBytes(576), 512);
    });

    test('failureReason reports fragmentation for payload probe', () {
      const probe = VkTurnTrafficProbeResult(
        successCount: 0,
        total: 3,
        latenciesMs: [],
        abortedEarly: true,
        payloadBytes: 1180,
      );
      expect(
        VkTurnTrafficProbe.failureReason(probe, readyStreams: 5),
        'fragmentation',
      );
    });

    test('failureReason reports packet_loss for soak probe', () {
      const probe = VkTurnTrafficProbeResult(
        successCount: 1,
        total: 3,
        latenciesMs: [100],
        abortedEarly: true,
      );
      expect(
        VkTurnTrafficProbe.failureReason(probe, readyStreams: 5),
        'packet_loss',
      );
    });
  });

  group('AppConstants', () {
    test('snapVkTurnMtu rounds to step 5', () {
      expect(AppConstants.snapVkTurnMtu(576), 576);
      expect(AppConstants.snapVkTurnMtu(580), 580);
      expect(AppConstants.snapVkTurnMtu(1362), 1360);
      expect(AppConstants.snapVkTurnMtu(1500), 1500);
    });

    test('max streams is 22', () {
      expect(AppConstants.vkTurnProxyMaxStreams, 22);
    });
  });
}
