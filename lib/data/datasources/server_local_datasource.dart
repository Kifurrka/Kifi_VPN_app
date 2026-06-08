import 'dart:convert';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/errors/exceptions.dart';
import 'package:vless_vpn_app/data/models/server_model.dart';
import 'package:vless_vpn_app/domain/entities/connection_settings.dart';
import 'package:vless_vpn_app/domain/entities/dev_settings.dart';
import 'package:vless_vpn_app/domain/entities/ping_target.dart';
import 'package:vless_vpn_app/domain/entities/ping_thresholds.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/entities/split_tunnel_rule.dart';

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
}

class ServerLocalDatasourceImpl implements ServerLocalDatasource {
  Box<ServerModel> get _serversBox => Hive.box<ServerModel>(AppConstants.serversBoxName);
  Box<dynamic> get _settingsBox => Hive.box(AppConstants.settingsBoxName);

  @override
  Future<List<Server>> getServers() async {
    try {
      return _serversBox.values.map((m) => m.toEntity()).toList()
        ..sort((a, b) => b.addedAt.compareTo(a.addedAt));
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
    final greenMax =
        _settingsBox.get(AppConstants.devSettingsPingGreenMaxKey) as int?;
    final yellowMax =
        _settingsBox.get(AppConstants.devSettingsPingYellowMaxKey) as int?;
    final pingThresholds = PingThresholds(
      greenMaxMs: greenMax ?? PingThresholds.defaults.greenMaxMs,
      yellowMaxMs: yellowMax ?? PingThresholds.defaults.yellowMaxMs,
    ).normalized();

    return DevSettings(
      pingTarget: pingTarget,
      customPingUrl: customUrl,
      urlTestTimeoutSec: timeout ?? DevSettings.defaults.urlTestTimeoutSec,
      autoPingOnStartup: autoPing ?? DevSettings.defaults.autoPingOnStartup,
      pingThresholds: pingThresholds,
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
      AppConstants.devSettingsAutoPingOnStartupKey,
      settings.autoPingOnStartup,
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
}
