import 'package:vless_vpn_app/domain/repositories/vpn_repository.dart';

class GetVpnTrafficStream {
  final VpnRepository _vpnRepository;

  const GetVpnTrafficStream(this._vpnRepository);

  Stream<({int upload, int download})> call() => _vpnRepository.trafficStream;
}
