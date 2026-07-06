import 'package:vless_vpn_app/domain/entities/split_tunnel_rule.dart';
import 'package:vless_vpn_app/domain/repositories/server_repository.dart';

class GetSplitTunnelConfig {
  final ServerRepository _serverRepository;

  const GetSplitTunnelConfig(this._serverRepository);

  Future<SplitTunnelConfig> call() => _serverRepository.getSplitTunnelConfig();
}
