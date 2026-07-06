import 'dart:async';

import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/entities/split_tunnel_rule.dart';
import 'package:vless_vpn_app/domain/entities/vpn_status.dart';
import 'package:vless_vpn_app/domain/usecases/get_vpn_status.dart';
import 'package:vless_vpn_app/presentation/blocs/vpn_connection/vpn_connection_bloc.dart';

/// Routes VPN connect/disconnect from [ServerListCubit] through [VpnConnectionBloc]
/// so a single writer owns tunnel lifecycle.
class VpnCommandGateway {
  final GetVpnStatus _getVpnStatus;

  VpnConnectionBloc? _bloc;

  VpnCommandGateway(this._getVpnStatus);

  void attach(VpnConnectionBloc bloc) => _bloc = bloc;

  void detach() => _bloc = null;

  Future<void> disconnect() async {
    final bloc = _bloc;
    if (bloc == null) {
      throw StateError('VpnCommandGateway not attached');
    }
    bloc.add(VpnDisconnectRequested());
    await _waitForStatus(VpnConnectionStatus.disconnected);
  }

  Future<void> connect(Server server, SplitTunnelConfig splitTunnelConfig) async {
    final bloc = _bloc;
    if (bloc == null) {
      throw StateError('VpnCommandGateway not attached');
    }
    bloc.add(
      VpnConnectRequested(
        server: server,
        splitTunnelConfig: splitTunnelConfig,
      ),
    );
    await _waitForStatus(VpnConnectionStatus.connected);
  }

  Future<void> _waitForStatus(
    VpnConnectionStatus target, {
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      final status = await _getVpnStatus();
      if (status.status == target) return;
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    throw TimeoutException(
      'VPN did not reach $target within ${timeout.inSeconds}s',
    );
  }
}
