import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/domain/entities/dev_settings.dart';
import 'package:vless_vpn_app/domain/entities/ping_target.dart';

void main() {
  group('DevSettings pingNodeEnabled', () {
    test('defaults to false', () {
      expect(DevSettings.defaults.pingNodeEnabled, isFalse);
    });

    test('copyWith updates pingNodeEnabled', () {
      final updated =
          DevSettings.defaults.copyWith(pingNodeEnabled: false);
      expect(updated.pingNodeEnabled, isFalse);
    });
  });

  group('DevSettings vkTurnProxy access', () {
    test('defaults to visible and locked', () {
      expect(DevSettings.defaults.vkTurnProxySectionVisible, isTrue);
      expect(DevSettings.defaults.vkTurnProxyUnlocked, isFalse);
    });

    test('copyWith updates vk turn flags', () {
      final updated = DevSettings.defaults.copyWith(
        vkTurnProxySectionVisible: false,
        vkTurnProxyUnlocked: true,
      );
      expect(updated.vkTurnProxySectionVisible, isFalse);
      expect(updated.vkTurnProxyUnlocked, isTrue);
    });
  });

  group('PingCacheSnapshot.hasFreshTargetPingFor', () {
    final settings = DevSettings.defaults.copyWith(pingCacheTtlMin: 30);
    final now = DateTime(2025, 1, 1, 12, 0);

    test('returns true for positive cached target ping within TTL', () {
      final cache = PingCacheSnapshot(
        measuredAt: now.subtract(const Duration(minutes: 5)),
        nodePings: const {},
        targetPings: const {'s1': 120},
        pingTarget: PingTarget.telegram,
      );
      expect(cache.hasFreshTargetPingFor('s1', settings, now), isTrue);
    });

    test('returns false when cache TTL expired', () {
      final cache = PingCacheSnapshot(
        measuredAt: now.subtract(const Duration(hours: 2)),
        nodePings: const {},
        targetPings: const {'s1': 120},
        pingTarget: PingTarget.telegram,
      );
      expect(cache.hasFreshTargetPingFor('s1', settings, now), isFalse);
    });

    test('returns false for missing or invalid target ping', () {
      final cache = PingCacheSnapshot(
        measuredAt: now.subtract(const Duration(minutes: 5)),
        nodePings: const {},
        targetPings: const {'s1': null, 's2': 0, 's3': -1},
        pingTarget: PingTarget.telegram,
      );
      expect(cache.hasFreshTargetPingFor('s1', settings, now), isFalse);
      expect(cache.hasFreshTargetPingFor('s2', settings, now), isFalse);
      expect(cache.hasFreshTargetPingFor('s3', settings, now), isFalse);
      expect(cache.hasFreshTargetPingFor('missing', settings, now), isFalse);
    });
  });
}
