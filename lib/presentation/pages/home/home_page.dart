import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:vless_vpn_app/core/constants/route_constants.dart';
import 'package:vless_vpn_app/core/localization/app_strings.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/domain/entities/ping_target.dart';
import 'package:vless_vpn_app/domain/entities/ping_thresholds.dart';
import 'package:vless_vpn_app/domain/entities/split_tunnel_rule.dart';
import 'package:vless_vpn_app/domain/entities/vpn_status.dart';
import 'package:vless_vpn_app/presentation/blocs/locale/locale_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/server_list/server_list_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/split_tunnel/split_tunnel_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/vpn_connection/vpn_connection_bloc.dart';
import 'package:vless_vpn_app/presentation/widgets/add_server_sheet.dart';
import 'package:vless_vpn_app/presentation/widgets/connection_button.dart';
import 'package:vless_vpn_app/presentation/widgets/tech_grid_background.dart';
import 'package:vless_vpn_app/presentation/widgets/traffic_display.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  String _formatDuration(Duration d) {
    final h = d.inHours.toString().padLeft(2, '0');
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  Color _statusColor(VpnConnectionStatus status) => switch (status) {
        VpnConnectionStatus.connected => AppColors.connected,
        VpnConnectionStatus.connecting ||
        VpnConnectionStatus.disconnecting =>
          AppColors.connecting,
        VpnConnectionStatus.error => AppColors.disconnected,
        _ => AppColors.primary,
      };

  String _statusLabel(AppStrings strings, VpnConnectionStatus status) =>
      switch (status) {
        VpnConnectionStatus.connected => strings.statusConnected,
        VpnConnectionStatus.connecting => strings.statusConnecting,
        VpnConnectionStatus.disconnecting => strings.statusDisconnecting,
        VpnConnectionStatus.error => strings.statusError,
        _ => strings.statusStandby,
      };

  void _handleButtonTap(BuildContext context, VpnConnectionState vpnState) {
    final bloc = context.read<VpnConnectionBloc>();

    if (vpnState.isConnected || vpnState.isConnecting) {
      bloc.add(VpnDisconnectRequested());
      return;
    }

    context.read<ServerListCubit>().cancelPing();

    final serverState = context.read<ServerListCubit>().state;
    final server =
        serverState is ServerListLoaded ? serverState.selectedServer : null;

    if (server == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.strings.selectNodeFirst,
              style: AppTypography.mono('')),
        ),
      );
      context.go(RouteConstants.servers);
      return;
    }

    final splitState = context.read<SplitTunnelCubit>().state;
    final splitConfig = splitState is SplitTunnelLoaded
        ? splitState.config
        : const SplitTunnelConfig();

    bloc.add(VpnConnectRequested(server: server, splitTunnelConfig: splitConfig));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final strings = context.strings;

    return TechGridBackground(
      child: BlocConsumer<VpnConnectionBloc, VpnConnectionState>(
        listener: (context, state) {
          if (state.vpnStatus.status == VpnConnectionStatus.error &&
              state.errorMessage != null) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(strings.errorPrefix(state.errorMessage!)),
                backgroundColor: colors.card,
              ),
            );
          }
        },
        builder: (context, vpnState) {
          return BlocBuilder<ServerListCubit, ServerListState>(
            builder: (context, serverState) {
              final selectedServer = serverState is ServerListLoaded
                  ? serverState.selectedServer
                  : null;
              final hasServers = serverState is ServerListLoaded &&
                  serverState.servers.isNotEmpty;
              final statusColor = _statusColor(vpnState.vpnStatus.status);

              return SafeArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Image.asset(
                                  'assets/images/app_icon.png',
                                  width: 36,
                                  height: 36,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      strings.appName,
                                      style: AppTypography.display(
                                        '',
                                        color: colors.textPrimary,
                                        size: 22,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      strings.appTagline,
                                      style: AppTypography.mono(
                                        '',
                                        color: colors.textSecondary,
                                        size: 11,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 28),
                          _StatusBanner(
                            statusColor: statusColor,
                            statusLabel: _statusLabel(
                              strings,
                              vpnState.vpnStatus.status,
                            ),
                            uptimeLabel: vpnState.isConnected
                                ? '${strings.uptime} ${_formatDuration(vpnState.connectedDuration)}'
                                : null,
                            textSecondary: colors.textSecondary,
                          ),
                          const Expanded(child: SizedBox.shrink()),
                          if (!hasServers)
                            _AddSubscriptionCard(
                              label: strings.addSubscription,
                              onTap: () => runSmartAddFlow(context),
                            )
                          else
                            _ServerCard(
                              serverName: selectedServer?.name,
                              serverAddress: selectedServer != null
                                  ? '${selectedServer.address}:${selectedServer.port}'
                                  : null,
                              selectLabel: strings.selectNode,
                              onTap: () => context.go(RouteConstants.servers),
                            ),
                          const SizedBox(height: 12),
                          AnimatedOpacity(
                            opacity: vpnState.isConnected ? 1.0 : 0.35,
                            duration: const Duration(milliseconds: 300),
                            child: IgnorePointer(
                              ignoring: !vpnState.isConnected,
                              child: TrafficDisplay(
                                uploadBytesPerSec: vpnState.uploadBytesPerSec,
                                downloadBytesPerSec:
                                    vpnState.downloadBytesPerSec,
                                totalUploadBytes: vpnState.totalUploadBytes,
                                totalDownloadBytes: vpnState.totalDownloadBytes,
                                hasPingValues: vpnState.isConnected,
                                nodeLatencyMs: vpnState.isConnected &&
                                        serverState is ServerListLoaded
                                    ? serverState.pings[
                                        vpnState.currentServer?.id]
                                    : null,
                                targetLatencyMs: vpnState.isConnected &&
                                        serverState is ServerListLoaded
                                    ? serverState.targetSitePings[
                                        vpnState.currentServer?.id]
                                    : null,
                                pingTarget: serverState is ServerListLoaded
                                    ? serverState.pingTarget
                                    : PingTarget.defaultTarget,
                                pingThresholds: serverState is ServerListLoaded
                                    ? serverState.pingThresholds
                                    : PingThresholds.defaults,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                      ),
                      ConnectionButton(
                        status: vpnState.vpnStatus.status,
                        onTap: () => _handleButtonTap(context, vpnState),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// Shared fixed height for status, server and traffic panels on Home.
class _HomePanel extends StatelessWidget {
  static const height = kHomePanelHeight;

  final Color borderColor;
  final Color backgroundColor;
  final Widget child;
  final Gradient? gradient;

  const _HomePanel({
    required this.borderColor,
    required this.backgroundColor,
    required this.child,
    this.gradient,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: gradient == null ? backgroundColor : null,
          gradient: gradient,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: borderColor),
        ),
        child: child,
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  final Color statusColor;
  final String statusLabel;
  final String? uptimeLabel;
  final Color textSecondary;

  const _StatusBanner({
    required this.statusColor,
    required this.statusLabel,
    required this.uptimeLabel,
    required this.textSecondary,
  });

  @override
  Widget build(BuildContext context) {
    return _HomePanel(
      borderColor: statusColor.withValues(alpha: 0.35),
      backgroundColor: statusColor.withValues(alpha: 0.1),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _StatusDot(color: statusColor),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  statusLabel,
                  style: AppTypography.label(
                    '',
                    color: statusColor,
                    size: 11,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 16,
            child: Align(
              alignment: Alignment.center,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                opacity: uptimeLabel != null ? 1 : 0,
                child: Text(
                  uptimeLabel ?? ' ',
                  style: AppTypography.mono(
                    '',
                    color: textSecondary,
                    size: 12,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusDot extends StatelessWidget {
  final Color color;

  const _StatusDot({required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.6),
            blurRadius: 8,
            spreadRadius: 1,
          ),
        ],
      ),
    );
  }
}

class _AddSubscriptionCard extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _AddSubscriptionCard({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: _HomePanel(
          borderColor: AppColors.primary.withValues(alpha: 0.35),
          backgroundColor: Colors.transparent,
          gradient: AppColors.heroGradient,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.add_circle_outline_rounded,
                  color: Colors.white, size: 24),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  label,
                  style: AppTypography.heading('', color: Colors.white, size: 16),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ServerCard extends StatelessWidget {
  final String? serverName;
  final String? serverAddress;
  final String selectLabel;
  final VoidCallback onTap;

  const _ServerCard({
    this.serverName,
    this.serverAddress,
    required this.selectLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: _HomePanel(
          borderColor: colors.border,
          backgroundColor: colors.card.withValues(alpha: 0.92),
          gradient: LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [
              AppColors.primary.withValues(alpha: 0.06),
              AppColors.accent.withValues(alpha: 0.04),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.25),
                  ),
                ),
                child: const Icon(
                  Icons.dns_rounded,
                  color: AppColors.primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: serverName != null
                    ? Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            serverName!,
                            style: AppTypography.heading(
                              '',
                              color: colors.textPrimary,
                              size: 14,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (serverAddress != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              serverAddress!,
                              style: AppTypography.mono(
                                serverAddress!,
                                color: colors.textSecondary,
                                size: 10,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ],
                      )
                    : Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          selectLabel,
                          style: AppTypography.mono(
                            '',
                            color: colors.textSecondary,
                            size: 12,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: colors.textSecondary,
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
