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

      final userInfo = uri.userInfo;
      if (userInfo.isEmpty) {
        throw const InvalidLinkException('Missing UUID in vless link');
      }

      final host = uri.host;
      final port = uri.port;
      if (host.isEmpty || port == 0) {
        throw const InvalidLinkException('Missing host or port in vless link');
      }

      final params = uri.queryParameters;
      final security = params['security'] ?? '';

      final name = uri.fragment.isNotEmpty
          ? Uri.decodeComponent(uri.fragment)
          : '$host:$port';

      final network = params['type'] ?? 'tcp';

      return Server(
        id: const Uuid().v4(),
        name: name,
        address: host,
        port: port,
        uuid: userInfo,
        protocol: Server.protocolVless,
        // For gRPC transport, flow must be empty — xtls-rprx-vision is
        // incompatible with gRPC and causes immediate connection failures.
        flow: network == 'grpc' ? '' : (params['flow'] ?? ''),
        security: security,
        publicKey: params['pbk'] ?? '',
        // Marzban often emits `sid=#<name>` — the real short_id is empty and the
        // display name lives in the URI fragment instead.
        shortId: params['sid'] ?? '',
        fingerprint: params['fp'] ?? 'chrome',
        serverName: params['sni'] ?? host,
        spiderX: params['spx'] ?? '',
        network: network,
        serviceName: params['serviceName'] ?? '',
      );
    } on InvalidLinkException {
      rethrow;
    } catch (e) {
      throw InvalidLinkException('Failed to parse vless link: $e');
    }
  }

  /// Validates a deep link of the form:
  ///   vpnapp://add?link=vless%3A%2F%2F...
  String? extractVlessFromDeepLink(Uri deepLink) {
    final link = deepLink.queryParameters['link'];
    if (link == null || link.isEmpty) return null;
    return Uri.decodeComponent(link);
  }
}
