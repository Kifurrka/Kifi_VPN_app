import 'package:vless_vpn_app/core/utils/vless_parser.dart';
import 'package:vless_vpn_app/core/utils/vmess_parser.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/repositories/server_repository.dart';

class AddServerFromLink {
  final ServerRepository _serverRepository;
  final VlessParser _vlessParser;
  final VmessParser _vmessParser;

  const AddServerFromLink(
    this._serverRepository,
    this._vlessParser,
    this._vmessParser,
  );

  /// Parses a proxy link (vless:// or vmess://) and saves the server.
  Future<Server> call(String link) async {
    final trimmed = link.trim();
    final Server server;
    if (trimmed.toLowerCase().startsWith('vmess://')) {
      server = _vmessParser.parse(trimmed);
    } else {
      server = _vlessParser.parse(trimmed);
    }
    final withGroup = server.copyWith(sourceGroup: 'direct');
    await _serverRepository.addServer(withGroup);
    return withGroup;
  }
}
