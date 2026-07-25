import 'package:uuid/uuid.dart';
import 'package:vless_vpn_app/core/olcrtc/olcrtc_server_mapping.dart';
import 'package:vless_vpn_app/core/utils/olcrtc_link_parser.dart';
import 'package:vless_vpn_app/core/utils/proxy_link_parser.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/repositories/server_repository.dart';

class AddServerFromLink {
  final ServerRepository _serverRepository;
  final ProxyLinkParser _linkParser;
  final OlcrtcLinkParser _olcrtcParser;

  const AddServerFromLink(
    this._serverRepository,
    this._linkParser, {
    OlcrtcLinkParser olcrtcParser = const OlcrtcLinkParser(),
  }) : _olcrtcParser = olcrtcParser;

  /// Parses a supported proxy or `olcrtc://` link and saves the server.
  Future<Server> call(String link) async {
    final trimmed = link.trim();

    if (OlcrtcLinkParser.isOlcrtcLink(trimmed)) {
      final config = _olcrtcParser.parse(trimmed);
      final server = config.toServer(id: const Uuid().v4());
      await _serverRepository.addServer(server);
      return server;
    }

    final server = _linkParser.parseLink(trimmed);
    final withGroup = server.copyWith(sourceGroup: 'direct');
    await _serverRepository.addServer(withGroup);
    return withGroup;
  }
}
