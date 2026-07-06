import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/presentation/blocs/vpn_connection/vpn_connection_bloc.dart';
import 'package:vless_vpn_app/services/vpn_health_monitor.dart';
import 'package:vless_vpn_app/services/vpn_reconnect_notification_service.dart';

/// Monitors VPN health while connected and shows reconnect notifications.
class VpnHealthWatcher extends StatefulWidget {
  final Widget child;

  const VpnHealthWatcher({super.key, required this.child});

  @override
  State<VpnHealthWatcher> createState() => _VpnHealthWatcherState();
}

class _VpnHealthWatcherState extends State<VpnHealthWatcher> {
  VpnHealthMonitor? _monitor;
  StreamSubscription<VpnConnectionState>? _subscription;
  var _attached = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_attached || !Platform.isAndroid) return;
    _attached = true;

    _monitor = VpnHealthMonitor(
      onNotify: AppConstants.vpnReconnectNotificationsEnabled
          ? VpnReconnectNotificationService.show
          : (_) {},
    );

    final bloc = context.read<VpnConnectionBloc>();
    _monitor!.handleState(bloc.state);
    _subscription = bloc.stream.listen(_monitor!.handleState);
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _monitor?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
