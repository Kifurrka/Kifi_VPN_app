import 'dart:convert';

import 'package:uuid/uuid.dart';
import 'package:vless_vpn_app/core/errors/exceptions.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';

/// Parses a vmess:// link (base64-encoded JSON) into a [Server].
class VmessParser {
  const VmessParser();

  Server parse(String rawLink) {
    final trimmed = rawLink.trim();
    if (!trimmed.toLowerCase().startsWith('vmess://')) {
      throw const InvalidLinkException('Link must start with vmess://');
    }

    final payload = trimmed.substring('vmess://'.length).trim();
    if (payload.isEmpty) {
      throw const InvalidLinkException('Empty vmess payload');
    }

    try {
      final json = _decodePayload(payload);
      return _fromJson(json);
    } on InvalidLinkException {
      rethrow;
    } catch (e) {
      throw InvalidLinkException('Failed to parse vmess link: $e');
    }
  }

  Map<String, dynamic> _decodePayload(String payload) {
    final normalized = payload.replaceAll('-', '+').replaceAll('_', '/');
    final padded = normalized.padRight(
      normalized.length + (4 - normalized.length % 4) % 4,
      '=',
    );

    try {
      final decoded = utf8.decode(base64.decode(padded));
      final json = jsonDecode(decoded);
      if (json is! Map<String, dynamic>) {
        throw const InvalidLinkException('VMess payload is not a JSON object');
      }
      return json;
    } catch (e) {
      if (e is InvalidLinkException) rethrow;
      throw InvalidLinkException('Invalid vmess base64/JSON: $e');
    }
  }

  Server _fromJson(Map<String, dynamic> json) {
    final address = (json['add'] as String?)?.trim() ?? '';
    final portRaw = json['port'];
    final port = switch (portRaw) {
      int v => v,
      String s => int.tryParse(s) ?? 0,
      _ => 0,
    };
    final uuid = (json['id'] as String?)?.trim() ?? '';

    if (address.isEmpty || port == 0 || uuid.isEmpty) {
      throw const InvalidLinkException('VMess link missing add, port, or id');
    }

    final name = (json['ps'] as String?)?.trim();
    final network = (json['net'] as String?)?.trim().toLowerCase() ?? 'tcp';
    final rawPath = (json['path'] as String?)?.trim() ?? '';
    final path = _decodePath(rawPath);
    final host = (json['host'] as String?)?.trim() ?? '';
    final sni = (json['sni'] as String?)?.trim() ?? '';
    final tlsFlag = (json['tls'] as String?)?.trim().toLowerCase() ?? '';
    final hasTls = tlsFlag == 'tls' || tlsFlag == 'true' || sni.isNotEmpty;

    final aidRaw = json['aid'];
    final alterId = switch (aidRaw) {
      int v => v,
      String s => int.tryParse(s) ?? 0,
      _ => 0,
    };

    final encryption = (json['scy'] as String?)?.trim();
    final scy = (encryption == null || encryption.isEmpty) ? 'auto' : encryption;

    final allowInsecure = json['allowInsecure'] == 1 ||
        json['allowInsecure'] == true ||
        (json['insecure'] as String?)?.trim().toLowerCase() == '1';
    final fp = (json['fp'] as String?)?.trim() ?? '';

    final serverName = sni.isNotEmpty
        ? sni
        : (host.isNotEmpty ? host : address);

    return Server(
      id: const Uuid().v4(),
      name: (name != null && name.isNotEmpty) ? name : '$address:$port',
      address: address,
      port: port,
      uuid: uuid,
      security: hasTls ? 'tls' : '',
      serverName: serverName,
      network: network,
      protocol: Server.protocolVmess,
      wsPath: path,
      wsHost: host,
      alterId: alterId,
      encryption: scy,
      fingerprint: fp,
      tlsInsecure: allowInsecure,
    );
  }

  String _decodePath(String raw) {
    if (raw.isEmpty) return raw;
    try {
      return Uri.decodeComponent(raw);
    } catch (_) {
      return raw;
    }
  }
}
