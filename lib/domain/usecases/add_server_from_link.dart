import 'package:vless_vpn_app/core/utils/vless_parser.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/repositories/server_repository.dart';

class AddServerFromLink {
  final ServerRepository _serverRepository;
  final VlessParser _vlessParser;

  const AddServerFromLink(this._serverRepository, this._vlessParser);

  /// Parses [vlessLink] and saves the resulting server.
  /// Returns the added [Server] on success.
  Future<Server> call(String vlessLink) async {
    final server = _vlessParser.parse(vlessLink).copyWith(sourceGroup: 'direct');
    await _serverRepository.addServer(server);
    return server;
  }
}
