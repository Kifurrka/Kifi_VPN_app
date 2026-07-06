import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/errors/exceptions.dart';
import 'package:vless_vpn_app/core/services/vk_turn_proxy_access_service.dart';
import 'package:vless_vpn_app/core/utils/incoming_app_link.dart';
import 'package:vless_vpn_app/core/utils/subscription_fetcher.dart';
import 'package:vless_vpn_app/core/utils/vk_turn_link_parser.dart';
import 'package:vless_vpn_app/models/tunnel_config.dart';
import 'package:vless_vpn_app/services/tunnel_config_storage.dart';

/// Imports VK TURN unlock/config from https subscription URLs or inline payloads.
class VkTurnProxySubscriptionImporter {
  final Dio _dio;
  final VkTurnProxyAccessService _access;

  VkTurnProxySubscriptionImporter({
    Dio? dio,
    VkTurnProxyAccessService? access,
  })  : _dio = dio ?? Dio(),
        _access = access ?? const VkTurnProxyAccessService();

  static bool isVkTurnProxySubscriptionUrl(String url) {
    final trimmed = url.trim();
    if (!SubscriptionFetcher.isSubscriptionUrl(trimmed)) return false;

    final uri = Uri.tryParse(trimmed);
    if (uri == null) return false;

    final path = uri.path.toLowerCase();
    if (path.contains('vk-turn') || path.contains('vkturn')) return true;

    final type = uri.queryParameters['type']?.toLowerCase();
    if (type == 'vk_turn' || type == 'vk-turn') return true;

    final unlock = uri.queryParameters['unlock']?.toLowerCase();
    return unlock == 'vk-turn' || unlock == 'vk_turn';
  }

  static bool isInlineUnlockPayload(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return false;

    if (VkTurnLinkParser.isVkTurnLink(trimmed)) return true;

    final uri = Uri.tryParse(trimmed);
    if (uri != null && IncomingAppLink.isVkTurnProxyUnlock(uri)) return true;

    if (trimmed == AppConstants.vkTurnProxyUnlockDeepLinkStub) return true;

    return _parseJson(trimmed)?['type'] == 'vk_turn' ||
        trimmed.toLowerCase().contains('kifi-vk-turn');
  }

  Future<void> importUnlockLink(String input) async {
    final trimmed = input.trim();
    if (VkTurnLinkParser.isVkTurnLink(trimmed)) {
      final config = const VkTurnLinkParser().parse(trimmed);
      await _access.unlock(config: config);
      await TunnelConfigStorage.instance.saveAll(config);
      return;
    }
    final config = _configFromPayload(input);
    await _access.unlock(config: config);
    if (config != null) {
      await TunnelConfigStorage.instance.saveAll(config);
    }
  }

  Future<void> importSubscriptionUrl(String url) async {
    if (!isVkTurnProxySubscriptionUrl(url)) {
      throw SubscriptionException('Not a VK TURN subscription URL');
    }

    try {
      final response = await _dio.get<String>(
        url.trim(),
        options: Options(
          headers: {
            'User-Agent': 'v2rayN/6.0',
            'Accept': '*/*',
          },
          receiveTimeout: const Duration(seconds: 15),
          sendTimeout: const Duration(seconds: 10),
        ),
      );
      final body = response.data ?? '';
      if (body.trim().isEmpty) {
        throw SubscriptionException('VK TURN subscription returned empty body');
      }
      final config = _configFromPayload(body);
      await _access.unlock(config: config);
      if (config != null) {
        await TunnelConfigStorage.instance.saveAll(config);
      }
    } on SubscriptionException {
      rethrow;
    } on DioException catch (e) {
      throw SubscriptionException(_dioMessage(e));
    } catch (e) {
      throw SubscriptionException('Failed to import VK TURN subscription: $e');
    }
  }

  TunnelConfig? _configFromPayload(String payload) {
    final trimmed = payload.trim();
    if (trimmed.isEmpty) return null;

    if (VkTurnLinkParser.isVkTurnLink(trimmed)) {
      return const VkTurnLinkParser().parse(trimmed);
    }

    final json = _parseJson(trimmed);
    if (json != null) {
      return _configFromJson(json);
    }

    final lines = trimmed.split(RegExp(r'[\r\n]+'));
    final values = <String, String>{};
    for (final line in lines) {
      final part = line.trim();
      if (part.isEmpty || part.startsWith('#')) continue;
      final eq = part.indexOf('=');
      if (eq <= 0) continue;
      values[part.substring(0, eq).trim().toLowerCase()] =
          part.substring(eq + 1).trim();
    }
    if (values.isEmpty) return null;

    final storage = TunnelConfigStorage.instance.config;
    return storage.copyWith(
      serverAddress: values['server'] ?? values['vps'] ?? storage.serverAddress,
      sessionUuid: values['uuid'] ?? storage.sessionUuid,
      vkCallLink: values['vk_link'] ?? values['vklink'] ?? storage.vkCallLink,
      wgPeerPublicKey:
          values['wg_peer_public_key'] ?? values['wg_pubkey'] ?? storage.wgPeerPublicKey,
      wgPrivateKey: values['wg_private_key'] ?? storage.wgPrivateKey,
      wgLocalAddress: values['wg_local_address'] ?? storage.wgLocalAddress,
      dnsServer: values['dns'] ?? storage.dnsServer,
      useWb: _parseBool(values['use_wb']) ?? storage.useWb,
    );
  }

  TunnelConfig? _configFromJson(Map<String, dynamic> json) {
    final storage = TunnelConfigStorage.instance.config;
    final turnMode = _string(json['turn_mode'] ?? json['turnMode']);
    final turnPeerType =
        _string(json['turn_peer_type'] ?? json['turnPeerType']) ??
            storage.turnPeerType;
    final legacyNoDtls = json['no_dtls'] == true || json['noDtls'] == true;

    return storage.copyWith(
      serverAddress:
          _string(json['server_ip'] ?? json['server'] ?? json['vps']) ??
              storage.serverAddress,
      sessionUuid: _string(json['session_uuid'] ?? json['uuid']) ??
          storage.sessionUuid,
      vkCallLink: _string(json['vk_link'] ?? json['vkLink']) ??
          storage.vkCallLink,
      wgPeerPublicKey:
          _string(json['wg_peer_public_key'] ?? json['wgPeerPublicKey']) ??
              storage.wgPeerPublicKey,
      wgPrivateKey:
          _string(json['wg_private_key'] ?? json['wgPrivateKey']) ??
              storage.wgPrivateKey,
      wgLocalAddress:
          _string(json['wg_local_address'] ?? json['wgLocalAddress']) ??
              storage.wgLocalAddress,
      useWb: turnMode == 'wb' ||
          json['use_wb'] == true ||
          json['useWb'] == true ||
          storage.useWb,
      streamCount: (_parseInt(json['stream_count'] ?? json['streamCount']) ??
              AppConstants.vkTurnProxyDefaultStreams)
          .clamp(1, AppConstants.vkTurnProxyMaxStreams),
      turnUdp: json['turn_udp'] == true || json['turnUdp'] == true,
      turnHostOverride:
          _string(json['turn_host_override'] ?? json['turnHostOverride']) ??
              storage.turnHostOverride,
      turnPortOverride:
          _string(json['turn_port_override'] ?? json['turnPortOverride']) ??
              storage.turnPortOverride,
      manualCaptcha: json['manual_captcha'] == true,
      debug: json['debug'] == true,
      noDtls: turnPeerType == 'wireguard' || legacyNoDtls,
      mtu: _parseInt(json['mtu']) ?? storage.mtu,
      turnPort: _parseInt(json['turn_port'] ?? json['turnPort']) ??
          storage.turnPort,
      turnMode: turnMode ?? storage.turnMode,
      turnPeerType: turnPeerType,
      profileName:
          _string(json['profile_name'] ?? json['profileName']) ??
              storage.profileName,
      dnsServer:
          _string(json['dns']) ?? storage.dnsServer,
    );
  }

  @visibleForTesting
  TunnelConfig? debugConfigFromJson(Map<String, dynamic> json) =>
      _configFromJson(json);

  static Map<String, dynamic>? _parseJson(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return null;
  }

  static String? _string(Object? value) {
    if (value == null) return null;
    final text = value.toString().trim();
    return text.isEmpty ? null : text;
  }

  static int? _parseInt(Object? value) {
    if (value == null) return null;
    if (value is int) return value;
    return int.tryParse(value.toString());
  }

  static bool? _parseBool(String? raw) {
    if (raw == null) return null;
    switch (raw.toLowerCase()) {
      case '1':
      case 'true':
      case 'yes':
        return true;
      case '0':
      case 'false':
      case 'no':
        return false;
      default:
        return null;
    }
  }

  String _dioMessage(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return 'Connection timed out. Check server address.';
      case DioExceptionType.badResponse:
        return 'Server returned ${e.response?.statusCode}. Check your link.';
      case DioExceptionType.connectionError:
        return 'Cannot reach server. Check internet connection.';
      default:
        return 'Network error: ${e.message}';
    }
  }
}
