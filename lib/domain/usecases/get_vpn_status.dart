import 'package:vless_vpn_app/domain/entities/vpn_status.dart';
import 'package:vless_vpn_app/domain/repositories/vpn_repository.dart';

class GetVpnStatus {
  final VpnRepository _vpnRepository;

  const GetVpnStatus(this._vpnRepository);

  Future<VpnStatus> call() => _vpnRepository.getStatus();
}
