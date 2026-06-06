import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:vless_vpn_app/core/constants/route_constants.dart';
import 'package:vless_vpn_app/core/localization/app_strings.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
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
                                ),
                                Text(
                                  strings.appTagline,
                                  style: AppTypography.mono(
                                    '',
                                    color: colors.textSecondary,
                                    size: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 28),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 350),
                        child: Container(
                          key: ValueKey(vpnState.vpnStatus.status),
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(AppRadius.md),
                            border: Border.all(
                              color: statusColor.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Column(
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  _StatusDot(color: statusColor),
                                  const SizedBox(width: 10),
                                  Text(
                                    _statusLabel(
                                        strings, vpnState.vpnStatus.status),
                                    style: AppTypography.label(
                                      '',
                                      color: statusColor,
                                      size: 11,
                                    ),
                                  ),
                                ],
                              ),
                              if (vpnState.isConnected) ...[
                                const SizedBox(height: 8),
                                Text(
                                  '${strings.uptime} ${_formatDuration(vpnState.connectedDuration)}',
                                  style: AppTypography.mono(
                                    '',
                                    color: colors.textSecondary,
                                    size: 12,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const Spacer(),
                      Center(
                        child: ConnectionButton(
                          status: vpnState.vpnStatus.status,
                          onTap: () => _handleButtonTap(context, vpnState),
                        ),
                      ),
                      const Spacer(),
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
                      const SizedBox(height: 16),
                      AnimatedOpacity(
                        opacity: vpnState.isConnected ? 1.0 : 0.0,
                        duration: const Duration(milliseconds: 400),
                        child: IgnorePointer(
                          ignoring: !vpnState.isConnected,
                          child: TrafficDisplay(
                            uploadBytesPerSec: vpnState.uploadBytesPerSec,
                            downloadBytesPerSec: vpnState.downloadBytesPerSec,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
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
        child: Ink(
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            gradient: AppColors.heroGradient,
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.3),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.add_circle_outline_rounded,
                  color: Colors.white, size: 26),
              const SizedBox(width: 12),
              Flexible(
                child: Text(
                  label,
                  style: AppTypography.heading('', color: Colors.white, size: 17),
                  textAlign: TextAlign.center,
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
        child: Ink(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colors.card.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: colors.border),
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [
                AppColors.primary.withValues(alpha: 0.06),
                AppColors.accent.withValues(alpha: 0.04),
              ],
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.25),
                  ),
                ),
                child: const Icon(
                  Icons.dns_rounded,
                  color: AppColors.primary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: serverName != null
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            serverName!,
                            style: AppTypography.heading(
                              '',
                              color: colors.textPrimary,
                              size: 15,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (serverAddress != null)
                            Text(
                              serverAddress!,
                              style: AppTypography.mono(
                                serverAddress!,
                                color: colors.textSecondary,
                                size: 11,
                              ),
                            ),
                        ],
                      )
                    : Text(
                        selectLabel,
                        style: AppTypography.mono(
                          '',
                          color: colors.textSecondary,
                          size: 12,
                        ),
                      ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: colors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
