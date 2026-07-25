import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:vless_vpn_app/core/constants/route_constants.dart';
import 'package:vless_vpn_app/core/services/vpn_command_gateway.dart';
import 'package:vless_vpn_app/data/datasources/singbox_platform_datasource.dart';
import 'package:vless_vpn_app/domain/entities/split_tunnel_rule.dart';
import 'package:vless_vpn_app/domain/entities/vpn_status.dart';
import 'package:vless_vpn_app/presentation/blocs/server_list/server_list_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/split_tunnel/split_tunnel_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/vpn_connection/vpn_connection_bloc.dart';
import 'package:vless_vpn_app/presentation/widgets/olcrtc_wake_connect_flow.dart';
import 'package:vless_vpn_app/services/tunnel_config_storage.dart';
import 'package:vless_vpn_app/services/vk_turn_proxy_service.dart';

/// Wires Android notification Connect/Disconnect to Flutter VPN + VK TURN.
class VpnNotificationListener extends StatefulWidget {
  final SingBoxPlatformDatasource datasource;
  final VpnCommandGateway vpnCommandGateway;
  final Widget child;

  const VpnNotificationListener({
    super.key,
    required this.datasource,
    required this.vpnCommandGateway,
    required this.child,
  });

  @override
  State<VpnNotificationListener> createState() =>
      _VpnNotificationListenerState();
}

class _VpnNotificationListenerState extends State<VpnNotificationListener> {
  StreamSubscription<String>? _subscription;

  @override
  void initState() {
    super.initState();
    if (Platform.isAndroid) {
      _subscription = widget.datasource.notificationActionStream.listen(
        _onNotificationAction,
        onError: (_) {},
      );
    }
  }

  Future<void> _onNotificationAction(String action) async {
    if (!mounted) return;

    final serverListCubit = context.read<ServerListCubit>();
    final splitCubit = context.read<SplitTunnelCubit>();
    final vpnBloc = context.read<VpnConnectionBloc>();

    widget.vpnCommandGateway.attach(vpnBloc);
    await serverListCubit.cancelPing();

    if (!mounted) return;

    if (action == 'disconnect') {
      vpnBloc.add(VpnDisconnectRequested(nativeTunnelAlreadyStopped: true));
      return;
    }

    if (action != 'connect') return;

    if (VkTurnProxyService.instance.isUserConnectInProgress) {
      if (mounted) context.go(RouteConstants.servers);
      return;
    }

    // Cold start from notification: ServerListCubit may still be loading.
    final serverState = await _waitForServerList(serverListCubit);
    if (!mounted || serverState == null) {
      if (mounted) context.go(RouteConstants.servers);
      return;
    }

    final vkStorage = TunnelConfigStorage.instance;
    if (VkTurnProxyService.shouldConnectVkTurnFromNotification(
      selectedServerId: serverState.selectedServerId,
      hasVkProfile: vkStorage.hasProfile,
      vkTurnUnlocked: serverState.vkTurnProxyUnlocked,
    )) {
      if (mounted) context.go(RouteConstants.servers);
      VkTurnProxyService.instance.requestNotificationConnect();
      return;
    }

    final server = serverState.selectedServer;
    if (server == null) {
      if (mounted) context.go(RouteConstants.servers);
      return;
    }

    // Native reconnect may already have started the tunnel — avoid double connect.
    final vpnStatus = vpnBloc.state.vpnStatus.status;
    if (vpnStatus == VpnConnectionStatus.connected ||
        vpnStatus == VpnConnectionStatus.connecting) {
      return;
    }

    // olcRTC's selected-server entry is a placeholder with no real room id —
    // it only gets one from a fresh wake. Dispatching VpnConnectRequested
    // with it directly (like a regular server) sends an empty room id to
    // the native engine ("roomID is required"), so route it through the
    // same wake flow the tile tap uses instead.
    if (server.isOlcrtc) {
      await OlcrtcWakeConnectFlow.connect(context, bloc: vpnBloc);
      return;
    }

    final splitState = splitCubit.state;
    final splitConfig = splitState is SplitTunnelLoaded
        ? splitState.config
        : const SplitTunnelConfig();

    vpnBloc.add(
      VpnConnectRequested(server: server, splitTunnelConfig: splitConfig),
    );
  }

  Future<ServerListLoaded?> _waitForServerList(ServerListCubit cubit) async {
    final current = cubit.state;
    if (current is ServerListLoaded) return current;

    try {
      await cubit.stream
          .firstWhere((s) => s is ServerListLoaded)
          .timeout(const Duration(seconds: 8));
    } on TimeoutException {
      return null;
    } catch (_) {
      return null;
    }
    final loaded = cubit.state;
    return loaded is ServerListLoaded ? loaded : null;
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
