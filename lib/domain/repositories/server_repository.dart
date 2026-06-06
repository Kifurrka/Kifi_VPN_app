import 'package:vless_vpn_app/domain/entities/connection_settings.dart';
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

  /// Returns the saved Anti-DPI / connection settings.
  Future<ConnectionSettings> getConnectionSettings();

  /// Persists the Anti-DPI / connection settings.
  Future<void> saveConnectionSettings(ConnectionSettings settings);

  /// Whether enabled apps should be pinned to the top of the split-tunnel list.
  Future<bool> getPinEnabledApps();

  /// Persists the "pin enabled apps" preference.
  Future<void> savePinEnabledApps(bool value);
}
