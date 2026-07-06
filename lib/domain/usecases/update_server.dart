import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/repositories/server_repository.dart';

/// Persists an updated server profile (upsert by id).
class UpdateServer {
  final ServerRepository _repository;

  const UpdateServer(this._repository);

  Future<Server> call(Server server) async {
    await _repository.addServer(server);
    return server;
  }
}
