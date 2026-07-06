import 'package:vless_vpn_app/domain/entities/connection_settings.dart';
import 'package:vless_vpn_app/domain/entities/dev_settings.dart';
import 'package:vless_vpn_app/domain/entities/tspu_audit_settings.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/entities/split_tunnel_rule.dart';

abstract class ServerRepository {
  /// Returns all saved servers.
  Future<List<Server>> getServers();

  /// Adds a server to local storage.
  Future<void> addServer(Server server);

  /// Removes a server by id.
  Future<void> deleteServer(String id);

  /// Returns the currently selected server id.
  Future<String?> getSelectedServerId();

  /// Persists the selected server id.
  Future<void> setSelectedServerId(String id);

  /// Returns the saved split-tunnel configuration.
  Future<SplitTunnelConfig> getSplitTunnelConfig();

  /// Persists the split-tunnel configuration.
  Future<void> saveSplitTunnelConfig(SplitTunnelConfig config);

  /// Returns the saved subscription URL (null if none).
  Future<String?> getSubscriptionUrl();

  /// Persists (or clears, if null) the subscription URL.
  Future<void> saveSubscriptionUrl(String? url);

  /// Returns the timestamp of the last successful subscription refresh.
  Future<DateTime?> getSubscriptionLastUpdate();

  /// Records a successful subscription refresh timestamp.
  Future<void> saveSubscriptionLastUpdate(DateTime dt);

  /// Clears the subscription last-update timestamp.
  Future<void> clearSubscriptionLastUpdate();

  /// Returns the saved Anti-DPI / connection settings.
  Future<ConnectionSettings> getConnectionSettings();

  /// Persists the Anti-DPI / connection settings.
  Future<void> saveConnectionSettings(ConnectionSettings settings);

  /// Whether enabled apps should be pinned to the top of the split-tunnel list.
  Future<bool> getPinEnabledApps();

  /// Persists the "pin enabled apps" preference.
  Future<void> savePinEnabledApps(bool value);

  /// Subscription auto-refresh interval in minutes (0 = disabled).
  Future<int> getSubscriptionRefreshIntervalMin();

  /// Persists the subscription auto-refresh interval in minutes.
  Future<void> saveSubscriptionRefreshIntervalMin(int minutes);

  /// Developer settings for urltest probes.
  Future<DevSettings> getDevSettings();

  Future<void> saveDevSettings(DevSettings settings);

  /// Whether the hidden Dev Settings screen is unlocked.
  Future<bool> isDevSettingsUnlocked();

  Future<void> setDevSettingsUnlocked(bool value);

  /// Persisted display order of subscription group ids (hosts).
  Future<List<String>> getSubscriptionGroupOrder();

  Future<void> saveSubscriptionGroupOrder(List<String> order);

  /// TSPU network forensic audit settings.
  Future<TspuAuditSettings> getTspuAuditSettings();

  Future<void> saveTspuAuditSettings(TspuAuditSettings settings);

  Future<PingCacheSnapshot?> getPingCache();

  Future<void> savePingCache(PingCacheSnapshot cache);

  Future<void> clearPingCache();

  Future<String?> getLastRecommendedServerId();

  Future<void> setLastRecommendedServerId(String? id);
}
