part of 'vpn_connection_bloc.dart';

abstract class VpnConnectionEvent {}

class VpnConnectRequested extends VpnConnectionEvent {
  final Server server;
  final SplitTunnelConfig splitTunnelConfig;
  final bool vkTurnBootstrap;

  VpnConnectRequested({
    required this.server,
    required this.splitTunnelConfig,
    this.vkTurnBootstrap = false,
  });
}

class VpnDisconnectRequested extends VpnConnectionEvent {
  /// Set when [SingBoxVpnService] already tore down the tunnel (notification toggle).
  final bool nativeTunnelAlreadyStopped;

  VpnDisconnectRequested({this.nativeTunnelAlreadyStopped = false});
}

class VpnSwitchServerRequested extends VpnConnectionEvent {
  final Server server;
  final SplitTunnelConfig splitTunnelConfig;

  VpnSwitchServerRequested({
    required this.server,
    required this.splitTunnelConfig,
  });
}

class VpnStatusUpdated extends VpnConnectionEvent {
  final VpnStatus vpnStatus;
  VpnStatusUpdated(this.vpnStatus);
}

class VpnTrafficUpdated extends VpnConnectionEvent {
  final int upload;
  final int download;
  VpnTrafficUpdated({required this.upload, required this.download});
}

class VpnTimerTicked extends VpnConnectionEvent {
  final Duration duration;
  VpnTimerTicked(this.duration);
}
