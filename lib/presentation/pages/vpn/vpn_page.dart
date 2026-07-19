import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/constants/route_constants.dart';
import 'package:vless_vpn_app/core/localization/app_strings.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/core/utils/server_grouper.dart';
import 'package:vless_vpn_app/domain/entities/ping_target.dart';
import 'package:vless_vpn_app/domain/entities/ping_thresholds.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/entities/split_tunnel_rule.dart';
import 'package:vless_vpn_app/domain/entities/vpn_status.dart';
import 'package:vless_vpn_app/models/tunnel_config.dart';
import 'package:vless_vpn_app/presentation/blocs/locale/locale_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/server_list/server_list_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/split_tunnel/split_tunnel_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/vpn_connection/vpn_connection_bloc.dart';
import 'package:vless_vpn_app/presentation/pages/servers/servers_page_helpers.dart';
import 'package:vless_vpn_app/presentation/widgets/add_server_sheet.dart';
import 'package:vless_vpn_app/presentation/widgets/ambient/ambient_background.dart';
import 'package:vless_vpn_app/presentation/widgets/ambient/ambient_traffic_panel.dart';
import 'package:vless_vpn_app/presentation/widgets/ambient/speedometer_icon.dart';
import 'package:vless_vpn_app/presentation/widgets/section_header.dart';
import 'package:vless_vpn_app/presentation/widgets/server_tile.dart';
import 'package:vless_vpn_app/presentation/widgets/vk_turn_proxy_section.dart';
import 'package:vless_vpn_app/services/tunnel_config_storage.dart';
import 'package:vless_vpn_app/services/vk_turn_proxy_service.dart';

@visibleForTesting
bool vpnTargetPingIsPinging({
  required bool isPinging,
  required bool hasNodeResult,
  required bool hasTargetResult,
}) =>
    isPinging && hasNodeResult && !hasTargetResult;

@visibleForTesting
String? resolveVpnPingServerId({
  required ServerListLoaded serverList,
  required String? vpnCurrentServerId,
  required bool vpnIsConnected,
}) {
  if (serverList.selectedServerId != null) {
    return serverList.selectedServerId;
  }
  if (vpnIsConnected && vpnCurrentServerId != null) {
    return vpnCurrentServerId;
  }
  return null;
}

@visibleForTesting
({
  int? nodeLatencyMs,
  int? targetLatencyMs,
  bool isNodePinging,
  bool isTargetPinging,
  bool hasNodeResult,
  bool hasTargetResult,
}) resolveVpnTrafficPingData({
  required ServerListLoaded serverList,
  required String? serverId,
}) {
  if (serverId == null) {
    return (
      nodeLatencyMs: null,
      targetLatencyMs: null,
      isNodePinging: false,
      isTargetPinging: false,
      hasNodeResult: false,
      hasTargetResult: false,
    );
  }
  final hasNode = serverList.pings.containsKey(serverId);
  final hasTarget = serverList.targetSitePings.containsKey(serverId);
  return (
    nodeLatencyMs: serverList.pings[serverId],
    targetLatencyMs: serverList.targetSitePings[serverId],
    isNodePinging: serverList.isPinging && !hasNode,
    isTargetPinging: vpnTargetPingIsPinging(
      isPinging: serverList.isPinging,
      hasNodeResult: hasNode,
      hasTargetResult: hasTarget,
    ),
    hasNodeResult: hasNode,
    hasTargetResult: hasTarget,
  );
}

/// Merged Home + Nodes screen: traffic panel on top, actions bar and the
/// full server list below. Tapping a server tile connects, tapping the
/// active one disconnects.
class VpnPage extends StatefulWidget {
  const VpnPage({super.key});

  @override
  State<VpnPage> createState() => _VpnPageState();
}

class _VpnPageState extends State<VpnPage> with AutomaticKeepAliveClientMixin {
  final AmbientRippleController _rippleController = AmbientRippleController();

  /// Last pointer-down position on a tile; the light wave starts here.
  Offset? _pendingTapPosition;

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

  @override
  void dispose() {
    _rippleController.dispose();
    super.dispose();
  }

  /// Soft light wave from the tap point across the whole screen.
  void _fireRipple({required bool willConnect}) {
    final size = MediaQuery.of(context).size;
    final origin =
        _pendingTapPosition ?? Offset(size.width / 2, size.height / 2);
    _rippleController.ripple(
      origin,
      color: willConnect
          ? const Color(0xFF14B8A6) // living teal
          : const Color(0xFF3B82F6), // back to calm blue
    );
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
        title: Text(
          isDirect ? strings.deleteDirectLinks : strings.deleteSubscription,
        ),
        content: Text(strings.deleteGroupConfirm(group.servers.length)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(strings.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style:
                TextButton.styleFrom(foregroundColor: AppColors.disconnected),
            child: Text(strings.delete),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await cubit.deleteSubscriptionGroup(group.id);
    }
  }

  /// Tap on a server tile: connect to it, or disconnect when it is already
  /// the active VPN session.
  Future<void> _handleServerTap(Server server) async {
    final cubit = context.read<ServerListCubit>();
    final vpnBloc = context.read<VpnConnectionBloc>();
    final splitCubit = context.read<SplitTunnelCubit>();
    final strings = context.strings;
    final vpnState = vpnBloc.state;

    final isActiveSession =
        (vpnState.isConnected || vpnState.vpnStatus.isConnecting) &&
            vpnState.currentServer?.id == server.id;

    _fireRipple(willConnect: !isActiveSession);

    await cubit.cancelPing();

    if (isActiveSession) {
      vpnBloc.add(VpnDisconnectRequested());
      return;
    }

    await cubit.selectServer(server.id);
    if (!mounted) return;

    final splitState = splitCubit.state;
    final splitConfig = splitState is SplitTunnelLoaded
        ? splitState.config
        : const SplitTunnelConfig();

    if (vpnBloc.state.isConnected) {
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
      return;
    }

    if (!vpnBloc.state.vpnStatus.isConnecting) {
      vpnBloc.add(
        VpnConnectRequested(server: server, splitTunnelConfig: splitConfig),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final colors = context.colors;
    final strings = context.strings;

    return AmbientVpnBackground(
      rippleController: _rippleController,
      child: _buildBody(context, colors, strings),
    );
  }

  Widget _buildBody(
    BuildContext context,
    AppThemeColors colors,
    AppStrings strings,
  ) {
    return BlocListener<VpnConnectionBloc, VpnConnectionState>(
      listenWhen: (previous, current) =>
          current.vpnStatus.status == VpnConnectionStatus.error &&
          current.errorMessage != null,
      listener: (context, state) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(strings.errorPrefix(state.errorMessage!)),
            backgroundColor: colors.card,
          ),
        );
      },
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _VpnHeader(strings: strings, colors: colors),
            ),
            const SizedBox(height: 16),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: RepaintBoundary(child: _VpnTrafficSection()),
            ),
            const SizedBox(height: 12),
            Expanded(
                child: _VpnServerList(
              onAdd: _handleAdd,
              onPingAll: _pingAll,
              onRefreshSubscription: _refreshSubscription,
              onDeleteServer: _deleteServer,
              onDeleteGroup: _deleteGroup,
              onServerTap: _handleServerTap,
              onTilePointerDown: (position) => _pendingTapPosition = position,
              onVkToggleTap: (willConnect) =>
                  _fireRipple(willConnect: willConnect),
            )),
          ],
        ),
      ),
    );
  }
}

class _VpnHeader extends StatelessWidget {
  final AppStrings strings;
  final AppThemeColors colors;

  const _VpnHeader({required this.strings, required this.colors});

  @override
  Widget build(BuildContext context) {
    return Row(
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
        // Account entry — sits left of the config icon. Hidden in the plain
        // client build (ACCOUNT_ENABLED=false).
        if (AppConstants.accountEnabled)
          AmbientTapWave(
            child: IconButton(
              tooltip: 'Аккаунт',
              onPressed: () => context.push(
                RouteConstants.account,
                extra: context.read<ServerListCubit>(),
              ),
              iconSize: 30,
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              icon: Icon(
                Icons.account_circle_outlined,
                color: colors.textPrimary.withValues(alpha: 0.85),
              ),
            ),
          ),
        // Config entry — a bare icon floating on the light field,
        // sized to mirror the app logo on the left.
        AmbientTapWave(
          child: IconButton(
            tooltip: strings.configTitle,
            onPressed: () => context.go(RouteConstants.settings),
            iconSize: 32,
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            icon: Icon(
              Icons.tune_rounded,
              color: colors.textPrimary.withValues(alpha: 0.85),
            ),
          ),
        ),
      ],
    );
  }
}

/// Speed / totals / ping panel pinned above the server list.
class _VpnTrafficSection extends StatelessWidget {
  const _VpnTrafficSection();

  @override
  Widget build(BuildContext context) {
    return BlocSelector<
        VpnConnectionBloc,
        VpnConnectionState,
        ({
          bool isConnected,
          int uploadBytesPerSec,
          int downloadBytesPerSec,
          int totalUploadBytes,
          int totalDownloadBytes,
          String? currentServerId,
        })>(
      selector: (state) => (
        isConnected: state.isConnected,
        uploadBytesPerSec: state.uploadBytesPerSec,
        downloadBytesPerSec: state.downloadBytesPerSec,
        totalUploadBytes: state.totalUploadBytes,
        totalDownloadBytes: state.totalDownloadBytes,
        currentServerId: state.currentServer?.id,
      ),
      builder: (context, trafficData) {
        return BlocSelector<
            ServerListCubit,
            ServerListState,
            ({
              int? nodeLatencyMs,
              int? targetLatencyMs,
              bool isNodePinging,
              bool isTargetPinging,
              bool hasNodeResult,
              bool hasTargetResult,
              PingTarget pingTarget,
              PingThresholds pingThresholds,
            })>(
          selector: (state) {
            if (state is! ServerListLoaded) {
              return (
                nodeLatencyMs: null,
                targetLatencyMs: null,
                isNodePinging: false,
                isTargetPinging: false,
                hasNodeResult: false,
                hasTargetResult: false,
                pingTarget: PingTarget.defaultTarget,
                pingThresholds: PingThresholds.defaults,
              );
            }
            final serverId = resolveVpnPingServerId(
              serverList: state,
              vpnCurrentServerId: trafficData.currentServerId,
              vpnIsConnected: trafficData.isConnected,
            );
            final ping = resolveVpnTrafficPingData(
              serverList: state,
              serverId: serverId,
            );
            return (
              nodeLatencyMs: ping.nodeLatencyMs,
              targetLatencyMs: ping.targetLatencyMs,
              isNodePinging: ping.isNodePinging,
              isTargetPinging: ping.isTargetPinging,
              hasNodeResult: ping.hasNodeResult,
              hasTargetResult: ping.hasTargetResult,
              pingTarget: state.pingTarget,
              pingThresholds: state.pingThresholds,
            );
          },
          builder: (context, pingData) {
            final isVkTurn =
                trafficData.currentServerId == AppConstants.vkTurnProxyServerId;
            if (isVkTurn && trafficData.isConnected) {
              return StreamBuilder<VkTurnProxyStatus>(
                stream: VkTurnProxyService.instance.statusStream,
                initialData: VkTurnProxyService.instance.status,
                builder: (context, snapshot) {
                  final status = snapshot.data;
                  final target = TunnelConfigStorage.instance.streamCount;
                  final ready = status?.readyStreams ?? 0;
                  final warmupHint = ready < target
                      ? 'Потоки: $ready/$target · полная скорость через ~${((target - ready) * 0.2 + 25).ceil()} с'
                      : null;
                  return AmbientTrafficPanel(
                    showLiveTraffic: trafficData.isConnected,
                    uploadBytesPerSec: trafficData.uploadBytesPerSec,
                    downloadBytesPerSec: trafficData.downloadBytesPerSec,
                    totalUploadBytes: trafficData.totalUploadBytes,
                    totalDownloadBytes: trafficData.totalDownloadBytes,
                    warmupHint: warmupHint,
                    hasNodeResult: pingData.hasNodeResult,
                    hasTargetResult: pingData.hasTargetResult,
                    nodeLatencyMs: pingData.nodeLatencyMs,
                    targetLatencyMs: pingData.targetLatencyMs,
                    isNodePinging: pingData.isNodePinging,
                    isTargetPinging: pingData.isTargetPinging,
                    pingTarget: pingData.pingTarget,
                    pingThresholds: pingData.pingThresholds,
                  );
                },
              );
            }
            return AmbientTrafficPanel(
              showLiveTraffic: trafficData.isConnected,
              uploadBytesPerSec: trafficData.uploadBytesPerSec,
              downloadBytesPerSec: trafficData.downloadBytesPerSec,
              totalUploadBytes: trafficData.totalUploadBytes,
              totalDownloadBytes: trafficData.totalDownloadBytes,
              hasNodeResult: pingData.hasNodeResult,
              hasTargetResult: pingData.hasTargetResult,
              nodeLatencyMs: pingData.nodeLatencyMs,
              targetLatencyMs: pingData.targetLatencyMs,
              isNodePinging: pingData.isNodePinging,
              isTargetPinging: pingData.isTargetPinging,
              pingTarget: pingData.pingTarget,
              pingThresholds: pingData.pingThresholds,
            );
          },
        );
      },
    );
  }
}

/// Compact toolbar above the list: ping target, ping all, refresh, add.
class _VpnActionsBar extends StatelessWidget {
  final VoidCallback onAdd;
  final VoidCallback onPingAll;
  final VoidCallback onRefreshSubscription;

  /// Hidden when a single subscription carries its own ping/refresh
  /// controls on the group header.
  final bool showSpeedActions;

  const _VpnActionsBar({
    required this.onAdd,
    required this.onPingAll,
    required this.onRefreshSubscription,
    this.showSpeedActions = true,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final strings = context.strings;

    // Fluid Ambient: controls float on the light field — no card, no border.
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: BlocBuilder<ServerListCubit, ServerListState>(
        buildWhen: serversAppBarBuildWhen,
        builder: (context, state) {
          final loadedState = state is ServerListLoaded ? state : null;
          final loaded = loadedState != null && loadedState.servers.isNotEmpty;
          final isPinging = loadedState?.isPinging ?? false;
          // Only spin this bar's icon for a global ping-all; a per-subscription
          // ping spins that group's own icon, not this one.
          final isGlobalPinging =
              isPinging && loadedState?.pingingSourceGroupId == null;
          final isRestoringVpn = loadedState?.isRestoringVpn ?? false;
          final isBusy = isPinging || isRestoringVpn;

          return Row(
            children: [
              Expanded(
                child: Text(
                  strings.nodesTitle,
                  style: AppTypography.label(
                    '',
                    color: colors.textSecondary,
                    size: 11,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (showSpeedActions)
                AmbientTapWave(
                  child: IconButton(
                    tooltip:
                        isRestoringVpn ? strings.restoringVpn : strings.pingAll,
                    visualDensity: VisualDensity.compact,
                    onPressed: loaded && !isBusy ? onPingAll : null,
                    icon: isRestoringVpn
                        ? const Icon(
                            Icons.sync_rounded,
                            size: 20,
                            color: AppColors.accent,
                          )
                        : isGlobalPinging
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.primary,
                                ),
                              )
                            : SpeedometerIcon(
                                size: 20,
                                color: loaded && !isBusy
                                    ? colors.textPrimary.withValues(alpha: 0.85)
                                    : colors.textPrimary
                                        .withValues(alpha: 0.35),
                              ),
                  ),
                ),
              if (showSpeedActions)
                AmbientTapWave(
                  child: IconButton(
                    tooltip: strings.refreshSubscription,
                    visualDensity: VisualDensity.compact,
                    onPressed: loaded && !isBusy ? onRefreshSubscription : null,
                    icon: const Icon(Icons.sync_rounded, size: 20),
                  ),
                ),
              AmbientTapWave(
                child: IconButton(
                  tooltip: strings.add,
                  visualDensity: VisualDensity.compact,
                  onPressed: onAdd,
                  icon: const Icon(
                    Icons.add_link_rounded,
                    size: 20,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _VpnServerList extends StatelessWidget {
  final VoidCallback onAdd;
  final VoidCallback onPingAll;
  final VoidCallback onRefreshSubscription;
  final void Function(Server server) onDeleteServer;
  final Future<void> Function(ServerGroup group) onDeleteGroup;
  final Future<void> Function(Server server) onServerTap;
  final void Function(Offset globalPosition) onTilePointerDown;
  final void Function(bool willConnect) onVkToggleTap;

  const _VpnServerList({
    required this.onAdd,
    required this.onPingAll,
    required this.onRefreshSubscription,
    required this.onDeleteServer,
    required this.onDeleteGroup,
    required this.onServerTap,
    required this.onTilePointerDown,
    required this.onVkToggleTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final strings = context.strings;

    // Highlight follows the real VPN session, not the stored selection —
    // a tile lights up while we are connected (or connecting) to it.
    return BlocSelector<VpnConnectionBloc, VpnConnectionState,
        ({String? currentServerId, bool sessionActive})>(
      selector: (state) => (
        currentServerId: state.currentServer?.id,
        sessionActive: state.isConnected || state.vpnStatus.isConnecting,
      ),
      builder: (context, vpnSession) =>
          BlocBuilder<ServerListCubit, ServerListState>(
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

          if (state is! ServerListLoaded) return const SizedBox.shrink();

          final vkSectionVisible = state.vkTurnProxySectionVisible;
          Widget buildActionsBar({required bool showSpeedActions}) => Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 2),
                child: _VpnActionsBar(
                  onAdd: onAdd,
                  onPingAll: onPingAll,
                  onRefreshSubscription: onRefreshSubscription,
                  showSpeedActions: showSpeedActions,
                ),
              );

          if (state.servers.isEmpty) {
            // Nodes bar stays pinned; only the content below scrolls.
            return Column(
              children: [
                const SizedBox(height: 4),
                buildActionsBar(showSpeedActions: true),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 24),
                    children: [
                      Listener(
                        behavior: HitTestBehavior.translucent,
                        onPointerDown: (event) =>
                            onTilePointerDown(event.position),
                        child: VkTurnProxySection(
                          sectionVisible: vkSectionVisible,
                          unlocked: state.vkTurnProxyUnlocked,
                          onToggleTap: onVkToggleTap,
                        ),
                      ),
                      _EmptyState(onAdd: onAdd, strings: strings),
                    ],
                  ),
                ),
              ],
            );
          }

          final visibleServers = state.servers
              .where((s) => s.sourceGroup != AppConstants.bootstrapGroupId)
              .where((s) => !(s.isVless &&
                  s.network == 'xhttp' &&
                  state.xhttpHiddenGroupIds.contains(s.sourceGroup)))
              .toList();
          final groups = ServerGrouper.group(
            visibleServers,
            groupOrder: state.subscriptionGroupOrder,
          );
          final subscriptionGroups =
              groups.where((g) => g.id != 'direct').toList();
          final cubit = context.read<ServerListCubit>();

          // A lone subscription carries its own controls on the header, so
          // the global ping/refresh buttons in the bar are redundant.
          final singleSubscriptionOnly =
              groups.length == 1 && subscriptionGroups.length == 1;
          // Nodes bar stays pinned above the scrolling list.
          // Optional slot 0 of the list — VK TURN tile.
          final headerCount = vkSectionVisible ? 1 : 0;

          return Column(
            children: [
              const SizedBox(height: 4),
              buildActionsBar(showSpeedActions: !singleSubscriptionOnly),
              Expanded(
                child: ShaderMask(
                  shaderCallback: (rect) => const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    // Fade content into the top edge instead of a hard cut.
                    colors: [Colors.transparent, Colors.black],
                    stops: [0.0, 0.05],
                  ).createShader(rect),
                  blendMode: BlendMode.dstIn,
                  child: ListView.builder(
                  padding: const EdgeInsets.only(top: 8, bottom: 24),
                  itemCount: groups.length + headerCount,
                  itemBuilder: (context, index) {
                    if (vkSectionVisible && index == 0) {
                      return Listener(
                        behavior: HitTestBehavior.translucent,
                        onPointerDown: (event) =>
                            onTilePointerDown(event.position),
                        child: VkTurnProxySection(
                          sectionVisible: true,
                          unlocked: state.vkTurnProxyUnlocked,
                          onToggleTap: onVkToggleTap,
                        ),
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
                                    onPressed: () =>
                                        cubit.pingAll(sourceGroupId: group.id),
                                  ),
                                // The only subscription gets an inline refresh.
                                if (group.id != 'direct' &&
                                    subscriptionGroups.length == 1)
                                  AmbientTapWave(
                                    child: IconButton(
                                      tooltip: strings.refreshSubscription,
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(
                                        minWidth: 36,
                                        minHeight: 36,
                                      ),
                                      onPressed: !state.isPinging &&
                                              !state.isRestoringVpn
                                          ? onRefreshSubscription
                                          : null,
                                      icon: Icon(
                                        Icons.sync_rounded,
                                        size: 20,
                                        color: !state.isPinging &&
                                                !state.isRestoringVpn
                                            ? AppColors.primary
                                            : AppColors.primary
                                                .withValues(alpha: 0.38),
                                      ),
                                    ),
                                  ),
                                _GroupMenu(
                                  isDirect: group.id == 'direct',
                                  onRefresh: group.id != 'direct'
                                      ? onRefreshSubscription
                                      : null,
                                  onMoveToTop: group.id != 'direct' &&
                                          subscriptionGroups.isNotEmpty &&
                                          subscriptionGroups.first.id !=
                                              group.id
                                      ? () => cubit
                                          .moveSubscriptionGroupToTop(group.id)
                                      : null,
                                  onDelete: () => onDeleteGroup(group),
                                  canDelete: !state.accountOwnedGroupIds
                                      .contains(group.id),
                                  hasXhttpNodes: state.servers.any((s) =>
                                      s.sourceGroup == group.id &&
                                      s.isVless &&
                                      s.network == 'xhttp'),
                                  hideXhttpNodes: state.xhttpHiddenGroupIds
                                      .contains(group.id),
                                  onToggleHideXhttp: () =>
                                      cubit.toggleHideXhttpNodes(group.id),
                                  strings: strings,
                                  color: colors.textSecondary,
                                ),
                              ],
                            ),
                          ),
                          // Smooth height animation on expand/collapse.
                          AnimatedSize(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOutCubic,
                            alignment: Alignment.topCenter,
                            child: !isExpanded
                                ? const SizedBox(width: double.infinity)
                                : Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      ...group.servers.map((server) {
                                        final isSelected =
                                            vpnSession.sessionActive &&
                                                server.id ==
                                                    vpnSession.currentServerId;

                                        return Listener(
                                          behavior:
                                              HitTestBehavior.translucent,
                                          onPointerDown: (event) =>
                                              onTilePointerDown(
                                                  event.position),
                                          child: ServerTile(
                                            server: server,
                                            isSelected: isSelected,
                                            pingTarget: state.pingTarget,
                                            pingThresholds:
                                                state.pingThresholds,
                                            holdEnabled:
                                                state.configEditingEnabled,
                                            onHoldTriggered: state
                                                    .configEditingEnabled
                                                ? () => context.push(
                                                      RouteConstants
                                                          .serverInspector,
                                                      extra: server,
                                                    )
                                                : null,
                                            onTap: () => unawaited(
                                                onServerTap(server)),
                                            onDelete: () =>
                                                onDeleteServer(server),
                                          ),
                                        );
                                      }),
                                    ],
                                  ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                ),
              ),
            ],
          );
        },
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
    return AmbientTapWave(
      child: IconButton(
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
            : SpeedometerIcon(
                size: 20,
                color: enabled
                    ? AppColors.primary
                    : AppColors.primary.withValues(alpha: 0.38),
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
  final bool canDelete;
  final bool hasXhttpNodes;
  final bool hideXhttpNodes;
  final VoidCallback onToggleHideXhttp;
  final AppStrings strings;
  final Color color;

  const _GroupMenu({
    required this.isDirect,
    required this.onRefresh,
    this.onMoveToTop,
    required this.onDelete,
    required this.canDelete,
    required this.hasXhttpNodes,
    required this.hideXhttpNodes,
    required this.onToggleHideXhttp,
    required this.strings,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return AmbientTapWave(
      child: PopupMenuButton<String>(
        icon: Icon(Icons.more_vert_rounded, color: color, size: 20),
        onSelected: (value) {
          if (value == 'refresh') onRefresh?.call();
          if (value == 'move_top') onMoveToTop?.call();
          if (value == 'toggle_xhttp') onToggleHideXhttp();
          if (value == 'delete') onDelete();
        },
        itemBuilder: (context) => [
          if (hasXhttpNodes)
            PopupMenuItem(
              value: 'toggle_xhttp',
              child: Row(
                children: [
                  Icon(
                    hideXhttpNodes
                        ? Icons.visibility_rounded
                        : Icons.visibility_off_rounded,
                    size: 18,
                  ),
                  const SizedBox(width: 10),
                  Text(hideXhttpNodes
                      ? 'Показать xhttp ноды'
                      : 'Скрыть xhttp ноды'),
                ],
              ),
            ),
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
          if (canDelete)
            PopupMenuItem(
              value: 'delete',
              child: Row(
                children: [
                  const Icon(
                    Icons.delete_outline_rounded,
                    size: 18,
                    color: AppColors.disconnected,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    isDirect
                        ? strings.deleteDirectLinks
                        : strings.deleteSubscription,
                  ),
                ],
              ),
            ),
        ],
      ),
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
              style: AppTypography.display(
                '',
                color: colors.textPrimary,
                size: 20,
              ),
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
            AmbientTapWave(
              child: ElevatedButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.add_link_rounded),
                label: Text(strings.addNode),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
