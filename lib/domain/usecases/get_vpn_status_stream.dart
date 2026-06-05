import 'package:vless_vpn_app/domain/entities/vpn_status.dart';
import 'package:vless_vpn_app/domain/repositories/vpn_repository.dart';

class GetVpnStatusStream {
  final VpnRepository _vpnRepository;

  const GetVpnStatusStream(this._vpnRepository);

  Stream<VpnStatus> call() => _vpnRepository.statusStream;
}
