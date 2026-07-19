import 'package:vless_vpn_app/core/utils/app_log.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/entities/split_tunnel_rule.dart';
import 'package:vless_vpn_app/domain/entities/vpn_status.dart';
import 'package:vless_vpn_app/domain/repositories/server_repository.dart';
import 'package:vless_vpn_app/domain/usecases/connect_vpn.dart';
import 'package:vless_vpn_app/domain/usecases/get_split_tunnel_config.dart';
import 'package:vless_vpn_app/domain/usecases/get_vpn_status.dart';

/// Brings up a VPN connection for a set of candidate servers, trying them in
/// order until one reaches the connected state. Used for the hidden bootstrap
/// tunnel (VLESS-Reality primary, Hysteria2 fallback) and for switching to a
/// real subscription server after linking.
class BootstrapConnector {
  static const _tag = 'BootstrapConnector';

  final ConnectVpn connectVpn;
  final GetVpnStatus getVpnStatus;
  final GetSplitTunnelConfig getSplitTunnelConfig;
  final ServerRepository serverRepository;

  /// How long to wait for a single server to reach "connected".
  final Duration attemptTimeout;
  final Duration pollInterval;

  BootstrapConnector({
    required this.connectVpn,
    required this.getVpnStatus,
    required this.getSplitTunnelConfig,
    required this.serverRepository,
    this.attemptTimeout = const Duration(seconds: 15),
    this.pollInterval = const Duration(milliseconds: 500),
  });

  /// Connects to the first server (by id) that reaches connected. Ids that are
  /// null or unknown are skipped. Returns true on success.
  Future<bool> connectFirstAvailable(List<String?> serverIds) async {
    final split = await getSplitTunnelConfig();
    final servers = await serverRepository.getServers();

    for (final id in serverIds) {
      if (id == null) continue;
      final server = servers.where((s) => s.id == id).firstOrNull;
      if (server == null) continue;
      if (await _tryConnect(server, split)) return true;
    }
    return false;
  }

  Future<bool> _tryConnect(Server server, SplitTunnelConfig split) async {
    _log('trying ${server.name} (${server.protocol})');
    try {
      await serverRepository.setSelectedServerId(server.id);
      await connectVpn(server, split);
    } catch (e) {
      _log('connect call failed for ${server.name}: $e');
      return false;
    }

    final deadline = DateTime.now().add(attemptTimeout);
    while (DateTime.now().isBefore(deadline)) {
      await Future.delayed(pollInterval);
      final st = await getVpnStatus();
      if (st.status == VpnConnectionStatus.connected) {
        _log('connected via ${server.name}');
        return true;
      }
      if (st.status == VpnConnectionStatus.error) {
        _log('error connecting via ${server.name}');
        return false;
      }
    }
    _log('timeout connecting via ${server.name}');
    return false;
  }

  void _log(String msg) => appLog(_tag, msg);
}
