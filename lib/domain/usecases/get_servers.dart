import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/repositories/server_repository.dart';

class GetServers {
  final ServerRepository _serverRepository;

  const GetServers(this._serverRepository);

  Future<List<Server>> call() => _serverRepository.getServers();
}
