import 'package:vless_vpn_app/core/constants/app_constants.dart';

/// Session-only VK TURN params used during calibration sweeps.
class VkTurnCalibrationParams {
  final int mtu;
  final int streamCount;
  final bool turnUdp;

  const VkTurnCalibrationParams({
    required this.mtu,
    required this.streamCount,
    required this.turnUdp,
  });
}

/// Active calibration overrides read by [VpnRepositoryImpl] during sweeps.
class VkTurnCalibrationOverrides {
  VkTurnCalibrationOverrides._();

  static VkTurnCalibrationParams? active;

  static void set(VkTurnCalibrationParams params) {
    active = params;
  }

  static void clear() {
    active = null;
  }

  static int resolveMtu(int storageMtu) =>
      active?.mtu ?? storageMtu;

  static int resolveStreamCount(int storageStreams) =>
      active?.streamCount ?? storageStreams;

  static bool resolveTurnUdp(bool storageTurnUdp) =>
      active?.turnUdp ?? storageTurnUdp;

  static int clampMtu(int mtu) => mtu.clamp(
        AppConstants.vkTurnProxyMinMtu,
        AppConstants.vkTurnProxyMaxMtu,
      );

  static int clampStreams(int streams) => streams.clamp(
        1,
        AppConstants.vkTurnProxyMaxStreams,
      );
}
