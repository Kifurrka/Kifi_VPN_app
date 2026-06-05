import 'package:vless_vpn_app/domain/repositories/vpn_repository.dart';

class DisconnectVpn {
  final VpnRepository _vpnRepository;

  const DisconnectVpn(this._vpnRepository);

  Future<void> call() => _vpnRepository.disconnect();
}
