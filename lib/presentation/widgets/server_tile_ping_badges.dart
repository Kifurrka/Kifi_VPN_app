import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vless_vpn_app/domain/entities/ping_target.dart';
import 'package:vless_vpn_app/domain/entities/ping_thresholds.dart';
import 'package:vless_vpn_app/presentation/blocs/server_list/server_list_cubit.dart';
import 'package:vless_vpn_app/presentation/widgets/latency_badge.dart';

/// Node-ping badge driven by [ServerListCubit] — rebuilds only this tile.
class ServerTileNodePingBadge extends StatelessWidget {
  final String serverId;
  final bool isQuicProtocol;
  final PingThresholds thresholds;

  const ServerTileNodePingBadge({
    super.key,
    required this.serverId,
    this.isQuicProtocol = false,
    required this.thresholds,
  });

  @override
  Widget build(BuildContext context) {
    return BlocSelector<
        ServerListCubit,
        ServerListState,
        ({
          bool isPinging,
          bool hasResult,
          int? latencyMs,
        })>(
      selector: (state) {
        if (state is! ServerListLoaded) {
          return (isPinging: false, hasResult: false, latencyMs: null);
        }
        if (!state.pingNodeEnabled) {
          return (isPinging: false, hasResult: false, latencyMs: null);
        }
        final hasResult = state.pings.containsKey(serverId);
        return (
          isPinging: state.isPinging && !hasResult,
          hasResult: hasResult,
          latencyMs: state.pings[serverId],
        );
      },
      builder: (context, data) {
        return LatencyBadge(
          isPinging: data.isPinging,
          hasResult: data.hasResult,
          latencyMs: data.latencyMs,
          prefix: 'Node',
          icon: Icons.lan_outlined,
          showPlaceholder: true,
          fontSize: 11,
          thresholds: thresholds,
          unavailableLabel: isQuicProtocol ? 'UDP' : null,
          useErrorColor: false,
        );
      },
    );
  }
}

/// Target-ping badge driven by [ServerListCubit] — rebuilds only this tile.
class ServerTileTargetPingBadge extends StatelessWidget {
  final String serverId;
  final PingTarget pingTarget;
  final PingThresholds thresholds;

  const ServerTileTargetPingBadge({
    super.key,
    required this.serverId,
    required this.pingTarget,
    required this.thresholds,
  });

  @override
  Widget build(BuildContext context) {
    return BlocSelector<
        ServerListCubit,
        ServerListState,
        ({
          bool isTargetPinging,
          bool hasResult,
          int? latencyMs,
        })>(
      selector: (state) {
        if (state is! ServerListLoaded) {
          return (isTargetPinging: false, hasResult: false, latencyMs: null);
        }
        final hasResult = state.targetSitePings.containsKey(serverId);
        return (
          isTargetPinging: state.isPinging && !hasResult,
          hasResult: hasResult,
          latencyMs: state.targetSitePings[serverId],
        );
      },
      builder: (context, data) {
        return LatencyBadge(
          isPinging: data.isTargetPinging,
          hasResult: data.hasResult,
          latencyMs: data.latencyMs,
          prefix: pingTarget.shortLabel,
          icon: pingTarget.icon,
          showPlaceholder: true,
          fontSize: 11,
          thresholds: thresholds,
        );
      },
    );
  }
}
