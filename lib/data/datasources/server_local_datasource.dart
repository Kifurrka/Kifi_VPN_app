import 'dart:convert';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/utils/ping_delay_normalizer.dart';
import 'package:vless_vpn_app/core/errors/exceptions.dart';
import 'package:vless_vpn_app/data/models/server_model.dart';
import 'package:vless_vpn_app/domain/entities/connection_settings.dart';
import 'package:vless_vpn_app/domain/entities/dev_settings.dart';
import 'package:vless_vpn_app/domain/entities/ping_target.dart';
import 'package:vless_vpn_app/domain/entities/ping_thresholds.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/entities/server_sort_mode.dart';
import 'package:vless_vpn_app/domain/entities/split_tunnel_rule.dart';
import 'package:vless_vpn_app/domain/entities/tspu_audit_settings.dart';

abstract class ServerLocalDatasource {
  Future<List<Server>> getServers();
  Future<void> addServer(Server server);
  Future<void> deleteServer(String id);
  Future<String?> getSelectedServerId();
  Future<void> setSelectedServerId(String id);
  Future<SplitTunnelConfig> getSplitTunnelConfig();
  Future<void> saveSplitTunnelConfig(SplitTunnelConfig config);
  Future<String?> getSubscriptionUrl();
  Future<void> saveSubscriptionUrl(String? url);
  Future<DateTime?> getSubscriptionLastUpdate();
  Future<void> saveSubscriptionLastUpdate(DateTime dt);
  Future<void> clearSubscriptionLastUpdate();
  Future<ConnectionSettings> getConnectionSettings();
  Future<void> saveConnectionSettings(ConnectionSettings settings);
  Future<bool> getPinEnabledApps();
  Future<void> savePinEnabledApps(bool value);
  Future<int> getSubscriptionRefreshIntervalMin();
  Future<void> saveSubscriptionRefreshIntervalMin(int minutes);
  Future<DevSettings> getDevSettings();
  Future<void> saveDevSettings(DevSettings settings);
  Future<bool> isDevSettingsUnlocked();
  Future<void> setDevSettingsUnlocked(bool value);
  Future<List<String>> getSubscriptionGroupOrder();
  Future<void> saveSubscriptionGroupOrder(List<String> order);
  Future<TspuAuditSettings> getTspuAuditSettings();
  Future<void> saveTspuAuditSettings(TspuAuditSettings settings);
  Future<PingCacheSnapshot?> getPingCache();
  Future<void> savePingCache(PingCacheSnapshot cache);
  Future<void> clearPingCache();
  Future<String?> getLastRecommendedServerId();
  Future<void> setLastRecommendedServerId(String? id);
}

class ServerLocalDatasourceImpl implements ServerLocalDatasource {
  Box<ServerModel> get _serversBox => Hive.box<ServerModel>(AppConstants.serversBoxName);
  Box<dynamic> get _settingsBox => Hive.box(AppConstants.settingsBoxName);

  @override
  Future<List<Server>> getServers() async {
    try {
      final servers = <Server>[];
      for (final key in _serversBox.keys) {
        try {
          final model = _serversBox.get(key);
          if (model == null) continue;
          servers.add(model.toEntity());
        } catch (e) {
          // Skip corrupted legacy entries instead of failing the whole box.
          print('Skipping unreadable server entry $key: $e');
        }
      }
      servers.sort((a, b) => b.addedAt.compareTo(a.addedAt));
      return servers;
    } catch (e) {
      throw StorageException('Failed to load servers: $e');
    }
  }

  @override
  Future<void> addServer(Server server) async {
    try {
      final model = ServerModel.fromEntity(server);
      await _serversBox.put(server.id, model);
    } catch (e) {
      throw StorageException('Failed to save server: $e');
    }
  }

  @override
  Future<void> deleteServer(String id) async {
    try {
      await _serversBox.delete(id);
      final selectedId = _settingsBox.get(AppConstants.selectedServerIdKey) as String?;
      if (selectedId == id) {
        await _settingsBox.delete(AppConstants.selectedServerIdKey);
      }
      final lastRecommendedId =
          _settingsBox.get(AppConstants.lastRecommendedServerIdKey) as String?;
      if (lastRecommendedId == id) {
        await _settingsBox.delete(AppConstants.lastRecommendedServerIdKey);
      }
    } catch (e) {
      throw StorageException('Failed to delete server: $e');
    }
  }

  @override
  Future<String?> getSelectedServerId() async {
    return _settingsBox.get(AppConstants.selectedServerIdKey) as String?;
  }

  @override
  Future<void> setSelectedServerId(String id) async {
    await _settingsBox.put(AppConstants.selectedServerIdKey, id);
  }

  @override
  Future<SplitTunnelConfig> getSplitTunnelConfig() async {
    try {
      final modeStr = _settingsBox.get(AppConstants.splitTunnelModeKey) as String?;
      final rulesJson = _settingsBox.get(AppConstants.splitTunnelPackagesKey) as String?;

      final mode = modeStr == 'include'
          ? SplitTunnelMode.includeApps
          : SplitTunnelMode.excludeApps;

      if (rulesJson == null) return SplitTunnelConfig(mode: mode);

      final rawList = jsonDecode(rulesJson) as List<dynamic>;
      final rules = rawList.map((e) {
        final map = e as Map<String, dynamic>;
        return AppRule(
          packageName: map['packageName'] as String,
          appName: map['appName'] as String,
          isEnabled: map['isEnabled'] as bool? ?? false,
        );
      }).toList();

      return SplitTunnelConfig(mode: mode, rules: rules);
    } catch (e) {
      return const SplitTunnelConfig();
    }
  }

  @override
  Future<void> saveSplitTunnelConfig(SplitTunnelConfig config) async {
    final modeStr = config.mode == SplitTunnelMode.includeApps ? 'include' : 'exclude';
    await _settingsBox.put(AppConstants.splitTunnelModeKey, modeStr);

    final rulesJson = jsonEncode(config.rules.map((r) => {
          'packageName': r.packageName,
          'appName': r.appName,
          'isEnabled': r.isEnabled,
        }).toList());
    await _settingsBox.put(AppConstants.splitTunnelPackagesKey, rulesJson);
  }

  @override
  Future<String?> getSubscriptionUrl() async =>
      _settingsBox.get(AppConstants.subscriptionUrlKey) as String?;

  @override
  Future<void> saveSubscriptionUrl(String? url) async {
    if (url == null) {
      await _settingsBox.delete(AppConstants.subscriptionUrlKey);
    } else {
      await _settingsBox.put(AppConstants.subscriptionUrlKey, url);
    }
  }

  @override
  Future<DateTime?> getSubscriptionLastUpdate() async {
    final ms = _settingsBox.get(AppConstants.subscriptionLastUpdateKey) as int?;
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  @override
  Future<void> saveSubscriptionLastUpdate(DateTime dt) async =>
      _settingsBox.put(AppConstants.subscriptionLastUpdateKey, dt.millisecondsSinceEpoch);

  @override
  Future<void> clearSubscriptionLastUpdate() async =>
      _settingsBox.delete(AppConstants.subscriptionLastUpdateKey);

  @override
  Future<ConnectionSettings> getConnectionSettings() async {
    try {
      final mtu = _settingsBox.get(AppConstants.antiDpiMtuKey) as int?;
      final fragmentEnabled =
          _settingsBox.get(AppConstants.fragmentEnabledKey) as bool?;

      return ConnectionSettings(
        mtu: mtu ?? AppConstants.defaultMtu,
        fragmentEnabled: fragmentEnabled ?? false,
      );
    } catch (e) {
      return const ConnectionSettings();
    }
  }

  @override
  Future<void> saveConnectionSettings(ConnectionSettings settings) async {
    await _settingsBox.put(AppConstants.antiDpiMtuKey, settings.mtu);
    await _settingsBox.put(
        AppConstants.fragmentEnabledKey, settings.fragmentEnabled);
  }

  @override
  Future<bool> getPinEnabledApps() async =>
      _settingsBox.get(AppConstants.pinEnabledAppsKey) as bool? ?? true;

  @override
  Future<void> savePinEnabledApps(bool value) async =>
      _settingsBox.put(AppConstants.pinEnabledAppsKey, value);

  @override
  Future<int> getSubscriptionRefreshIntervalMin() async =>
      _settingsBox.get(AppConstants.subscriptionRefreshIntervalKey) as int? ??
      AppConstants.subscriptionRefreshIntervalMin;

  @override
  Future<void> saveSubscriptionRefreshIntervalMin(int minutes) async =>
      _settingsBox.put(AppConstants.subscriptionRefreshIntervalKey, minutes);

  @override
  Future<DevSettings> getDevSettings() async {
    final targetName =
        _settingsBox.get(AppConstants.devSettingsPingTargetKey) as String?;
    final pingTarget = PingTarget.values.firstWhere(
      (t) => t.name == targetName,
      orElse: () => PingTarget.defaultTarget,
    );
    final customUrl =
        _settingsBox.get(AppConstants.devSettingsCustomPingUrlKey) as String?;
    final timeout =
        _settingsBox.get(AppConstants.devSettingsUrlTestTimeoutKey) as int?;
    final autoPing = _settingsBox
        .get(AppConstants.devSettingsAutoPingOnStartupKey) as bool?;
    final sortModeName =
        _settingsBox.get(AppConstants.devSettingsServerSortModeKey) as String?;
    final pingCacheTtlRaw =
        _settingsBox.get(AppConstants.devSettingsPingCacheTtlKey) as int?;
    final greenMax =
        _settingsBox.get(AppConstants.devSettingsPingGreenMaxKey) as int?;
    final yellowMax =
        _settingsBox.get(AppConstants.devSettingsPingYellowMaxKey) as int?;
    final pingThresholds = PingThresholds(
      greenMaxMs: greenMax ?? PingThresholds.defaults.greenMaxMs,
      yellowMaxMs: yellowMax ?? PingThresholds.defaults.yellowMaxMs,
    ).normalized();

    final pingCacheTtlMin = pingCacheTtlRaw ??
        (autoPing == false ? 0 : (autoPing == true ? 30 : null)) ??
        DevSettings.defaults.pingCacheTtlMin;
    final configEditing =
        _settingsBox.get(AppConstants.devSettingsConfigEditingKey) as bool?;
    final pingNodeEnabled =
        _settingsBox.get(AppConstants.devSettingsPingNodeEnabledKey) as bool?;
    final vkTurnSectionVisible = _settingsBox
        .get(AppConstants.devSettingsVkTurnSectionVisibleKey) as bool?;
    final vkTurnUnlocked =
        _settingsBox.get(AppConstants.devSettingsVkTurnUnlockedKey) as bool?;

    return DevSettings(
      pingTarget: pingTarget,
      customPingUrl: customUrl,
      urlTestTimeoutSec: timeout ?? DevSettings.defaults.urlTestTimeoutSec,
      pingThresholds: pingThresholds,
      serverSortMode: ServerSortMode.fromName(sortModeName),
      pingCacheTtlMin: pingCacheTtlMin,
      configEditingEnabled: configEditing ?? false,
      pingNodeEnabled: pingNodeEnabled ?? DevSettings.defaults.pingNodeEnabled,
      vkTurnProxySectionVisible: vkTurnSectionVisible ?? true,
      vkTurnProxyUnlocked: vkTurnUnlocked ?? false,
    );
  }

  @override
  Future<void> saveDevSettings(DevSettings settings) async {
    await _settingsBox.put(
      AppConstants.devSettingsPingTargetKey,
      settings.pingTarget.name,
    );
    final custom = settings.customPingUrl?.trim();
    if (custom == null || custom.isEmpty) {
      await _settingsBox.delete(AppConstants.devSettingsCustomPingUrlKey);
    } else {
      await _settingsBox.put(AppConstants.devSettingsCustomPingUrlKey, custom);
    }
    await _settingsBox.put(
      AppConstants.devSettingsUrlTestTimeoutKey,
      settings.urlTestTimeoutSec,
    );
    await _settingsBox.put(
      AppConstants.devSettingsServerSortModeKey,
      settings.serverSortMode.name,
    );
    await _settingsBox.put(
      AppConstants.devSettingsPingCacheTtlKey,
      settings.pingCacheTtlMin,
    );
    final thresholds = settings.pingThresholds.normalized();
    await _settingsBox.put(
      AppConstants.devSettingsPingGreenMaxKey,
      thresholds.greenMaxMs,
    );
    await _settingsBox.put(
      AppConstants.devSettingsPingYellowMaxKey,
      thresholds.yellowMaxMs,
    );
    await _settingsBox.put(
      AppConstants.devSettingsConfigEditingKey,
      settings.configEditingEnabled,
    );
    await _settingsBox.put(
      AppConstants.devSettingsPingNodeEnabledKey,
      settings.pingNodeEnabled,
    );
    await _settingsBox.put(
      AppConstants.devSettingsVkTurnSectionVisibleKey,
      settings.vkTurnProxySectionVisible,
    );
    await _settingsBox.put(
      AppConstants.devSettingsVkTurnUnlockedKey,
      settings.vkTurnProxyUnlocked,
    );
  }

  @override
  Future<bool> isDevSettingsUnlocked() async =>
      _settingsBox.get(AppConstants.devSettingsUnlockedKey) as bool? ?? false;

  @override
  Future<void> setDevSettingsUnlocked(bool value) async =>
      _settingsBox.put(AppConstants.devSettingsUnlockedKey, value);

  @override
  Future<List<String>> getSubscriptionGroupOrder() async {
    final raw = _settingsBox.get(AppConstants.subscriptionGroupOrderKey);
    if (raw is! List) return [];
    return raw.whereType<String>().toList();
  }

  @override
  Future<void> saveSubscriptionGroupOrder(List<String> order) async {
    await _settingsBox.put(AppConstants.subscriptionGroupOrderKey, order);
  }

  List<String> _readStringList(String key, List<String> defaults) {
    final raw = _settingsBox.get(key);
    if (raw is! List) return defaults;
    final list = raw.whereType<String>().where((s) => s.trim().isNotEmpty).toList();
    return list.isEmpty ? defaults : list;
  }

  @override
  Future<TspuAuditSettings> getTspuAuditSettings() async {
    final defaults = TspuAuditSettings.defaults;
    return TspuAuditSettings(
      ruvdsIp:
          (_settingsBox.get(AppConstants.tspuAuditRuvdsIpKey) as String?) ?? '',
      foreignTestIp: (_settingsBox.get(AppConstants.tspuAuditForeignIpKey)
              as String?) ??
          defaults.foreignTestIp,
      customPort: (_settingsBox.get(AppConstants.tspuAuditCustomPortKey)
              as int?) ??
          defaults.customPort,
      balancerIp: (_settingsBox.get(AppConstants.tspuAuditBalancerIpKey)
              as String?) ??
          defaults.balancerIp,
      domainFrontingHost:
          (_settingsBox.get(AppConstants.tspuAuditFrontingHostKey) as String?) ??
              defaults.domainFrontingHost,
      timeoutSec: (_settingsBox.get(AppConstants.tspuAuditTimeoutSecKey) as int?) ??
          defaults.timeoutSec,
      systemDnsHosts: _readStringList(
        AppConstants.tspuAuditSystemDnsHostsKey,
        defaults.systemDnsHosts,
      ),
      dnsServers: _readStringList(
        AppConstants.tspuAuditDnsServersKey,
        defaults.dnsServers,
      ),
      whitelistUrls: _readStringList(
        AppConstants.tspuAuditWhitelistUrlsKey,
        defaults.whitelistUrls,
      ),
    );
  }

  @override
  Future<void> saveTspuAuditSettings(TspuAuditSettings settings) async {
    await _settingsBox.put(AppConstants.tspuAuditRuvdsIpKey, settings.ruvdsIp.trim());
    await _settingsBox.put(
      AppConstants.tspuAuditForeignIpKey,
      settings.foreignTestIp.trim(),
    );
    await _settingsBox.put(
      AppConstants.tspuAuditCustomPortKey,
      settings.customPort,
    );
    await _settingsBox.put(
      AppConstants.tspuAuditBalancerIpKey,
      settings.balancerIp.trim(),
    );
    await _settingsBox.put(
      AppConstants.tspuAuditFrontingHostKey,
      settings.domainFrontingHost.trim(),
    );
    await _settingsBox.put(
      AppConstants.tspuAuditTimeoutSecKey,
      settings.timeoutSec,
    );
    await _settingsBox.put(
      AppConstants.tspuAuditSystemDnsHostsKey,
      settings.systemDnsHosts,
    );
    await _settingsBox.put(
      AppConstants.tspuAuditDnsServersKey,
      settings.dnsServers,
    );
    await _settingsBox.put(
      AppConstants.tspuAuditWhitelistUrlsKey,
      settings.whitelistUrls,
    );
  }

  Map<String, int?> _decodePingMap(dynamic raw) {
    if (raw is! String || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return sanitizePingMap(
        decoded.map(
          (k, v) => MapEntry(k, v == null ? null : (v as num).toInt()),
        ),
      );
    } catch (_) {
      return {};
    }
  }

  String _encodePingMap(Map<String, int?> map) =>
      jsonEncode(map.map((k, v) => MapEntry(k, v)));

  @override
  Future<PingCacheSnapshot?> getPingCache() async {
    final atRaw = _settingsBox.get(AppConstants.pingCacheAtKey);
    if (atRaw is! String) return null;
    final measuredAt = DateTime.tryParse(atRaw);
    if (measuredAt == null) return null;

    final targetName =
        _settingsBox.get(AppConstants.pingCacheTargetNameKey) as String?;
    final pingTarget = PingTarget.values.firstWhere(
      (t) => t.name == targetName,
      orElse: () => PingTarget.defaultTarget,
    );

    return PingCacheSnapshot(
      measuredAt: measuredAt,
      nodePings: _decodePingMap(_settingsBox.get(AppConstants.pingCacheNodeKey)),
      targetPings:
          _decodePingMap(_settingsBox.get(AppConstants.pingCacheTargetKey)),
      pingTarget: pingTarget,
    );
  }

  @override
  Future<void> savePingCache(PingCacheSnapshot cache) async {
    await _settingsBox.put(
      AppConstants.pingCacheAtKey,
      cache.measuredAt.toIso8601String(),
    );
    await _settingsBox.put(
      AppConstants.pingCacheNodeKey,
      _encodePingMap(sanitizePingMap(cache.nodePings)),
    );
    await _settingsBox.put(
      AppConstants.pingCacheTargetKey,
      _encodePingMap(sanitizePingMap(cache.targetPings)),
    );
    await _settingsBox.put(
      AppConstants.pingCacheTargetNameKey,
      cache.pingTarget.name,
    );
  }

  @override
  Future<void> clearPingCache() async {
    await _settingsBox.delete(AppConstants.pingCacheAtKey);
    await _settingsBox.delete(AppConstants.pingCacheNodeKey);
    await _settingsBox.delete(AppConstants.pingCacheTargetKey);
    await _settingsBox.delete(AppConstants.pingCacheTargetNameKey);
  }

  @override
  Future<String?> getLastRecommendedServerId() async {
    return _settingsBox.get(AppConstants.lastRecommendedServerIdKey) as String?;
  }

  @override
  Future<void> setLastRecommendedServerId(String? id) async {
    if (id == null) {
      await _settingsBox.delete(AppConstants.lastRecommendedServerIdKey);
    } else {
      await _settingsBox.put(AppConstants.lastRecommendedServerIdKey, id);
    }
  }
}
