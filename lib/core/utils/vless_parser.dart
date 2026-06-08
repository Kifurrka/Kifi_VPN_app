import 'package:vless_vpn_app/core/errors/exceptions.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:uuid/uuid.dart';

/// Parses a vless:// URI into a [Server] entity.
///
/// Expected format:
/// vless://uuid@host:port?security=reality&pbk=...&fp=chrome&sni=...&sid=...&spx=...#name
class VlessParser {
  const VlessParser();

  Server parse(String rawLink) {
    final trimmed = rawLink.trim();
    if (!trimmed.startsWith('vless://')) {
      throw const InvalidLinkException('Link must start with vless://');
    }

    try {
      final uri = Uri.parse(trimmed);
      final params = _parseQueryParameters(trimmed);

      final userInfo = uri.userInfo;
      if (userInfo.isEmpty) {
        throw const InvalidLinkException('Missing UUID in vless link');
      }

      final host = uri.host;
      final port = uri.port;
      if (host.isEmpty || port == 0) {
        throw const InvalidLinkException('Missing host or port in vless link');
      }

      final security = params['security'] ?? '';

      final name = uri.fragment.isNotEmpty
          ? Uri.decodeComponent(uri.fragment)
          : '$host:$port';

      final network = _normalizeNetwork(params['type']);
      final shortId = _normalizeShortId(params['sid']);
      final flow = _normalizeFlow(
        security: security,
        network: network,
        rawFlow: params['flow'],
      );

      return Server(
        id: const Uuid().v4(),
        name: name,
        address: host,
        port: port,
        uuid: userInfo,
        protocol: Server.protocolVless,
        flow: flow,
        security: security,
        publicKey: params['pbk'] ?? '',
        shortId: shortId,
        fingerprint: params['fp'] ?? 'chrome',
        serverName: params['sni'] ?? host,
        spiderX: params['spx'] ?? '',
        network: network,
        serviceName: params['serviceName'] ?? params['service_name'] ?? '',
      );
    } on InvalidLinkException {
      rethrow;
    } catch (e) {
      throw InvalidLinkException('Failed to parse vless link: $e');
    }
  }


  /// Marzban uses `type=tcp` for Reality; treat blank/missing as tcp.
  String _normalizeNetwork(String? type) {
    final value = (type ?? '').trim().toLowerCase();
    if (value.isEmpty) return 'tcp';
    return value;
  }

  /// Marzban puts the node name in `sid=#...` while the real short_id is empty.
  String _normalizeShortId(String? sid) {
    final value = (sid ?? '').trim();
    if (value.isEmpty || value == '#') return '';
    if (value.startsWith('#')) return '';
    return value;
  }

  /// Vision flow is invalid for Reality and gRPC.
  String _normalizeFlow({
    required String security,
    required String network,
    required String? rawFlow,
  }) {
    if (network == 'grpc' || security == 'reality') return '';
    return rawFlow ?? '';
  }

  /// Parses query string without treating embedded `#` as a URI fragment.
  Map<String, String> _parseQueryParameters(String rawLink) {
    final queryStart = rawLink.indexOf('?');
    if (queryStart == -1) return {};

    final hashIndex = rawLink.indexOf('#', queryStart);
    final query = hashIndex == -1
        ? rawLink.substring(queryStart + 1)
        : rawLink.substring(queryStart + 1, hashIndex);

    final params = <String, String>{};
    for (final part in query.split('&')) {
      if (part.isEmpty) continue;
      final eq = part.indexOf('=');
      if (eq == -1) {
        params[Uri.decodeQueryComponent(part)] = '';
      } else {
        final key = Uri.decodeQueryComponent(part.substring(0, eq));
        final value = Uri.decodeQueryComponent(part.substring(eq + 1));
        params[key] = value;
      }
    }
    return params;
  }

  /// Validates a deep link of the form:
  ///   vpnapp://add?link=vless%3A%2F%2F...
  String? extractVlessFromDeepLink(Uri deepLink) {
    final link = deepLink.queryParameters['link'];
    if (link == null || link.isEmpty) return null;
    return Uri.decodeComponent(link);
  }
}
