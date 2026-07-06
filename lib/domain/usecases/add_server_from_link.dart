import 'package:vless_vpn_app/core/utils/proxy_link_parser.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/repositories/server_repository.dart';

class AddServerFromLink {
  final ServerRepository _serverRepository;
  final ProxyLinkParser _linkParser;

  const AddServerFromLink(
    this._serverRepository,
    this._linkParser,
  );

  /// Parses a supported proxy link and saves the server.
  Future<Server> call(String link) async {
    final server = _linkParser.parseLink(link.trim());
    final withGroup = server.copyWith(sourceGroup: 'direct');
    await _serverRepository.addServer(withGroup);
    return withGroup;
  }
}
