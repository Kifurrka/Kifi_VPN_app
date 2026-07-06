import 'package:vless_vpn_app/domain/repositories/server_repository.dart';

class DeleteServer {
  final ServerRepository _serverRepository;

  const DeleteServer(this._serverRepository);

  Future<void> call(String serverId) => _serverRepository.deleteServer(serverId);
}
