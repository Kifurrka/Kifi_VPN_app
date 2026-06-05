import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/entities/split_tunnel_rule.dart';
import 'package:vless_vpn_app/domain/entities/vpn_status.dart';

abstract class VpnRepository {
  /// Starts the VPN connection for the given server.
  Future<void> connect(Server server, SplitTunnelConfig splitTunnelConfig);

  /// Stops the VPN connection.
  Future<void> disconnect();

  /// Stream of real-time VPN status changes.
  Stream<VpnStatus> get statusStream;

  /// Stream of traffic statistics (upload, download bytes/sec).
  Stream<({int upload, int download})> get trafficStream;

  /// Returns the current VPN status (one-shot).
  Future<VpnStatus> getStatus();

  /// Hot-reloads the VPN configuration for [server] without dropping the tunnel.
  /// Call only when the VPN is already connected.
  Future<void> reloadVpn(Server server);
}
