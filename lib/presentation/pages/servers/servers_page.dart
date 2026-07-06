import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:vless_vpn_app/core/constants/route_constants.dart';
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
import 'package:vless_vpn_app/presentation/widgets/vk_turn_proxy_section.dart';
import 'package:vless_vpn_app/presentation/widgets/add_server_sheet.dart';
import 'package:vless_vpn_app/presentation/widgets/section_header.dart';
import 'package:vless_vpn_app/presentation/pages/servers/servers_page_helpers.dart';
import 'package:vless_vpn_app/presentation/widgets/server_tile.dart';
import 'package:vless_vpn_app/presentation/widgets/tech_grid_background.dart';

class ServersPage extends StatefulWidget {
  const ServersPage({super.key});

  @override
  State<ServersPage> createState() => _ServersPageState();
}

class _ServersPageState extends State<ServersPage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    final state = context.read<ServerListCubit>().state;
    if (state is! ServerListLoaded) {
      unawaited(context.read<ServerListCubit>().loadServers());
    }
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
    super.build(context);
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
              buildWhen: serversAppBarBuildWhen,
              builder: (context, state) {
                final loaded = state is ServerListLoaded && state.servers.isNotEmpty;
                final isPinging = state is ServerListLoaded && state.isPinging;
                final isRestoringVpn =
                    state is ServerListLoaded && state.isRestoringVpn;
                final isBusy = isPinging || isRestoringVpn;
                final loadedState = state is ServerListLoaded ? state : null;
                return Row(
                  children: [
                    if (loaded && loadedState != null)
                      PopupMenuButton<PingTarget>(
                        tooltip: strings.pingTargetLabel,
                        enabled: !isBusy,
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
                      tooltip: isRestoringVpn
                          ? strings.restoringVpn
                          : strings.pingAll,
                      onPressed: loaded && !isBusy ? _pingAll : null,
                      icon: isRestoringVpn
                          ? const Icon(
                              Icons.sync_rounded,
                              color: AppColors.accent,
                            )
                          : isPinging
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppColors.primary,
                                  ),
                                )
                              : const Icon(Icons.speed_rounded),
                    ),
                    IconButton(
                      tooltip: strings.refreshSubscription,
                      onPressed: loaded && !isBusy
                          ? _refreshSubscription
                          : null,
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
          buildWhen: serversBodyBuildWhen,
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
              final vkSectionVisible = state.vkTurnProxySectionVisible;
              final vkSlotCount = vkSectionVisible ? 1 : 0;

              if (state.servers.isEmpty) {
                return ListView(
                  padding: const EdgeInsets.fromLTRB(0, 8, 0, 100),
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: SectionHeader(title: 'Серверы'),
                    ),
                    VkTurnProxySection(
                      sectionVisible: vkSectionVisible,
                      unlocked: state.vkTurnProxyUnlocked,
                    ),
                    _EmptyState(onAdd: _handleAdd, strings: strings),
                  ],
                );
              }

              final groups = ServerGrouper.group(
                state.servers,
                groupOrder: state.subscriptionGroupOrder,
              );
              final subscriptionGroups =
                  groups.where((g) => g.id != 'direct').toList();
              final cubit = context.read<ServerListCubit>();

              // Optional VK TURN slot after the "Серверы" header.
              final headerCount = 1 + vkSlotCount;

              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(0, 8, 0, 100),
                itemCount: groups.length + headerCount,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: SectionHeader(title: 'Серверы'),
                    );
                  }
                  if (vkSectionVisible && index == 1) {
                    return VkTurnProxySection(
                      sectionVisible: true,
                      unlocked: state.vkTurnProxyUnlocked,
                    );
                  }
                  final groupIndex = index - headerCount;
                  final group = groups[groupIndex];
                  final isExpanded =
                      !state.collapsedGroupIds.contains(group.id);

                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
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
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (group.id != 'direct')
                              _SubscriptionPingButton(
                                enabled: !state.isPinging &&
                                    !state.isRestoringVpn,
                                isAnimating: state.isPinging &&
                                    state.pingingSourceGroupId == group.id,
                                tooltip: strings.pingSubscription,
                                onPressed: () => cubit.pingAll(
                                  sourceGroupId: group.id,
                                ),
                              ),
                            _GroupMenu(
                              isDirect: group.id == 'direct',
                              onRefresh: group.id != 'direct'
                                  ? _refreshSubscription
                                  : null,
                              onMoveToTop: group.id != 'direct' &&
                                      subscriptionGroups.isNotEmpty &&
                                      subscriptionGroups.first.id != group.id
                                  ? () => cubit.moveSubscriptionGroupToTop(
                                        group.id,
                                      )
                                  : null,
                              onDelete: () => _deleteGroup(group),
                              strings: strings,
                              color: colors.textSecondary,
                            ),
                          ],
                        ),
                      ),
                      if (isExpanded)
                        ...group.servers.map((server) {
                            final isSelected =
                                server.id == state.selectedServerId;

                            return ServerTile(
                              server: server,
                              isSelected: isSelected,
                              pingTarget: state.pingTarget,
                              pingThresholds: state.pingThresholds,
                              holdEnabled: state.configEditingEnabled,
                              onHoldTriggered: state.configEditingEnabled
                                  ? () => context.push(
                                        RouteConstants.serverInspector,
                                        extra: server,
                                      )
                                  : null,
                              onTap: () async {
                                final current = cubit.state;
                                if (current is! ServerListLoaded) return;
                                if (server.id == current.selectedServerId) {
                                  return;
                                }

                                final vpnBloc =
                                    context.read<VpnConnectionBloc>();
                                final splitCubit =
                                    context.read<SplitTunnelCubit>();

                                await cubit.cancelPing();
                                await cubit.selectServer(server.id);
                                if (!context.mounted) return;

                                if (vpnBloc.state.isConnected) {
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
                          }),
                    ],
                    ),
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

class _SubscriptionPingButton extends StatelessWidget {
  final bool enabled;
  final bool isAnimating;
  final String tooltip;
  final VoidCallback onPressed;

  const _SubscriptionPingButton({
    required this.enabled,
    required this.isAnimating,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: enabled ? onPressed : null,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
      icon: isAnimating
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.primary,
              ),
            )
          : Icon(
              Icons.speed_rounded,
              color: enabled
                  ? AppColors.primary
                  : AppColors.primary.withValues(alpha: 0.38),
              size: 20,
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
