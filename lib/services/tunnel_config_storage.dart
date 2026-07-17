import 'package:hive_flutter/hive_flutter.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/models/tunnel_config.dart';

/// Persists VK TURN proxy form fields and advanced settings in Hive.
class TunnelConfigStorage {
  TunnelConfigStorage._();

  static final TunnelConfigStorage instance = TunnelConfigStorage._();
  bool _legacyMigrated = false;

  Box<dynamic> get _box => Hive.box<dynamic>(AppConstants.settingsBoxName);

  Future<void> ensureLegacyMigration() async {
    if (_legacyMigrated) return;
    _legacyMigrated = true;

    Future<void> migrate(String legacyKey, String newKey) async {
      if (_box.containsKey(newKey)) return;
      final legacy = _box.get(legacyKey);
      if (legacy is String && legacy.isNotEmpty) {
        await _box.put(newKey, legacy);
      }
    }

    await migrate(
      AppConstants.legacyVkBridgeVpsIPKey,
      AppConstants.tunnelVpsIpKey,
    );
    await migrate(
      AppConstants.legacyVkBridgeUuidKey,
      AppConstants.tunnelSessionUuidKey,
    );
    await migrate(
      AppConstants.legacyVkBridgeJoinHashKey,
      AppConstants.tunnelVkLinkKey,
    );
  }

  String get serverAddress =>
      (_box.get(AppConstants.tunnelVpsIpKey) as String?) ?? '';

  String get sessionUuid =>
      (_box.get(AppConstants.tunnelSessionUuidKey) as String?) ?? '';

  String get vkCallLink =>
      (_box.get(AppConstants.tunnelVkLinkKey) as String?) ?? '';

  String get wgPrivateKey =>
      (_box.get(AppConstants.tunnelWgPrivateKeyKey) as String?) ?? '';

  String get wgPeerPublicKey =>
      (_box.get(AppConstants.tunnelWgPeerPublicKeyKey) as String?) ?? '';

  String get wgLocalAddress =>
      (_box.get(AppConstants.tunnelWgLocalAddressKey) as String?) ??
      '10.0.0.2/32';

  bool get useWb => _box.get(AppConstants.tunnelUseWbKey) as bool? ?? false;

  int get streamCount =>
      (_box.get(AppConstants.tunnelStreamCountKey) as int? ??
              AppConstants.vkTurnProxyDefaultStreams)
          .clamp(1, AppConstants.vkTurnProxyMaxStreams);

  bool get turnUdp => _box.get(AppConstants.tunnelTurnUdpKey) as bool? ?? false;

  String get turnHostOverride =>
      (_box.get(AppConstants.tunnelTurnHostKey) as String?) ?? '';

  String get turnPortOverride =>
      (_box.get(AppConstants.tunnelTurnPortKey) as String?) ?? '';

  bool get manualCaptcha =>
      _box.get(AppConstants.tunnelManualCaptchaKey) as bool? ?? false;

  bool get debug => _box.get(AppConstants.tunnelDebugKey) as bool? ?? false;

  bool get noDtls => _box.get(AppConstants.tunnelNoDtlsKey) as bool? ?? false;

  /// VK TURN tile collapsed to a thin strip in the server list.
  bool get tileCollapsed =>
      _box.get(AppConstants.tunnelTileCollapsedKey) as bool? ?? false;

  int get mtu =>
      _box.get(AppConstants.tunnelMtuKey) as int? ??
      AppConstants.vkTurnProxyMtu;

  int get turnPort =>
      _box.get(AppConstants.tunnelProfileTurnPortKey) as int? ??
      AppConstants.vkTurnProxyServerPort;

  String get turnMode =>
      (_box.get(AppConstants.tunnelTurnModeKey) as String?) ?? 'vk_link';

  String get turnPeerType =>
      (_box.get(AppConstants.tunnelTurnPeerTypeKey) as String?) ?? 'proxy_v2';

  String get profileName =>
      (_box.get(AppConstants.tunnelProfileNameKey) as String?) ?? '';

  String get dnsServer {
    final stored = (_box.get(AppConstants.tunnelDnsServerKey) as String?)?.trim();
    if (stored != null && stored.isNotEmpty) return stored;
    return AppConstants.vkTurnProxyDefaultDns;
  }

  bool get hasProfile {
    final mode = turnMode;
    return wgPrivateKey.isNotEmpty &&
        wgPeerPublicKey.isNotEmpty &&
        serverAddress.isNotEmpty &&
        (mode == 'wb' || vkCallLink.isNotEmpty);
  }

  TunnelConfig get config => TunnelConfig(
        serverAddress: serverAddress,
        sessionUuid: sessionUuid,
        vkCallLink: vkCallLink,
        wgPrivateKey: wgPrivateKey,
        wgPeerPublicKey: wgPeerPublicKey,
        wgLocalAddress: wgLocalAddress,
        useWb: useWb,
        streamCount: streamCount,
        turnUdp: turnUdp,
        turnHostOverride: turnHostOverride,
        turnPortOverride: turnPortOverride,
        manualCaptcha: manualCaptcha,
        debug: debug,
        noDtls: noDtls,
        mtu: mtu,
        turnPort: turnPort,
        turnMode: turnMode,
        turnPeerType: turnPeerType,
        profileName: profileName,
        dnsServer: dnsServer,
      );

  Future<void> saveServerAddress(String value) =>
      _box.put(AppConstants.tunnelVpsIpKey, value.trim());

  Future<void> saveSessionUuid(String value) =>
      _box.put(AppConstants.tunnelSessionUuidKey, value.trim());

  Future<void> saveVkCallLink(String value) =>
      _box.put(AppConstants.tunnelVkLinkKey, value.trim());

  Future<void> saveWgPrivateKey(String value) =>
      _box.put(AppConstants.tunnelWgPrivateKeyKey, value.trim());

  Future<void> saveWgPeerPublicKey(String value) =>
      _box.put(AppConstants.tunnelWgPeerPublicKeyKey, value.trim());

  Future<void> saveWgLocalAddress(String value) =>
      _box.put(AppConstants.tunnelWgLocalAddressKey, value.trim());

  Future<void> saveUseWb(bool value) =>
      _box.put(AppConstants.tunnelUseWbKey, value);

  Future<void> saveStreamCount(int value) => _box.put(
        AppConstants.tunnelStreamCountKey,
        value.clamp(1, AppConstants.vkTurnProxyMaxStreams),
      );

  Future<void> saveTurnUdp(bool value) =>
      _box.put(AppConstants.tunnelTurnUdpKey, value);

  Future<void> saveTurnHostOverride(String value) =>
      _box.put(AppConstants.tunnelTurnHostKey, value.trim());

  Future<void> saveTurnPortOverride(String value) =>
      _box.put(AppConstants.tunnelTurnPortKey, value.trim());

  Future<void> saveManualCaptcha(bool value) =>
      _box.put(AppConstants.tunnelManualCaptchaKey, value);

  Future<void> saveDebug(bool value) => _box.put(AppConstants.tunnelDebugKey, value);

  Future<void> saveNoDtls(bool value) => _box.put(AppConstants.tunnelNoDtlsKey, value);

  Future<void> saveTileCollapsed(bool value) =>
      _box.put(AppConstants.tunnelTileCollapsedKey, value);

  Future<void> saveMtu(int value) => _box.put(
        AppConstants.tunnelMtuKey,
        AppConstants.snapVkTurnMtu(value),
      );

  Future<void> saveTurnPort(int value) =>
      _box.put(AppConstants.tunnelProfileTurnPortKey, value);

  Future<void> saveTurnMode(String value) =>
      _box.put(AppConstants.tunnelTurnModeKey, value.trim());

  Future<void> saveTurnPeerType(String value) =>
      _box.put(AppConstants.tunnelTurnPeerTypeKey, value.trim());

  Future<void> saveProfileName(String value) =>
      _box.put(AppConstants.tunnelProfileNameKey, value.trim());

  Future<void> saveDnsServer(String value) =>
      _box.put(AppConstants.tunnelDnsServerKey, value.trim());

  /// Removes imported vk-turn profile (subscription delete).
  Future<void> clearProfile() async {
    const keys = [
      AppConstants.tunnelProfileNameKey,
      AppConstants.tunnelVpsIpKey,
      AppConstants.tunnelSessionUuidKey,
      AppConstants.tunnelVkLinkKey,
      AppConstants.tunnelWgPrivateKeyKey,
      AppConstants.tunnelWgPeerPublicKeyKey,
      AppConstants.tunnelWgLocalAddressKey,
      AppConstants.tunnelProfileTurnPortKey,
      AppConstants.tunnelTurnModeKey,
      AppConstants.tunnelTurnPeerTypeKey,
      AppConstants.tunnelDnsServerKey,
      AppConstants.tunnelUseWbKey,
      AppConstants.tunnelStreamCountKey,
      AppConstants.tunnelTurnUdpKey,
      AppConstants.tunnelTurnHostKey,
      AppConstants.tunnelTurnPortKey,
      AppConstants.tunnelManualCaptchaKey,
      AppConstants.tunnelDebugKey,
      AppConstants.tunnelNoDtlsKey,
      AppConstants.tunnelMtuKey,
      // Legacy HY2 keys from prior builds
      'tunnel_hy2_auth_str',
      'tunnel_hy2_server_port',
      'tunnel_up_mbps',
      'tunnel_down_mbps',
    ];
    for (final key in keys) {
      await _box.delete(key);
    }
  }

  Future<void> saveAll(TunnelConfig config) async {
    await saveServerAddress(config.serverAddress);
    await saveSessionUuid(config.sessionUuid);
    await saveVkCallLink(config.vkCallLink);
    await saveWgPrivateKey(config.wgPrivateKey);
    await saveWgPeerPublicKey(config.wgPeerPublicKey);
    await saveWgLocalAddress(config.wgLocalAddress);
    await saveUseWb(config.useWb);
    await saveStreamCount(config.streamCount);
    await saveTurnUdp(config.turnUdp);
    await saveTurnHostOverride(config.turnHostOverride);
    await saveTurnPortOverride(config.turnPortOverride);
    await saveManualCaptcha(config.manualCaptcha);
    await saveDebug(config.debug);
    await saveNoDtls(config.noDtls);
    await saveMtu(config.mtu);
    await saveTurnPort(config.turnPort);
    await saveTurnMode(config.turnMode);
    await saveTurnPeerType(config.turnPeerType);
    await saveProfileName(config.profileName);
    await saveDnsServer(config.dnsServer);
  }
}
