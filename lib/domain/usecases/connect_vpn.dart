import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/entities/split_tunnel_rule.dart';
import 'package:vless_vpn_app/domain/repositories/vpn_repository.dart';

class ConnectVpn {
  final VpnRepository _vpnRepository;

  const ConnectVpn(this._vpnRepository);

  Future<void> call(
    Server server,
    SplitTunnelConfig splitTunnelConfig, {
    bool vkTurnBootstrap = false,
  }) {
    return _vpnRepository.connect(
      server,
      splitTunnelConfig,
      vkTurnBootstrap: vkTurnBootstrap,
    );
  }
}
