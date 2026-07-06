import 'package:vless_vpn_app/data/datasources/server_local_datasource.dart';
import 'package:vless_vpn_app/domain/entities/connection_settings.dart';
import 'package:vless_vpn_app/domain/entities/dev_settings.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/entities/split_tunnel_rule.dart';
import 'package:vless_vpn_app/domain/entities/tspu_audit_settings.dart';
import 'package:vless_vpn_app/domain/repositories/server_repository.dart';

class ServerRepositoryImpl implements ServerRepository {
  final ServerLocalDatasource _localDatasource;

  const ServerRepositoryImpl(this._localDatasource);

  @override
  Future<List<Server>> getServers() => _localDatasource.getServers();

  @override
  Future<void> addServer(Server server) => _localDatasource.addServer(server);

  @override
  Future<void> deleteServer(String id) => _localDatasource.deleteServer(id);

  @override
  Future<String?> getSelectedServerId() => _localDatasource.getSelectedServerId();

  @override
  Future<void> setSelectedServerId(String id) => _localDatasource.setSelectedServerId(id);

  @override
  Future<SplitTunnelConfig> getSplitTunnelConfig() => _localDatasource.getSplitTunnelConfig();

  @override
  Future<void> saveSplitTunnelConfig(SplitTunnelConfig config) =>
      _localDatasource.saveSplitTunnelConfig(config);

  @override
  Future<String?> getSubscriptionUrl() => _localDatasource.getSubscriptionUrl();

  @override
  Future<void> saveSubscriptionUrl(String? url) => _localDatasource.saveSubscriptionUrl(url);

  @override
  Future<DateTime?> getSubscriptionLastUpdate() => _localDatasource.getSubscriptionLastUpdate();

  @override
  Future<void> saveSubscriptionLastUpdate(DateTime dt) =>
      _localDatasource.saveSubscriptionLastUpdate(dt);

  @override
  Future<void> clearSubscriptionLastUpdate() =>
      _localDatasource.clearSubscriptionLastUpdate();

  @override
  Future<ConnectionSettings> getConnectionSettings() =>
      _localDatasource.getConnectionSettings();

  @override
  Future<void> saveConnectionSettings(ConnectionSettings settings) =>
      _localDatasource.saveConnectionSettings(settings);

  @override
  Future<bool> getPinEnabledApps() => _localDatasource.getPinEnabledApps();

  @override
  Future<void> savePinEnabledApps(bool value) =>
      _localDatasource.savePinEnabledApps(value);

  @override
  Future<int> getSubscriptionRefreshIntervalMin() =>
      _localDatasource.getSubscriptionRefreshIntervalMin();

  @override
  Future<void> saveSubscriptionRefreshIntervalMin(int minutes) =>
      _localDatasource.saveSubscriptionRefreshIntervalMin(minutes);

  @override
  Future<DevSettings> getDevSettings() => _localDatasource.getDevSettings();

  @override
  Future<void> saveDevSettings(DevSettings settings) =>
      _localDatasource.saveDevSettings(settings);

  @override
  Future<bool> isDevSettingsUnlocked() =>
      _localDatasource.isDevSettingsUnlocked();

  @override
  Future<void> setDevSettingsUnlocked(bool value) =>
      _localDatasource.setDevSettingsUnlocked(value);

  @override
  Future<List<String>> getSubscriptionGroupOrder() =>
      _localDatasource.getSubscriptionGroupOrder();

  @override
  Future<void> saveSubscriptionGroupOrder(List<String> order) =>
      _localDatasource.saveSubscriptionGroupOrder(order);

  @override
  Future<TspuAuditSettings> getTspuAuditSettings() =>
      _localDatasource.getTspuAuditSettings();

  @override
  Future<void> saveTspuAuditSettings(TspuAuditSettings settings) =>
      _localDatasource.saveTspuAuditSettings(settings);

  @override
  Future<PingCacheSnapshot?> getPingCache() => _localDatasource.getPingCache();

  @override
  Future<void> savePingCache(PingCacheSnapshot cache) =>
      _localDatasource.savePingCache(cache);

  @override
  Future<void> clearPingCache() => _localDatasource.clearPingCache();

  @override
  Future<String?> getLastRecommendedServerId() =>
      _localDatasource.getLastRecommendedServerId();

  @override
  Future<void> setLastRecommendedServerId(String? id) =>
      _localDatasource.setLastRecommendedServerId(id);
}
