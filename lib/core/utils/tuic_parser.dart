import 'package:uuid/uuid.dart';
import 'package:vless_vpn_app/core/errors/exceptions.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';

/// Parses tuic:// links.
class TuicParser {
  const TuicParser();

  Server parse(String rawLink) {
    final trimmed = rawLink.trim();
    if (!trimmed.toLowerCase().startsWith('tuic://')) {
      throw const InvalidLinkException('Link must start with tuic://');
    }

    try {
      final uri = Uri.parse(trimmed);
      final host = uri.host;
      final port = uri.port;
      if (host.isEmpty || port == 0) {
        throw const InvalidLinkException('Missing host or port in tuic link');
      }

      final params = uri.queryParameters;
      final userInfo = uri.userInfo;
      String uuid;
      String password;

      if (userInfo.contains(':')) {
        final parts = userInfo.split(':');
        uuid = Uri.decodeComponent(parts.first);
        password = Uri.decodeComponent(parts.sublist(1).join(':'));
      } else {
        uuid = Uri.decodeComponent(userInfo);
        password = params['password'] ?? '';
      }

      if (uuid.isEmpty || password.isEmpty) {
        throw const InvalidLinkException('TUIC link missing uuid or password');
      }

      final sni = params['sni'] ?? params['peer'] ?? host;
      final insecure = _parseBool(
        params['allowInsecure'] ?? params['insecure'],
      );
      final congestion = params['congestion_control'] ?? 'bbr';
      final alpn = params['alpn'] ?? 'h3';
      final udpOverStream = _parseBool(params['udp_over_stream']);
      final zeroRtt = _parseBool(params['zero_rtt_handshake']);

      final name = uri.fragment.isNotEmpty
          ? Uri.decodeComponent(uri.fragment)
          : '$host:$port';

      return Server(
        id: const Uuid().v4(),
        name: name,
        address: host,
        port: port,
        uuid: uuid,
        protocol: Server.protocolTuic,
        password: password,
        serverName: sni,
        tlsInsecure: insecure,
        security: 'tls',
        congestionControl: congestion,
        alpn: alpn,
        udpOverStream: udpOverStream,
        zeroRttHandshake: zeroRtt,
      );
    } on InvalidLinkException {
      rethrow;
    } catch (e) {
      throw InvalidLinkException('Failed to parse tuic link: $e');
    }
  }

  bool _parseBool(String? value) {
    if (value == null) return false;
    final v = value.trim().toLowerCase();
    return v == '1' || v == 'true' || v == 'yes';
  }
}
