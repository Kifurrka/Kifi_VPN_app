import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/storage/hive_box_opener.dart';
import 'package:vless_vpn_app/services/tunnel_config_storage.dart';

void main() {
  setUp(() async {
    Hive.init('./.dart_tool/test_hive');
    await openHiveBoxSafely<dynamic>(AppConstants.settingsBoxName);
    await Hive.box<dynamic>(AppConstants.settingsBoxName).clear();
  });

  tearDown(() async {
    await Hive.deleteBoxFromDisk(AppConstants.settingsBoxName);
  });

  test('migrates legacy vk_bridge keys to tunnel keys', () async {
    final box = Hive.box<dynamic>(AppConstants.settingsBoxName);
    await box.put(AppConstants.legacyVkBridgeVpsIPKey, '203.0.113.5');
    await box.put(AppConstants.legacyVkBridgeUuidKey, 'abc-def');
    await box.put(AppConstants.legacyVkBridgeJoinHashKey, 'https://vk.com/call/join/hash');

    await TunnelConfigStorage.instance.ensureLegacyMigration();

    expect(TunnelConfigStorage.instance.serverAddress, '203.0.113.5');
    expect(TunnelConfigStorage.instance.sessionUuid, 'abc-def');
    expect(
      TunnelConfigStorage.instance.vkCallLink,
      'https://vk.com/call/join/hash',
    );
  });

  test('persists advanced vk turn proxy settings', () async {
    final storage = TunnelConfigStorage.instance;
    await storage.saveStreamCount(2);
    await storage.saveTurnUdp(true);
    await storage.saveManualCaptcha(true);
    await storage.saveNoDtls(false);
    await storage.saveTurnHostOverride('1.2.3.4');
    await storage.saveTurnPortOverride('3478');
    await storage.saveMtu(1320);

    expect(storage.streamCount, 2);
    expect(storage.turnUdp, isTrue);
    expect(storage.manualCaptcha, isTrue);
    expect(storage.noDtls, isFalse);
    expect(storage.turnHostOverride, '1.2.3.4');
    expect(storage.turnPortOverride, '3478');
    expect(storage.mtu, 1320);
  });

  test('persists vk-turn WG profile fields', () async {
    final storage = TunnelConfigStorage.instance;
    await storage.saveServerAddress('10.0.0.1');
    await storage.saveWgPrivateKey('client-priv');
    await storage.saveWgPeerPublicKey('server-pub');
    await storage.saveWgLocalAddress('10.0.0.2/32');
    await storage.saveTurnPort(56001);
    await storage.saveTurnMode('wb');
    await storage.saveTurnPeerType('proxy_v2');
    await storage.saveProfileName('Mask Tunnel');
    await storage.saveDnsServer('9.9.9.9');

    expect(storage.wgPrivateKey, 'client-priv');
    expect(storage.wgPeerPublicKey, 'server-pub');
    expect(storage.wgLocalAddress, '10.0.0.2/32');
    expect(storage.turnPort, 56001);
    expect(storage.turnMode, 'wb');
    expect(storage.turnPeerType, 'proxy_v2');
    expect(storage.profileName, 'Mask Tunnel');
    expect(storage.dnsServer, '9.9.9.9');
    expect(storage.config.isWgProfile, isTrue);
    expect(storage.config.peerAddr, '10.0.0.1:56001');
    expect(storage.manualCaptcha, isFalse);
  });

  test('manualCaptcha defaults false when unset', () async {
    final storage = TunnelConfigStorage.instance;
    await storage.saveWgPrivateKey('priv');
    await storage.saveWgPeerPublicKey('pub');
    await storage.saveServerAddress('1.2.3.4');
    await storage.saveTurnMode('wb');
    expect(storage.manualCaptcha, isFalse);
    await storage.saveManualCaptcha(true);
    expect(storage.manualCaptcha, isTrue);
  });

  test('peerAddr ignores turnPortOverride (TURN VK port)', () async {
    final storage = TunnelConfigStorage.instance;
    await storage.saveServerAddress('88.218.122.81');
    await storage.saveTurnPort(56000);
    await storage.saveTurnPortOverride('3478');
    await storage.saveWgPrivateKey('priv');
    await storage.saveWgPeerPublicKey('pub');
    await storage.saveTurnMode('wb');

    expect(storage.config.peerAddr, '88.218.122.81:56000');
  });

  test('clearProfile removes WG keys', () async {
    final storage = TunnelConfigStorage.instance;
    await storage.saveServerAddress('10.0.0.1');
    await storage.saveWgPrivateKey('client-priv');
    await storage.saveWgPeerPublicKey('server-pub');
    await storage.saveTurnMode('wb');
    expect(storage.hasProfile, isTrue);

    await storage.clearProfile();

    expect(storage.hasProfile, isFalse);
    expect(storage.wgPrivateKey, isEmpty);
    expect(storage.wgPeerPublicKey, isEmpty);
  });
}
