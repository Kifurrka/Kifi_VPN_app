import 'dart:convert';

import 'package:vless_vpn_app/core/errors/exceptions.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:uuid/uuid.dart';

/// Parses a vless:// URI into a [Server] entity.
///
/// Expected format:
/// vless://uuid@host:port?security=reality&pbk=...&fp=chrome&sni=...&sid=...&spx=...#name
class VlessParser {
  const VlessParser();

  static bool isXhttpLink(String rawLink) {
    final trimmed = rawLink.trim();
    if (!trimmed.toLowerCase().startsWith('vless://')) return false;
    const parser = VlessParser();
    final params = parser._parseQueryParameters(trimmed);
    final type = (params['type'] ?? '').trim().toLowerCase();
    final headerType =
        (params['headertype'] ?? params['headerType'] ?? '').trim().toLowerCase();
    return type == 'xhttp' ||
        type == 'splithttp' ||
        headerType == 'xhttp';
  }

  Server parse(String rawLink) {
    final trimmed = rawLink.trim();
    if (!trimmed.toLowerCase().startsWith('vless://')) {
      throw const InvalidLinkException('Link must start with vless://');
    }

    try {
      final params = _parseQueryParameters(trimmed);
      final authority = _extractAuthority(trimmed);

      final userInfo = authority?.uuid ?? '';
      if (userInfo.isEmpty) {
        throw const InvalidLinkException('Missing UUID in vless link');
      }

      final host = authority?.host ?? '';
      final port = authority?.port ?? 0;
      if (host.isEmpty || port == 0) {
        throw const InvalidLinkException('Missing host or port in vless link');
      }

      var security = params['security'] ?? '';
      final tlsInsecure = _parseBool(
        params['allowInsecure'] ?? params['insecure'],
      );

      final name = _extractDisplayName(trimmed, host, port);

      final network = _normalizeNetwork(
        params['type'],
        headerType: params['headertype'] ?? params['headerType'],
      );
      if (security.isEmpty && network == 'ws') {
        security = 'tls';
      }
      final shortId = _normalizeShortId(params['sid']);
      final flow = _normalizeFlow(
        security: security,
        network: network,
        rawFlow: params['flow'],
      );

      final wsPath = params['path'] ?? '';
      final wsHost = params['host'] ?? params['sni'] ?? host;
      final xhttpMode = network == 'xhttp' ? (params['mode'] ?? '') : '';
      final xhttpExtra = network == 'xhttp'
          ? _buildXhttpExtra(params['extra'], params['concurrency'])
          : '';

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
        wsPath: wsPath,
        wsHost: wsHost,
        xhttpMode: xhttpMode,
        xhttpExtra: xhttpExtra,
        tlsInsecure: tlsInsecure,
        alpn: params['alpn'] ?? '',
      );
    } on InvalidLinkException {
      rethrow;
    } catch (e) {
      throw InvalidLinkException('Failed to parse vless link: $e');
    }
  }

  bool _parseBool(String? value) {
    if (value == null) return false;
    final v = value.trim().toLowerCase();
    return v == '1' || v == 'true' || v == 'yes';
  }

  /// Builds the xhttp `extra` JSON, folding in the bare `concurrency` link
  /// param as `xmux.maxConcurrency`. Xray/Happ honour `concurrency` to open N
  /// parallel xmux streams; without it the core runs a single stream and upload
  /// crawls. An explicit xmux in `extra` wins over the shorthand.
  String _buildXhttpExtra(String? rawExtra, String? concurrency) {
    Map<String, dynamic> extra = {};
    final trimmed = rawExtra?.trim() ?? '';
    if (trimmed.isNotEmpty) {
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is Map) extra = Map<String, dynamic>.from(decoded);
      } catch (_) {}
    }

    final conc = int.tryParse(concurrency?.trim() ?? '');
    if (conc != null && conc > 0) {
      final xmux = extra['xmux'] is Map
          ? Map<String, dynamic>.from(extra['xmux'] as Map)
          : <String, dynamic>{};
      if (xmux['maxConcurrency'] == null && xmux['max_concurrency'] == null) {
        xmux['maxConcurrency'] = conc;
        extra['xmux'] = xmux;
      }
    }

    return extra.isEmpty ? '' : jsonEncode(extra);
  }

  /// Marzban uses `type=tcp` for Reality; treat blank/missing as tcp.
  /// Some panels put xhttp in `headerType` while `type=tcp`.
  String _normalizeNetwork(String? type, {String? headerType}) {
    final header = (headerType ?? '').trim().toLowerCase();
    if (header == 'xhttp' || header == 'splithttp') return 'xhttp';

    final value = (type ?? '').trim().toLowerCase();
    if (value.isEmpty) return 'tcp';
    if (value == 'h2') return 'http';
    if (value == 'splithttp') return 'xhttp';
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

  /// Extracts uuid@host:port from the authority section, independent of Uri.parse.
  ({String uuid, String host, int port})? _extractAuthority(String rawLink) {
    final schemeEnd = rawLink.indexOf('://');
    if (schemeEnd == -1) return null;

    final authorityStart = schemeEnd + 3;
    final queryStart = rawLink.indexOf('?', authorityStart);
    final fragmentStart = rawLink.lastIndexOf('#');
    final authorityEnd = _minPositive(
      queryStart == -1 ? rawLink.length : queryStart,
      fragmentStart > authorityStart ? fragmentStart : rawLink.length,
    );
    if (authorityEnd <= authorityStart) return null;

    final authority = rawLink.substring(authorityStart, authorityEnd);
    final at = authority.lastIndexOf('@');
    if (at <= 0 || at >= authority.length - 1) return null;

    final uuid = authority.substring(0, at);
    final hostPort = authority.substring(at + 1);

    final bracketEnd = hostPort.indexOf(']');
    if (hostPort.startsWith('[') && bracketEnd != -1) {
      final host = hostPort.substring(1, bracketEnd);
      final portPart = hostPort.substring(bracketEnd + 1);
      if (!portPart.startsWith(':')) return null;
      final port = int.tryParse(portPart.substring(1));
      if (port == null || port <= 0) return null;
      return (uuid: uuid, host: host, port: port);
    }

    // Unbracketed IPv6: uuid@2001:db8::1:443 — port is after the last colon.
    final lastColon = hostPort.lastIndexOf(':');
    if (lastColon <= 0 || lastColon >= hostPort.length - 1) return null;

    final portStr = hostPort.substring(lastColon + 1);
    final port = int.tryParse(portStr);
    if (port == null || port <= 0) return null;

    final host = hostPort.substring(0, lastColon);
    if (host.isEmpty) return null;

    return (uuid: uuid, host: host, port: port);
  }

  int _minPositive(int a, int b) => a < b ? a : b;

  /// Parses query string; only the last `#` ends the query (Marzban may put `#` in `sid`).
  Map<String, String> _parseQueryParameters(String rawLink) {
    final queryStart = rawLink.indexOf('?');
    if (queryStart == -1) return {};

    final fragmentStart = rawLink.lastIndexOf('#');
    final queryEnd =
        fragmentStart > queryStart ? fragmentStart : rawLink.length;
    final query = rawLink.substring(queryStart + 1, queryEnd);

    final params = <String, String>{};
    for (final part in query.split('&')) {
      if (part.isEmpty) continue;
      final eq = part.indexOf('=');
      try {
        if (eq == -1) {
          params[_safeDecodeComponent(part)] = '';
        } else {
          params[_safeDecodeComponent(part.substring(0, eq))] =
              _safeDecodeComponent(part.substring(eq + 1));
        }
      } catch (_) {
        // Keep parsing remaining params when one segment fails to decode.
      }
    }
    return params;
  }

  /// Fragment is after the last `#`; decode failures must not drop the server.
  String _extractDisplayName(String rawLink, String host, int port) {
    final fragmentStart = rawLink.lastIndexOf('#');
    if (fragmentStart == -1 || fragmentStart >= rawLink.length - 1) {
      return '$host:$port';
    }

    final rawFragment = rawLink.substring(fragmentStart + 1);
    if (rawFragment.isEmpty) return '$host:$port';

    try {
      return Uri.decodeComponent(rawFragment);
    } catch (_) {
      try {
        return Uri.decodeQueryComponent(rawFragment);
      } catch (_) {
        return rawFragment;
      }
    }
  }

  String _safeDecodeComponent(String value) {
    try {
      return Uri.decodeQueryComponent(value);
    } catch (_) {
      try {
        return Uri.decodeComponent(value);
      } catch (_) {
        return value;
      }
    }
  }

  /// Validates a deep link of the form:
  ///   vpnapp://add?link=vless%3A%2F%2F...
  String? extractVlessFromDeepLink(Uri deepLink) {
    try {
      final link = deepLink.queryParameters['link'];
      if (link == null || link.isEmpty) return null;
      return Uri.decodeComponent(link);
    } catch (_) {
      return null;
    }
  }
}
