import 'package:uuid/uuid.dart';
import 'package:vless_vpn_app/core/errors/exceptions.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';

/// Parses trojan:// links.
class TrojanParser {
  const TrojanParser();

  Server parse(String rawLink) {
    final trimmed = rawLink.trim();
    if (!trimmed.toLowerCase().startsWith('trojan://')) {
      throw const InvalidLinkException('Link must start with trojan://');
    }

    try {
      final uri = Uri.parse(trimmed);
      final password = Uri.decodeComponent(uri.userInfo);
      if (password.isEmpty) {
        throw const InvalidLinkException('Missing password in trojan link');
      }

      final host = uri.host;
      final port = uri.port;
      if (host.isEmpty || port == 0) {
        throw const InvalidLinkException('Missing host or port in trojan link');
      }

      final params = uri.queryParameters;
      final sni = params['sni'] ?? params['peer'] ?? host;
      final insecure = _parseBool(
        params['allowInsecure'] ?? params['insecure'],
      );
      final network = (params['type'] ?? 'tcp').trim().toLowerCase();
      final wsPath = params['path'] ?? '';
      final wsHost = params['host'] ?? sni;

      final name = uri.fragment.isNotEmpty
          ? Uri.decodeComponent(uri.fragment)
          : '$host:$port';

      return Server(
        id: const Uuid().v4(),
        name: name,
        address: host,
        port: port,
        uuid: '',
        protocol: Server.protocolTrojan,
        password: password,
        serverName: sni,
        tlsInsecure: insecure,
        security: 'tls',
        network: network,
        wsPath: wsPath,
        wsHost: wsHost,
      );
    } on InvalidLinkException {
      rethrow;
    } catch (e) {
      throw InvalidLinkException('Failed to parse trojan link: $e');
    }
  }

  bool _parseBool(String? value) {
    if (value == null) return false;
    final v = value.trim().toLowerCase();
    return v == '1' || v == 'true' || v == 'yes';
  }
}
