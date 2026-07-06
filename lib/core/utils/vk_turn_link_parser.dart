import 'dart:convert';

import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/errors/exceptions.dart';
import 'package:vless_vpn_app/core/utils/vk_turn_wg_key_log.dart';
import 'package:vless_vpn_app/models/tunnel_config.dart';
import 'package:uuid/uuid.dart';

/// Parses `vk-turn://<BASE64_JSON>#TunnelName` links from the Telegram bot.
class VkTurnLinkParser {
  const VkTurnLinkParser();

  static bool isVkTurnLink(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return false;
    return trimmed.toLowerCase().startsWith('${AppConstants.vkTurnScheme}://');
  }

  TunnelConfig parse(String rawLink) {
    final trimmed = rawLink.trim();
    if (!isVkTurnLink(trimmed)) {
      throw const InvalidLinkException('Link must start with vk-turn://');
    }

    final payload = _extractBase64Payload(trimmed);
    if (payload.isEmpty) {
      throw const InvalidLinkException('Missing Base64 JSON payload');
    }

    Map<String, dynamic> json;
    try {
      final bytes = _decodeBase64Payload(payload);
      final decoded = utf8.decode(bytes);
      final parsed = jsonDecode(decoded);
      if (parsed is! Map) {
        throw const FormatException('expected JSON object');
      }
      json = Map<String, dynamic>.from(parsed);
    } catch (e) {
      throw InvalidLinkException('Invalid vk-turn payload: $e');
    }

    final serverIp = _requireString(json, 'server_ip');
    final turnMode = _requireString(json, 'turn_mode').toLowerCase();
    if (turnMode != 'vk_link' && turnMode != 'wb') {
      throw InvalidLinkException('turn_mode must be vk_link or wb');
    }

    final wgPrivateKey = _requireString(json, 'wg_private_key');
    final wgPeerPublicKey = _requireString(json, 'wg_peer_public_key');

    final vkLink = _optionalString(json['vk_link']) ?? '';
    if (turnMode == 'vk_link' && vkLink.isEmpty) {
      throw const InvalidLinkException('vk_link is required for vk_link mode');
    }

    final turnPeerType =
        _optionalString(json['turn_peer_type'])?.toLowerCase() ?? 'proxy_v2';
    if (!{'proxy_v2', 'proxy_v1', 'wireguard'}.contains(turnPeerType)) {
      throw InvalidLinkException(
        'turn_peer_type must be proxy_v2, proxy_v1, or wireguard',
      );
    }

    final legacyNoDtls = json['no_dtls'] == true;
    final noDtls = turnPeerType == 'wireguard' || legacyNoDtls;

    final sessionUuid =
        _optionalString(json['session_uuid']) ?? const Uuid().v4();

    final fragment = _extractFragment(trimmed);
    final profileName = fragment.isNotEmpty ? fragment : 'VK TURN';

    final config = TunnelConfig(
      serverAddress: serverIp,
      sessionUuid: sessionUuid,
      vkCallLink: vkLink,
      wgPrivateKey: wgPrivateKey,
      wgPeerPublicKey: wgPeerPublicKey,
      wgLocalAddress:
          _optionalString(json['wg_local_address']) ?? '10.0.0.2/32',
      useWb: turnMode == 'wb',
      streamCount: _parseInt(
        json['stream_count'],
        fallback: AppConstants.vkTurnProxyDefaultStreams,
      ),
      turnUdp: json['turn_udp'] == true,
      turnHostOverride: _optionalString(json['turn_host_override']) ?? '',
      turnPortOverride: _optionalString(json['turn_port_override']) ?? '',
      manualCaptcha: json['manual_captcha'] == true,
      debug: json['debug'] == true,
      noDtls: noDtls,
      mtu: _parseInt(json['mtu'], fallback: AppConstants.vkTurnProxyMtu).clamp(
        AppConstants.vkTurnProxyMinMtu,
        AppConstants.vkTurnProxyMaxMtu,
      ),
      turnPort: _parseInt(json['turn_port'], fallback: 56000),
      turnMode: turnMode,
      turnPeerType: turnPeerType,
      profileName: profileName,
      dnsServer: _optionalString(json['dns']) ?? AppConstants.vkTurnProxyDefaultDns,
    );
    VkTurnWgKeyLog.logFromConfig(config);
    return config;
  }

  static List<int> _decodeBase64Payload(String payload) {
    try {
      return base64Url.decode(payload);
    } catch (_) {}

    final normalized = payload.replaceAll('-', '+').replaceAll('_', '/');
    final padLen = (4 - normalized.length % 4) % 4;
    final padded = normalized.padRight(normalized.length + padLen, '=');
    return base64.decode(padded);
  }

  static String _extractBase64Payload(String raw) {
    final scheme = '${AppConstants.vkTurnScheme}://';
    if (!raw.toLowerCase().startsWith(scheme)) return '';
    var rest = raw.substring(scheme.length);
    final hash = rest.indexOf('#');
    if (hash >= 0) {
      rest = rest.substring(0, hash);
    }
    if (rest.startsWith('/')) {
      rest = rest.substring(1);
    }
    return rest.trim();
  }

  static String _extractFragment(String raw) {
    final hash = raw.indexOf('#');
    if (hash < 0 || hash >= raw.length - 1) return '';
    return Uri.decodeComponent(raw.substring(hash + 1));
  }

  static String _requireString(Map<String, dynamic> json, String key) {
    final value = _optionalString(json[key]);
    if (value == null || value.isEmpty) {
      throw InvalidLinkException('Missing required field: $key');
    }
    return value;
  }

  static String? _optionalString(Object? value) {
    if (value == null) return null;
    final text = value.toString().trim();
    return text.isEmpty ? null : text;
  }

  static int _parseInt(Object? value, {required int fallback}) {
    if (value == null) return fallback;
    if (value is int) return value;
    return int.tryParse(value.toString()) ?? fallback;
  }
}
