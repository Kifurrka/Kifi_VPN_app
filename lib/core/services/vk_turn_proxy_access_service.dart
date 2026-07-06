import 'package:vless_vpn_app/core/di/injection.dart';
import 'package:vless_vpn_app/core/utils/deep_link_service.dart';
import 'package:vless_vpn_app/domain/entities/dev_settings.dart';
import 'package:vless_vpn_app/domain/usecases/get_dev_settings.dart';
import 'package:vless_vpn_app/domain/usecases/set_dev_settings.dart';
import 'package:vless_vpn_app/models/tunnel_config.dart';
import 'package:vless_vpn_app/services/tunnel_config_storage.dart';

/// Persists VK TURN unlock state and notifies UI listeners.
class VkTurnProxyAccessService {
  const VkTurnProxyAccessService();

  Future<void> unlock({TunnelConfig? config}) async {
    final getDevSettings = sl<GetDevSettings>();
    final setDevSettings = sl<SetDevSettings>();
    final current = await getDevSettings();
    await setDevSettings(
      current.copyWith(
        vkTurnProxyUnlocked: true,
        vkTurnProxySectionVisible: true,
      ),
    );
    if (config != null) {
      await TunnelConfigStorage.instance.saveAll(config);
    }
    sl<DeepLinkService>().notifyVkTurnAccessChanged();
  }

  Future<DevSettings> readSettings() => sl<GetDevSettings>()();

  Future<void> lock() async {
    final getDevSettings = sl<GetDevSettings>();
    final setDevSettings = sl<SetDevSettings>();
    final current = await getDevSettings();
    await setDevSettings(
      current.copyWith(vkTurnProxyUnlocked: false),
    );
    await TunnelConfigStorage.instance.clearProfile();
    sl<DeepLinkService>().notifyVkTurnAccessChanged();
  }
}
