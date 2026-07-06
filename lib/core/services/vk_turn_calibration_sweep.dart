import 'package:vless_vpn_app/core/constants/app_constants.dart';

/// Pure MTU sweep helpers for VK TURN calibration (unit-testable).
class VkTurnCalibrationSweep {
  const VkTurnCalibrationSweep._();

  static const mtuFineStep = 20;
  static const mtuCoarseStep = 100;

  static int get minMtu => AppConstants.vkTurnProxyMinMtu;

  static int get maxMtu => AppConstants.vkTurnCalibrationMaxMtu;

  static List<int> mtuCoarseSequence() {
    final values = <int>[minMtu];
    var mtu = minMtu;
    while (true) {
      final next = mtu + mtuCoarseStep;
      if (next >= maxMtu) {
        if (maxMtu != mtu) values.add(maxMtu);
        break;
      }
      values.add(next);
      mtu = next;
    }
    return values;
  }

  static List<int> mtuFineSequence({
    required int lastSuccess,
    int? firstFail,
  }) {
    if (firstFail != null && lastSuccess + mtuFineStep >= firstFail) {
      return const [];
    }
    final values = <int>[];
    var mtu = lastSuccess + mtuFineStep;
    while (mtu <= maxMtu) {
      if (firstFail != null && mtu >= firstFail) break;
      values.add(mtu);
      mtu += mtuFineStep;
    }
    return values;
  }
}
