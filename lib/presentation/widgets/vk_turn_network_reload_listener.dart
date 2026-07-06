import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vless_vpn_app/core/utils/app_log.dart';
import 'package:vless_vpn_app/presentation/blocs/vpn_connection/vpn_connection_bloc.dart';
import 'package:vless_vpn_app/services/vk_turn_proxy_service.dart';

/// After Wi‑Fi ↔ LTE, Kotlin restarts TURN and reloads sing-box WG natively.
/// This listener only waits for stream 0 and refreshes status — no second reloadVpn.
class VkTurnNetworkReloadListener extends StatefulWidget {
  final Widget child;

  const VkTurnNetworkReloadListener({super.key, required this.child});

  @override
  State<VkTurnNetworkReloadListener> createState() =>
      _VkTurnNetworkReloadListenerState();
}

class _VkTurnNetworkReloadListenerState extends State<VkTurnNetworkReloadListener> {
  StreamSubscription<void>? _subscription;
  bool _syncInFlight = false;

  @override
  void initState() {
    super.initState();
    if (!Platform.isAndroid) return;
    _subscription =
        VkTurnProxyService.instance.networkRestartRequests.listen((_) {
      unawaited(_handleNetworkRestart());
    });
  }

  Future<void> _handleNetworkRestart() async {
    if (_syncInFlight || !mounted) return;

    final vpnBloc = context.read<VpnConnectionBloc>();
    final vpnState = vpnBloc.state;
    if (!VkTurnProxyService.instance.isVkTurnVpnLive(
      vpnStatus: vpnState.vpnStatus.status,
      currentServer: vpnState.currentServer,
    )) {
      return;
    }

    _syncInFlight = true;
    try {
      appLog(
        'VkTurnNetworkReload',
        'TURN restarted — waiting stream 0 (native reload already done)',
      );
      await VkTurnProxyService.instance.waitUntilStream0Ready(
        timeout: const Duration(seconds: 120),
      );
      await VkTurnProxyService.instance.getStatus();
    } catch (e) {
      appLog('VkTurnNetworkReload', 'post-restart sync failed: $e');
    } finally {
      _syncInFlight = false;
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
