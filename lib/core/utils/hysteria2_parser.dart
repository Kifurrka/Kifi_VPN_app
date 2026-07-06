import 'package:uuid/uuid.dart';
import 'package:vless_vpn_app/core/errors/exceptions.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';

/// Parses hy2:// and hysteria2:// links.
class Hysteria2Parser {
  const Hysteria2Parser();

  Server parse(String rawLink) {
    final trimmed = rawLink.trim();
    final lower = trimmed.toLowerCase();
    if (!lower.startsWith('hy2://') && !lower.startsWith('hysteria2://')) {
      throw const InvalidLinkException('Link must start with hy2:// or hysteria2://');
    }

    try {
      final uri = Uri.parse(trimmed);
      final password = Uri.decodeComponent(uri.userInfo);
      if (password.isEmpty) {
        throw const InvalidLinkException('Missing password in hysteria2 link');
      }

      final host = uri.host;
      final port = uri.port;
      if (host.isEmpty || port == 0) {
        throw const InvalidLinkException('Missing host or port in hysteria2 link');
      }

      final params = uri.queryParameters;
      final sni = params['sni'] ?? params['peer'] ?? host;
      final insecure = _parseBool(params['insecure'] ?? params['allowInsecure']);
      final obfsType = params['obfs'] ?? '';
      final obfsPassword = params['obfs-password'] ?? params['obfs_password'] ?? '';
      final serverPorts = (params['mport'] ?? '').replaceAll(':', '-');
      final upMbps = _parseInt(params['upmbps'] ?? params['up']);
      final downMbps = _parseInt(params['downmbps'] ?? params['down']);
      final pinSha256 = params['pinSHA256'] ?? params['pinsha256'] ?? '';
      final alpn = params['alpn'] ?? '';

      final name = uri.fragment.isNotEmpty
          ? Uri.decodeComponent(uri.fragment)
          : '$host:$port';

      return Server(
        id: const Uuid().v4(),
        name: name,
        address: host,
        port: port,
        uuid: '',
        protocol: Server.protocolHysteria2,
        password: password,
        serverName: sni,
        tlsInsecure: insecure,
        security: 'tls',
        obfsType: obfsType,
        obfsPassword: obfsPassword,
        serverPorts: serverPorts,
        upMbps: upMbps,
        downMbps: downMbps,
        pinSha256: pinSha256,
        alpn: alpn,
      );
    } on InvalidLinkException {
      rethrow;
    } catch (e) {
      throw InvalidLinkException('Failed to parse hysteria2 link: $e');
    }
  }

  bool _parseBool(String? value) {
    if (value == null) return false;
    final v = value.trim().toLowerCase();
    return v == '1' || v == 'true' || v == 'yes';
  }

  int _parseInt(String? value) {
    if (value == null || value.trim().isEmpty) return 0;
    return int.tryParse(value.trim()) ?? 0;
  }
}
