import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vless_vpn_app/core/localization/app_strings.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/core/utils/server_grouper.dart';
import 'package:vless_vpn_app/domain/entities/ping_target.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/entities/split_tunnel_rule.dart';
import 'package:vless_vpn_app/presentation/blocs/locale/locale_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/server_list/server_list_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/split_tunnel/split_tunnel_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/vpn_connection/vpn_connection_bloc.dart';
import 'package:vless_vpn_app/presentation/widgets/add_server_sheet.dart';
import 'package:vless_vpn_app/presentation/widgets/section_header.dart';
import 'package:vless_vpn_app/presentation/widgets/server_tile.dart';
import 'package:vless_vpn_app/presentation/widgets/tech_grid_background.dart';

class ServersPage extends StatefulWidget {
  const ServersPage({super.key});

  @override
  State<ServersPage> createState() => _ServersPageState();
}

class _ServersPageState extends State<ServersPage> {
  @override
  void initState() {
    super.initState();
    context.read<ServerListCubit>().loadServers();
  }

  Future<void> _handleAdd() => runSmartAddFlow(context);

  Future<void> _pingAll() async {
    await context.read<ServerListCubit>().pingAll();
  }

  Future<void> _refreshSubscription() async {
    final cubit = context.read<ServerListCubit>();
    final strings = context.strings;
    final changed = await cubit.refreshSubscription();
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          changed > 0
              ? strings.nodesUpdated(changed)
              : strings.subscriptionUpToDate,
        ),
      ),
    );
  }

  void _deleteServer(Server server) {
    final cubit = context.read<ServerListCubit>();
    final strings = context.strings;
    final backup = server;

    cubit.removeServer(server.id);

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(strings.removed(server.name)),
        action: SnackBarAction(
          label: strings.undo,
          onPressed: () => cubit.restoreServer(backup),
        ),
        duration: const Duration(seconds: 5),
      ),
    );
  }

  Future<void> _deleteGroup(ServerGroup group) async {
    final cubit = context.read<ServerListCubit>();
    final strings = context.strings;
    final isDirect = group.id == 'direct';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(isDirect ? strings.deleteDirectLinks : strings.deleteSubscription),
        content: Text(strings.deleteGroupConfirm(group.servers.length)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(strings.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.disconnected),
            child: Text(strings.delete),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await cubit.deleteSubscriptionGroup(group.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final strings = context.strings;

    return TechGridBackground(
      showGlow: false,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: Text(
            strings.nodesTitle,
            style: AppTypography.display('', color: colors.textPrimary, size: 22),
          ),
          actions: [
            BlocBuilder<ServerListCubit, ServerListState>(
              builder: (context, state) {
                final loaded = state is ServerListLoaded && state.servers.isNotEmpty;
                final isPinging = state is ServerListLoaded && state.isPinging;
                final loadedState = state is ServerListLoaded ? state : null;
                return Row(
                  children: [
                    if (loaded && loadedState != null)
                      PopupMenuButton<PingTarget>(
                        tooltip: strings.pingTargetLabel,
                        enabled: !isPinging,
                        initialValue: loadedState.pingTarget,
                        onSelected: (target) => unawaited(
                          context.read<ServerListCubit>().setPingTarget(target),
                        ),
                        itemBuilder: (context) => PingTarget.values
                            .map(
                              (target) => PopupMenuItem(
                                value: target,
                                child: Row(
                                  children: [
                                    Icon(target.icon, size: 16),
                                    const SizedBox(width: 8),
                                    Text(
                                      target == PingTarget.telegram
                                          ? strings.pingTargetTelegram
                                          : strings.pingTargetGoogle,
                                    ),
                                  ],
                                ),
                              ),
                            )
                            .toList(),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Icon(
                            loadedState.pingTarget.icon,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    IconButton(
                      tooltip: strings.pingAll,
                      onPressed: loaded && !isPinging ? _pingAll : null,
                      icon: isPinging
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.primary,
                              ),
                            )
                          : const Icon(Icons.network_check_rounded),
                    ),
                    IconButton(
                      tooltip: strings.refreshSubscription,
                      onPressed:
                          state is ServerListLoaded ? _refreshSubscription : null,
                      icon: const Icon(Icons.sync_rounded),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _handleAdd,
          icon: const Icon(Icons.add_link_rounded),
          label: Text(
            strings.add,
            style: AppTypography.label('', size: 11),
          ),
        ),
        body: BlocBuilder<ServerListCubit, ServerListState>(
          builder: (context, state) {
            if (state is ServerListLoading) {
              return const Center(
                child: CircularProgressIndicator(color: AppColors.primary),
              );
            }

            if (state is ServerListError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.error_outline,
                        color: AppColors.disconnected,
                        size: 48,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        state.message,
                        style: AppTypography.mono(
                          '',
                          color: colors.textSecondary,
                          size: 12,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: () =>
                            context.read<ServerListCubit>().loadServers(),
                        child: Text(strings.retry),
                      ),
                    ],
                  ),
                ),
              );
            }

            if (state is ServerListLoaded) {
              if (state.servers.isEmpty) {
                return _EmptyState(onAdd: _handleAdd, strings: strings);
              }

              final vpnState = context.watch<VpnConnectionBloc>().state;
              final isConnected = vpnState.isConnected;
              final groups = ServerGrouper.group(
                state.servers,
                groupOrder: state.subscriptionGroupOrder,
              );
              final subscriptionGroups =
                  groups.where((g) => g.id != 'direct').toList();
              final cubit = context.read<ServerListCubit>();

              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                itemCount: groups.length,
                itemBuilder: (context, groupIndex) {
                  final group = groups[groupIndex];
                  final isExpanded =
                      !state.collapsedGroupIds.contains(group.id);

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SectionHeader(
                        title: group.id == 'direct'
                            ? strings.directLinks
                            : strings.subscriptionGroup,
                        subtitle: group.subtitle,
                        isExpanded: isExpanded,
                        expandTooltip: isExpanded
                            ? strings.collapseGroup
                            : strings.expandGroup,
                        onTap: group.servers.isNotEmpty
                            ? () => cubit.toggleGroupExpanded(group.id)
                            : null,
                        trailing: _GroupMenu(
                          isDirect: group.id == 'direct',
                          onRefresh:
                              group.id != 'direct' ? _refreshSubscription : null,
                          onMoveToTop: group.id != 'direct' &&
                                  subscriptionGroups.isNotEmpty &&
                                  subscriptionGroups.first.id != group.id
                              ? () => cubit.moveSubscriptionGroupToTop(group.id)
                              : null,
                          onDelete: () => _deleteGroup(group),
                          strings: strings,
                          color: colors.textSecondary,
                        ),
                      ),
                      AnimatedCrossFade(
                        firstChild: Column(
                          children: group.servers.map((server) {
                            final isSelected =
                                server.id == state.selectedServerId;

                            return ServerTile(
                              server: server,
                              isSelected: isSelected,
                              latencyMs: state.pings[server.id],
                              isPinging: state.isPinging &&
                                  !state.pings.containsKey(server.id),
                              hasPingResult:
                                  state.pings.containsKey(server.id),
                              targetLatencyMs:
                                  state.targetSitePings[server.id],
                              isTargetPinging: state.isPinging &&
                                  !state.targetSitePings
                                      .containsKey(server.id),
                              hasTargetPingResult: state.targetSitePings
                                  .containsKey(server.id),
                              pingTarget: state.pingTarget,
                              pingThresholds: state.pingThresholds,
                              onTap: () async {
                                if (server.id == state.selectedServerId) {
                                  return;
                                }

                                final vpnBloc =
                                    context.read<VpnConnectionBloc>();
                                final splitCubit =
                                    context.read<SplitTunnelCubit>();

                                await cubit.selectServer(server.id);
                                if (!context.mounted) return;

                                if (isConnected) {
                                  final splitState = splitCubit.state;
                                  final splitConfig =
                                      splitState is SplitTunnelLoaded
                                          ? splitState.config
                                          : const SplitTunnelConfig();

                                  vpnBloc.add(
                                    VpnSwitchServerRequested(
                                      server: server,
                                      splitTunnelConfig: splitConfig,
                                    ),
                                  );

                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(strings.switchingNode),
                                      duration: const Duration(seconds: 2),
                                    ),
                                  );
                                }
                              },
                              onDelete: () => _deleteServer(server),
                            );
                          }).toList(),
                        ),
                        secondChild: const SizedBox(width: double.infinity),
                        crossFadeState: isExpanded
                            ? CrossFadeState.showFirst
                            : CrossFadeState.showSecond,
                        duration: const Duration(milliseconds: 200),
                        sizeCurve: Curves.easeInOut,
                      ),
                    ],
                  );
                },
              );
            }

            return const SizedBox.shrink();
          },
        ),
      ),
    );
  }
}

class _GroupMenu extends StatelessWidget {
  final bool isDirect;
  final VoidCallback? onRefresh;
  final VoidCallback? onMoveToTop;
  final VoidCallback onDelete;
  final AppStrings strings;
  final Color color;

  const _GroupMenu({
    required this.isDirect,
    required this.onRefresh,
    this.onMoveToTop,
    required this.onDelete,
    required this.strings,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      icon: Icon(Icons.more_vert_rounded, color: color, size: 20),
      onSelected: (value) {
        if (value == 'refresh') onRefresh?.call();
        if (value == 'move_top') onMoveToTop?.call();
        if (value == 'delete') onDelete();
      },
      itemBuilder: (context) => [
        if (!isDirect && onRefresh != null)
          PopupMenuItem(
            value: 'refresh',
            child: Row(
              children: [
                const Icon(Icons.cloud_sync_rounded, size: 18),
                const SizedBox(width: 10),
                Text(strings.refreshSubscription),
              ],
            ),
          ),
        if (!isDirect && onMoveToTop != null)
          PopupMenuItem(
            value: 'move_top',
            child: Row(
              children: [
                const Icon(Icons.vertical_align_top_rounded, size: 18),
                const SizedBox(width: 10),
                Text(strings.moveSubscriptionToTop),
              ],
            ),
          ),
        PopupMenuItem(
          value: 'delete',
          child: Row(
            children: [
              const Icon(Icons.delete_outline_rounded,
                  size: 18, color: AppColors.disconnected),
              const SizedBox(width: 10),
              Text(isDirect ? strings.deleteDirectLinks : strings.deleteSubscription),
            ],
          ),
        ),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  final VoidCallback onAdd;
  final AppStrings strings;

  const _EmptyState({required this.onAdd, required this.strings});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: AppColors.primary.withValues(alpha: 0.25),
                ),
              ),
              child: const Icon(
                Icons.dns_rounded,
                color: AppColors.primary,
                size: 36,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              strings.noNodesTitle,
              style: AppTypography.display('', color: colors.textPrimary, size: 20),
            ),
            const SizedBox(height: 8),
            Text(
              strings.noNodesSubtitle,
              style: AppTypography.mono(
                '',
                color: colors.textSecondary,
                size: 12,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add_link_rounded),
              label: Text(strings.addNode),
            ),
          ],
        ),
      ),
    );
  }
}
