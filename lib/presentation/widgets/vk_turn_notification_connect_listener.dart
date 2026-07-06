import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/presentation/blocs/server_list/server_list_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/vpn_connection/vpn_connection_bloc.dart';
import 'package:vless_vpn_app/services/tunnel_config_storage.dart';
import 'package:vless_vpn_app/services/vk_turn_connect_flow.dart';
import 'package:vless_vpn_app/services/vk_turn_proxy_service.dart';

/// Runs VK TURN connect from the VPN notification when [TunnelConfigCard] is absent.
class VkTurnNotificationConnectListener extends StatefulWidget {
  final Widget child;

  const VkTurnNotificationConnectListener({super.key, required this.child});

  @override
  State<VkTurnNotificationConnectListener> createState() =>
      _VkTurnNotificationConnectListenerState();
}

class _VkTurnNotificationConnectListenerState
    extends State<VkTurnNotificationConnectListener> {
  StreamSubscription<void>? _subscription;
  bool _running = false;

  @override
  void initState() {
    super.initState();
    if (!Platform.isAndroid) return;
    _subscription =
        VkTurnProxyService.instance.notificationConnectRequests.listen((_) {
      unawaited(_handleNotificationConnect());
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (VkTurnProxyService.instance.takePendingNotificationConnect()) {
        unawaited(_handleNotificationConnect());
      }
    });
  }

  Future<void> _handleNotificationConnect() async {
    if (_running || !mounted) return;
    _running = true;
    try {
      await Future<void>.delayed(const Duration(milliseconds: 350));
      if (!mounted) return;

      final vpnBloc = context.read<VpnConnectionBloc>();
      await context.read<ServerListCubit>().cancelPing();
      final config = TunnelConfigStorage.instance.config.forConnect();
      await VkTurnConnectFlow.run(
        config: config,
        vpnBloc: vpnBloc,
        isActive: () => mounted,
        onPhase: (_, __) {},
        onStatus: (_, __) {},
      );
      if (!mounted) return;
      final vpnState = vpnBloc.state;
      if (VkTurnProxyService.instance.isVkTurnVpnLive(
        vpnStatus: vpnState.vpnStatus.status,
        currentServer: vpnState.currentServer,
      )) {
        await context.read<ServerListCubit>().selectServer(
          AppConstants.vkTurnProxyServerId,
        );
      }
    } finally {
      _running = false;
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
