import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/repositories/vpn_repository.dart';

class ReloadVpn {
  final VpnRepository _vpnRepository;

  const ReloadVpn(this._vpnRepository);

  Future<void> call(Server server) => _vpnRepository.reloadVpn(server);
}
