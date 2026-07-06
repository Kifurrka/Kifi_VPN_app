import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/storage/hive_box_opener.dart';
import 'package:vless_vpn_app/core/utils/vk_turn_link_parser.dart';
import 'package:vless_vpn_app/core/utils/vk_turn_proxy_subscription_importer.dart';
import 'package:vless_vpn_app/services/tunnel_config_storage.dart';

void main() {
  group('VkTurnProxySubscriptionImporter', () {
    test('detects vk-turn subscription URLs', () {
      expect(
        VkTurnProxySubscriptionImporter.isVkTurnProxySubscriptionUrl(
          'https://bot.example.com/vk-turn/sub?token=abc',
        ),
        isTrue,
      );
      expect(
        VkTurnProxySubscriptionImporter.isVkTurnProxySubscriptionUrl(
          'https://bot.example.com/sub?type=vk_turn',
        ),
        isTrue,
      );
      expect(
        VkTurnProxySubscriptionImporter.isVkTurnProxySubscriptionUrl(
          'https://bot.example.com/sub?unlock=vk-turn',
        ),
        isTrue,
      );
      expect(
        VkTurnProxySubscriptionImporter.isVkTurnProxySubscriptionUrl(
          'https://bot.example.com/sub?token=abc',
        ),
        isFalse,
      );
    });

    test('detects inline unlock payloads', () {
      expect(
        VkTurnProxySubscriptionImporter.isInlineUnlockPayload(
          AppConstants.vkTurnProxyUnlockDeepLinkStub,
        ),
        isTrue,
      );
      expect(
        VkTurnProxySubscriptionImporter.isInlineUnlockPayload(
          'vpnapp://unlock/vk-turn',
        ),
        isTrue,
      );
      expect(
        VkTurnProxySubscriptionImporter.isInlineUnlockPayload(
          '{"type":"vk_turn","server":"1.2.3.4"}',
        ),
        isTrue,
      );
      expect(
        VkTurnProxySubscriptionImporter.isInlineUnlockPayload('vless://abc'),
        isFalse,
      );
    });

    test('detects vk-turn links', () {
      final payload = base64Url.encode(utf8.encode(jsonEncode({
        'server_ip': '1.2.3.4',
        'turn_port': 56000,
        'turn_mode': 'wb',
        'turn_peer_type': 'proxy_v2',
        'wg_private_key': 'priv',
        'wg_peer_public_key': 'pub',
      })));
      final link = '${AppConstants.vkTurnScheme}://$payload#test';
      expect(VkTurnLinkParser.isVkTurnLink(link), isTrue);
      expect(
        VkTurnProxySubscriptionImporter.isInlineUnlockPayload(link),
        isTrue,
      );
    });

    setUp(() async {
      Hive.init('./.dart_tool/test_hive_vk_turn_importer');
      await openHiveBoxSafely<dynamic>(AppConstants.settingsBoxName);
      await Hive.box<dynamic>(AppConstants.settingsBoxName).clear();
    });

    tearDown(() async {
      await Hive.deleteBoxFromDisk(AppConstants.settingsBoxName);
    });

    test('stream_count defaults to 16 when missing from JSON', () async {
      final storage = TunnelConfigStorage.instance;
      await storage.saveStreamCount(8);

      final importer = VkTurnProxySubscriptionImporter();
      final config = importer.debugConfigFromJson({
        'server_ip': '1.2.3.4',
        'wg_private_key': 'priv',
        'wg_peer_public_key': 'pub',
        'vk_link': 'https://vk.com/call/join/x',
      });

      expect(config, isNotNull);
      expect(config!.streamCount, AppConstants.vkTurnProxyDefaultStreams);
    });

    test('stream_count from JSON is clamped to max', () {
      final importer = VkTurnProxySubscriptionImporter();
      final config = importer.debugConfigFromJson({
        'server_ip': '1.2.3.4',
        'stream_count': 999,
      });

      expect(config, isNotNull);
      expect(config!.streamCount, AppConstants.vkTurnProxyMaxStreams);
    });
  });
}
