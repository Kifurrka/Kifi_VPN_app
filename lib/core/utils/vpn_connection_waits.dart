import 'dart:async';

import 'package:vless_vpn_app/presentation/blocs/vpn_connection/vpn_connection_bloc.dart';

/// Waits until the VPN bloc reports fully disconnected, with a hard timeout.
Future<void> waitForVpnBlocDisconnected(
  VpnConnectionBloc bloc, {
  Duration timeout = const Duration(seconds: 8),
}) {
  if (bloc.state.vpnStatus.isDisconnected && !bloc.state.vpnStatus.isConnecting) {
    return Future<void>.value();
  }
  return bloc.stream
      .firstWhere(
        (s) =>
            s.vpnStatus.isDisconnected && !s.vpnStatus.isConnecting,
      )
      .timeout(timeout);
}
