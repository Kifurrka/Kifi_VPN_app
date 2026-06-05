import 'package:vless_vpn_app/domain/entities/split_tunnel_rule.dart';
import 'package:vless_vpn_app/domain/repositories/server_repository.dart';

class SetSplitTunnelConfig {
  final ServerRepository _serverRepository;

  const SetSplitTunnelConfig(this._serverRepository);

  Future<void> call(SplitTunnelConfig config) =>
      _serverRepository.saveSplitTunnelConfig(config);
}
