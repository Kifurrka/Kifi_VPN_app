import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:vless_vpn_app/core/constants/route_constants.dart';
import 'package:vless_vpn_app/core/localization/app_strings.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/domain/entities/ping_target.dart';
import 'package:vless_vpn_app/domain/entities/ping_thresholds.dart';
import 'package:vless_vpn_app/domain/entities/split_tunnel_rule.dart';
import 'package:vless_vpn_app/domain/entities/vpn_status.dart';
import 'package:vless_vpn_app/presentation/blocs/locale/locale_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/server_list/server_list_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/split_tunnel/split_tunnel_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/vpn_connection/vpn_connection_bloc.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/presentation/widgets/add_server_sheet.dart';
import 'package:vless_vpn_app/presentation/widgets/latency_badge.dart';
import 'package:vless_vpn_app/presentation/widgets/connection_button.dart';
import 'package:vless_vpn_app/presentation/widgets/tech_grid_background.dart';
import 'package:vless_vpn_app/models/tunnel_config.dart';
import 'package:vless_vpn_app/presentation/widgets/traffic_display.dart';
import 'package:vless_vpn_app/presentation/widgets/vk_turn_home_plaque.dart';
import 'package:vless_vpn_app/services/tunnel_config_storage.dart';
import 'package:vless_vpn_app/services/vk_turn_proxy_service.dart';

const _kHomeButtonVerticalPadding = 12.0;
const _kHomeConnectionButtonHeight = 220.0;
const _kHomePlaqueGap = 8.0;
const _kHomeRecommendedPanelHeight = 84.0;
const _kPlaqueStackHeight =
    _kHomeRecommendedPanelHeight + _kHomePlaqueGap + kHomePanelHeight;
const _kHomeControlsHeight =
    _kHomeButtonVerticalPadding * 2 +
    _kHomeConnectionButtonHeight +
    _kPlaqueStackHeight;
const _kHomeConnectionButtonSlotHeight =
    _kHomeConnectionButtonHeight + _kHomeButtonVerticalPadding * 2;
const _kHomeTrafficSlotHeight = kHomePanelHeightWithPing;
const _kHomeTrafficBottomGap = 12.0;
const _kStatusBannerAnimDuration = Duration(milliseconds: 475);
const _kStatusUptimeRowHeight = 18.0;
final _kHomeConnectionButtonKey =
    GlobalKey(debugLabel: 'home_connection_button');

String _formatVpnDuration(Duration d) {
  final h = d.inHours.toString().padLeft(2, '0');
  final m = (d.inMinutes % 60).toString().padLeft(2, '0');
  final s = (d.inSeconds % 60).toString().padLeft(2, '0');
  return '$h:$m:$s';
}

Color _homePanelBackground(BuildContext context) {
  final colors = context.colors;
  return Color.lerp(colors.background, colors.card, 0.88)!;
}

Color _manualPanelBackground(BuildContext context) {
  final colors = context.colors;
  return Color.lerp(colors.background, colors.card, 0.92)!;
}

@visibleForTesting
double manualPlaqueOpacity({
  required bool isMerging,
  required double mergeValue,
  required bool manualHiddenAfterMerge,
}) {
  if (isMerging) return 1.0 - mergeValue;
  if (manualHiddenAfterMerge) return 0.0;
  return 1.0;
}

@visibleForTesting
bool recommendedTargetPingIsPinging({
  required bool isPinging,
  required bool hasNodeResult,
  required bool hasTargetResult,
}) =>
    isPinging && hasNodeResult && !hasTargetResult;

@visibleForTesting
bool shouldShowVkTurnHomePlaque({
  required ServerListLoaded serverState,
  required bool hasVkProfile,
  required String? vpnCurrentServerId,
  required bool vpnIsConnected,
  bool vpnIsConnecting = false,
}) {
  if (!serverState.vkTurnProxyUnlocked || !hasVkProfile) {
    return false;
  }

  final selectedId = serverState.selectedServerId;

  // User picked a regular node — show that node on home, not VK TURN.
  if (selectedId != null && selectedId != AppConstants.vkTurnProxyServerId) {
    return false;
  }

  if (selectedId == AppConstants.vkTurnProxyServerId) {
    return true;
  }

  // No explicit selection: show VK while the active VPN session is VK TURN.
  return (vpnIsConnected || vpnIsConnecting) &&
      vpnCurrentServerId == AppConstants.vkTurnProxyServerId;
}

@visibleForTesting
String? resolveHomePingServerId({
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
  return serverList.displayRecommendedServer?.id;
}

@visibleForTesting
({
  int? nodeLatencyMs,
  int? targetLatencyMs,
  bool isNodePinging,
  bool isTargetPinging,
  bool hasNodeResult,
  bool hasTargetResult,
}) resolveHomeTrafficPingData({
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
    isTargetPinging: recommendedTargetPingIsPinging(
      isPinging: serverList.isPinging,
      hasNodeResult: hasNode,
      hasTargetResult: hasTarget,
    ),
    hasNodeResult: hasNode,
    hasTargetResult: hasTarget,
  );
}

@visibleForTesting
VpnConnectionEvent? buildRecommendedServerConnectionEvent({
  required VpnConnectionState vpnState,
  required Server server,
  required SplitTunnelConfig splitConfig,
}) {
  if (vpnState.isConnected) {
    return VpnSwitchServerRequested(
      server: server,
      splitTunnelConfig: splitConfig,
    );
  }
  if (vpnState.isConnecting) {
    return null;
  }
  return VpnConnectRequested(
    server: server,
    splitTunnelConfig: splitConfig,
  );
}

class HomePage extends StatelessWidget {
  const HomePage({super.key});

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

  Future<void> _handleButtonTap(
    BuildContext context,
    VpnConnectionState vpnState,
  ) async {
    final bloc = context.read<VpnConnectionBloc>();
    final serverListCubit = context.read<ServerListCubit>();

    if (vpnState.isConnected || vpnState.isConnecting) {
      await serverListCubit.cancelPing();
      bloc.add(VpnDisconnectRequested());
      return;
    }

    await serverListCubit.cancelPing();

    final serverState = context.read<ServerListCubit>().state;
    if (serverState is ServerListLoaded &&
        shouldShowVkTurnHomePlaque(
          serverState: serverState,
          hasVkProfile: TunnelConfigStorage.instance.hasProfile,
          vpnCurrentServerId: vpnState.currentServer?.id,
          vpnIsConnected: vpnState.isConnected,
        )) {
      final strings = context.strings;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              strings.vkTurnConnectOnNodesHint,
              style: AppTypography.mono(''),
            ),
          ),
        );
      context.go(RouteConstants.servers);
      return;
    }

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
      child: BlocListener<VpnConnectionBloc, VpnConnectionState>(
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
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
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
                _HomeStatusSection(
                  statusColorFor: _statusColor,
                  statusLabelFor: (status) => _statusLabel(strings, status),
                  textSecondary: colors.textSecondary,
                ),
                Expanded(
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 0,
                        bottom: _kHomeTrafficSlotHeight + _kHomeTrafficBottomGap,
                        child: RepaintBoundary(
                          child: Stack(
                            clipBehavior: Clip.none,
                            alignment: Alignment.bottomCenter,
                            children: [
                              BlocSelector<ServerListCubit, ServerListState,
                                  bool>(
                                selector: (state) =>
                                    state is ServerListLoaded &&
                                    state.servers.isNotEmpty,
                                builder: (context, hasServers) {
                                  if (!hasServers) {
                                    return Align(
                                      alignment: Alignment.bottomCenter,
                                      child: _AddSubscriptionCard(
                                        label: strings.addSubscription,
                                        onTap: () => runSmartAddFlow(context),
                                      ),
                                    );
                                  }

                                  return SizedBox(
                                    height: _kHomeControlsHeight,
                                    width: double.infinity,
                                    child: Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        Positioned(
                                          left: 0,
                                          right: 0,
                                          bottom: 0,
                                          height: _kPlaqueStackHeight,
                                          child: BlocBuilder<ServerListCubit,
                                              ServerListState>(
                                            buildWhen: (previous, current) =>
                                                previous.runtimeType !=
                                                    current.runtimeType ||
                                                (previous is ServerListLoaded &&
                                                    current
                                                        is ServerListLoaded &&
                                                    (previous.servers !=
                                                            current.servers ||
                                                        previous
                                                                .selectedServerId !=
                                                            current
                                                                .selectedServerId ||
                                                        previous.lastRecommendedServerId !=
                                                            current
                                                                .lastRecommendedServerId ||
                                                        previous.displayRecommendedServer?.id !=
                                                            current
                                                                .displayRecommendedServer
                                                                ?.id)),
                                            builder: (context, serverState) {
                                              return                                                 BlocSelector<
                                                    VpnConnectionBloc,
                                                    VpnConnectionState,
                                                    ({
                                                      bool isConnected,
                                                      bool isConnecting,
                                                      String? currentServerId,
                                                    })>(
                                                selector: (state) => (
                                                  isConnected:
                                                      state.isConnected,
                                                  isConnecting:
                                                      state.vpnStatus
                                                          .isConnecting,
                                                  currentServerId: state
                                                      .currentServer?.id,
                                                ),
                                                builder: (context, vpnData) {
                                                  if (serverState
                                                      is! ServerListLoaded) {
                                                    return const SizedBox
                                                        .shrink();
                                                  }
                                                  return RepaintBoundary(
                                                    child: _HomeServerPlaques(
                                                      serverState: serverState,
                                                      vpnIsConnected:
                                                          vpnData.isConnected,
                                                      vpnIsConnecting:
                                                          vpnData.isConnecting,
                                                      vpnCurrentServerId: vpnData
                                                          .currentServerId,
                                                      onManualSelect: () =>
                                                          context.go(
                                                        RouteConstants.servers,
                                                      ),
                                                    ),
                                                  );
                                                },
                                              );
                                            },
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                              BlocSelector<ServerListCubit, ServerListState,
                                  bool>(
                                selector: (state) =>
                                    state is ServerListLoaded &&
                                    state.servers.isNotEmpty,
                                builder: (context, hasServers) {
                                  final onButtonTap = () => _handleButtonTap(
                                        context,
                                        context
                                            .read<VpnConnectionBloc>()
                                            .state,
                                      );

                                  if (!hasServers) {
                                    return Center(
                                      child: _HomeConnectionButton(
                                        onTap: onButtonTap,
                                      ),
                                    );
                                  }

                                  return Align(
                                    alignment: Alignment.bottomCenter,
                                    child: Padding(
                                      padding: const EdgeInsets.only(
                                        bottom: _kPlaqueStackHeight,
                                      ),
                                      child: SizedBox(
                                        height: _kHomeConnectionButtonSlotHeight,
                                        width: double.infinity,
                                        child: _HomeConnectionButton(
                                          onTap: onButtonTap,
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        height: _kHomeTrafficSlotHeight,
                        child: RepaintBoundary(
                          child: const _HomeTrafficSection(),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeTrafficSection extends StatelessWidget {
  const _HomeTrafficSection();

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
            final serverId = resolveHomePingServerId(
              serverList: state,
              vpnCurrentServerId: trafficData.currentServerId,
              vpnIsConnected: trafficData.isConnected,
            );
            final ping = resolveHomeTrafficPingData(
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
            final isVkTurn = trafficData.currentServerId ==
                AppConstants.vkTurnProxyServerId;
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
                  return TrafficDisplay(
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
            return TrafficDisplay(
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

class _HomeConnectionButton extends StatefulWidget {
  final Future<void> Function() onTap;

  const _HomeConnectionButton({required this.onTap});

  @override
  State<_HomeConnectionButton> createState() => _HomeConnectionButtonState();
}

class _HomeConnectionButtonState extends State<_HomeConnectionButton> {
  bool _tapInFlight = false;

  Future<void> _guardedTap() async {
    if (_tapInFlight) return;
    _tapInFlight = true;
    try {
      await widget.onTap();
    } finally {
      if (mounted) setState(() => _tapInFlight = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _kHomeConnectionButtonSlotHeight,
      child: Padding(
        padding:
            const EdgeInsets.symmetric(vertical: _kHomeButtonVerticalPadding),
        child: BlocSelector<VpnConnectionBloc, VpnConnectionState,
            VpnConnectionStatus>(
          selector: (state) => state.vpnStatus.status,
          builder: (context, status) {
            return ConnectionButton(
              key: _kHomeConnectionButtonKey,
              status: status,
              onTap: () => unawaited(_guardedTap()),
            );
          },
        ),
      ),
    );
  }
}

class _HomeServerPlaques extends StatefulWidget {
  final ServerListLoaded serverState;
  final bool vpnIsConnected;
  final bool vpnIsConnecting;
  final String? vpnCurrentServerId;
  final VoidCallback onManualSelect;

  const _HomeServerPlaques({
    required this.serverState,
    required this.vpnIsConnected,
    this.vpnIsConnecting = false,
    required this.vpnCurrentServerId,
    required this.onManualSelect,
  });

  @override
  State<_HomeServerPlaques> createState() => _HomeServerPlaquesState();
}

class _HomeServerPlaquesState extends State<_HomeServerPlaques>
    with SingleTickerProviderStateMixin {
  bool _connectedViaRecommendation = false;
  bool _isMerging = false;
  bool _manualHiddenAfterMerge = false;
  late AnimationController _mergeController;
  late Animation<double> _mergeAnimation;

  @override
  void initState() {
    super.initState();
    _mergeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _mergeAnimation = CurvedAnimation(
      parent: _mergeController,
      curve: Curves.easeInOutCubic,
    );
  }

  @override
  void dispose() {
    _mergeController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _HomeServerPlaques oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_isMerging) return;

    final recommended = widget.serverState.displayRecommendedServer;
    final recommendedId = recommended?.id;
    final oldRecommendedId =
        oldWidget.serverState.displayRecommendedServer?.id;

    if (recommendedId != oldRecommendedId &&
        recommendedId != null &&
        widget.serverState.selectedServerId != recommendedId) {
      _connectedViaRecommendation = false;
      _manualHiddenAfterMerge = false;
      _mergeController.reset();
    }

    if (!widget.vpnIsConnected && _connectedViaRecommendation) {
      _connectedViaRecommendation = false;
      _manualHiddenAfterMerge = false;
      _mergeController.reset();
      _isMerging = false;
    }

    final selectedId = widget.serverState.selectedServerId;
    if (recommendedId != null &&
        selectedId != recommendedId &&
        (_mergeController.isCompleted || _manualHiddenAfterMerge)) {
      _mergeController.reset();
      _manualHiddenAfterMerge = false;
      if (!widget.vpnIsConnected) {
        _connectedViaRecommendation = false;
      }
    }
  }

  Future<void> _connectRecommended(Server server) async {
    if (_isMerging) return;
    _mergeController.reset();
    setState(() => _isMerging = true);

    await _mergeController.forward();
    if (!mounted) return;

    final serverListCubit = context.read<ServerListCubit>();
    await serverListCubit.cancelPing();
    await serverListCubit.selectServer(server.id);

    final splitState = context.read<SplitTunnelCubit>().state;
    final splitConfig = splitState is SplitTunnelLoaded
        ? splitState.config
        : const SplitTunnelConfig();

    if (!mounted) return;
    _mergeController.reset();
    setState(() {
      _connectedViaRecommendation = true;
      _isMerging = false;
      _manualHiddenAfterMerge = true;
    });

    final vpnBloc = context.read<VpnConnectionBloc>();
    final vpnState = vpnBloc.state;
    final event = buildRecommendedServerConnectionEvent(
      vpnState: vpnState,
      server: server,
      splitConfig: splitConfig,
    );
    if (event != null) {
      vpnBloc.add(event);
    }

    if (mounted && vpnState.isConnected) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.strings.switchingNode,
            style: AppTypography.mono(''),
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Widget _recommendedCard(
    Server server,
    ServerListLoaded state, {
    required VoidCallback onTap,
  }) {
    return _RecommendedServerCard(
      server: server,
      pingTarget: state.pingTarget,
      pingThresholds: state.pingThresholds,
      onTap: onTap,
    );
  }

  Widget _manualCard(Server? selected, AppStrings strings) {
    final state = widget.serverState;
    if (shouldShowVkTurnHomePlaque(
      serverState: state,
      hasVkProfile: TunnelConfigStorage.instance.hasProfile,
      vpnCurrentServerId: widget.vpnCurrentServerId,
      vpnIsConnected: widget.vpnIsConnected,
      vpnIsConnecting: widget.vpnIsConnecting,
    )) {
      return StreamBuilder<VkTurnProxyStatus>(
        stream: VkTurnProxyService.instance.statusStream,
        initialData: VkTurnProxyService.instance.status,
        builder: (context, snapshot) {
          return VkTurnHomePlaque(
            vpnConnected: widget.vpnIsConnected,
            bridgeStatus: snapshot.data,
          );
        },
      );
    }
    return _ServerCard(
      serverName: selected?.name,
      serverAddress: selected != null
          ? '${selected.address}:${selected.port}'
          : null,
      selectLabel: strings.selectNode,
      onTap: widget.onManualSelect,
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final state = widget.serverState;
    final recommended = state.displayRecommendedServer;
    final selected = state.selectedServer;
    final recommendedHeight =
        homePanelHeightForScale(context, _kHomeRecommendedPanelHeight);
    final manualHeight = homePanelHeightForScale(context, kHomePanelHeight);
    final slideDistance = manualHeight + _kHomePlaqueGap;

    final showSingleRecommended = _connectedViaRecommendation &&
        widget.vpnIsConnected &&
        recommended != null &&
        widget.vpnCurrentServerId == recommended.id &&
        !_isMerging;

    final showRecommended = recommended != null &&
        recommended.id != selected?.id &&
        !showSingleRecommended;

    Widget buildPlaqueColumn(List<Widget> children) {
      return Align(
        alignment: Alignment.bottomCenter,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: children,
        ),
      );
    }

    if (showSingleRecommended) {
      return buildPlaqueColumn([
        _recommendedCard(
          recommended,
          state,
          onTap: widget.onManualSelect,
        ),
      ]);
    }

    if (!showRecommended) {
      return buildPlaqueColumn([
        _manualCard(selected, strings),
      ]);
    }

    final recommendedWidget = _recommendedCard(
      recommended,
      state,
      onTap: () => _connectRecommended(recommended),
    );
    final manualWidget = _manualCard(selected, strings);
    final hideStaticRecommended =
        _isMerging || (_manualHiddenAfterMerge && !showSingleRecommended);

    return Align(
      alignment: Alignment.bottomCenter,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.bottomCenter,
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: recommendedHeight,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 150),
                  opacity: hideStaticRecommended ? 0 : 1,
                  child: recommendedWidget,
                ),
              ),
              const SizedBox(height: _kHomePlaqueGap),
              AnimatedSize(
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeInOutCubic,
                alignment: Alignment.topCenter,
                child: SizedBox(
                  height: manualHeight,
                  child: AnimatedBuilder(
                    animation: _mergeAnimation,
                    builder: (context, child) {
                      final t = _mergeAnimation.value;
                      return Opacity(
                        opacity: manualPlaqueOpacity(
                          isMerging: _isMerging,
                          mergeValue: t,
                          manualHiddenAfterMerge: _manualHiddenAfterMerge,
                        ),
                        child: Transform.scale(
                          scale: _isMerging ? 1.0 - t * 0.02 : 1.0,
                          alignment: Alignment.center,
                          child: child,
                        ),
                      );
                    },
                    child: manualWidget,
                  ),
                ),
              ),
            ],
          ),
          if (_isMerging)
            Positioned(
              bottom: manualHeight + _kHomePlaqueGap,
              left: 0,
              right: 0,
              height: recommendedHeight,
              child: AnimatedBuilder(
                animation: _mergeAnimation,
                builder: (context, child) {
                  return Transform.translate(
                    offset: Offset(
                      0,
                      _mergeAnimation.value * slideDistance,
                    ),
                    child: child,
                  );
                },
                child: recommendedWidget,
              ),
            ),
        ],
      ),
    );
  }
}

class _RecommendedServerCard extends StatelessWidget {
  final Server server;
  final PingTarget pingTarget;
  final PingThresholds pingThresholds;
  final VoidCallback onTap;

  const _RecommendedServerCard({
    required this.server,
    required this.pingTarget,
    required this.pingThresholds,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final strings = context.strings;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: _HomePanel(
          panelHeight:
              homePanelHeightForScale(context, _kHomeRecommendedPanelHeight),
          borderColor: AppColors.accent.withValues(alpha: 0.45),
          backgroundColor: _homePanelBackground(context),
          gradient: LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [
              AppColors.accent.withValues(alpha: 0.12),
              AppColors.primary.withValues(alpha: 0.06),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppColors.accent.withValues(alpha: 0.35),
                  ),
                ),
                child: const Icon(
                  Icons.bolt_rounded,
                  color: AppColors.accent,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            strings.recommendedServerLabel,
                            style: AppTypography.label(
                              '',
                              color: AppColors.accent,
                              size: 10,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: colors.textSecondary,
                        ),
                      ],
                    ),
                    Text(
                      server.name,
                      style: AppTypography.heading(
                        '',
                        color: colors.textPrimary,
                        size: 14,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            strings.recommendedServerSubtitle,
                            style: AppTypography.mono(
                              '',
                              color: colors.textSecondary,
                              size: 10,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        BlocSelector<
                            ServerListCubit,
                            ServerListState,
                            ({
                              int? targetPingMs,
                              bool isPinging,
                              bool hasTargetResult,
                            })>(
                          selector: (state) {
                            if (state is! ServerListLoaded) {
                              return (
                                targetPingMs: null,
                                isPinging: false,
                                hasTargetResult: false,
                              );
                            }
                            final hasNode = state.pings.containsKey(server.id);
                            final hasTarget =
                                state.targetSitePings.containsKey(server.id);
                            return (
                              targetPingMs: state.targetSitePings[server.id],
                              isPinging: recommendedTargetPingIsPinging(
                                isPinging: state.isPinging,
                                hasNodeResult: hasNode,
                                hasTargetResult: hasTarget,
                              ),
                              hasTargetResult: hasTarget,
                            );
                          },
                          builder: (context, pingData) {
                            if (!pingData.isPinging &&
                                !pingData.hasTargetResult) {
                              return const SizedBox.shrink();
                            }
                            return Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const SizedBox(width: 8),
                                LatencyBadge(
                                  isPinging: pingData.isPinging,
                                  hasResult: pingData.hasTargetResult,
                                  latencyMs: pingData.targetPingMs,
                                  prefix: pingTarget.shortLabel,
                                  icon: pingTarget.icon,
                                  thresholds: pingThresholds,
                                ),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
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
  final double? panelHeight;

  const _HomePanel({
    required this.borderColor,
    required this.backgroundColor,
    required this.child,
    this.gradient,
    this.panelHeight,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: panelHeight ?? height,
      width: double.infinity,
      child: Container(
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

class _HomeStatusSection extends StatelessWidget {
  final Color Function(VpnConnectionStatus status) statusColorFor;
  final String Function(VpnConnectionStatus status) statusLabelFor;
  final Color textSecondary;

  const _HomeStatusSection({
    required this.statusColorFor,
    required this.statusLabelFor,
    required this.textSecondary,
  });

  @override
  Widget build(BuildContext context) {
    return BlocSelector<
        VpnConnectionBloc,
        VpnConnectionState,
        ({VpnConnectionStatus status, bool isConnected})>(
      selector: (state) => (
        status: state.vpnStatus.status,
        isConnected: state.isConnected,
      ),
      builder: (context, data) {
        return _StatusBannerShell(
          statusColor: statusColorFor(data.status),
          statusLabel: statusLabelFor(data.status),
          textSecondary: textSecondary,
          showUptime: data.isConnected,
        );
      },
    );
  }
}

class _StatusBannerShell extends StatelessWidget {
  final Color statusColor;
  final String statusLabel;
  final Color textSecondary;
  final bool showUptime;

  const _StatusBannerShell({
    required this.statusColor,
    required this.statusLabel,
    required this.textSecondary,
    required this.showUptime,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: _kStatusBannerAnimDuration,
      curve: Curves.easeInOut,
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: 16,
        vertical: showUptime ? 10 : 11,
      ),
      decoration: BoxDecoration(
        color: statusColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: statusColor.withValues(alpha: 0.35)),
      ),
      child: AnimatedSize(
        duration: _kStatusBannerAnimDuration,
        curve: Curves.easeInOut,
        alignment: Alignment.topCenter,
        child: Column(
          mainAxisSize: MainAxisSize.min,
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
            AnimatedCrossFade(
              duration: _kStatusBannerAnimDuration,
              sizeCurve: Curves.easeInOut,
              firstCurve: Curves.easeInOut,
              secondCurve: Curves.easeInOut,
              crossFadeState: showUptime
                  ? CrossFadeState.showSecond
                  : CrossFadeState.showFirst,
              firstChild: const SizedBox(width: double.infinity),
              secondChild: const Padding(
                padding: EdgeInsets.only(top: 6),
                child: SizedBox(
                  height: _kStatusUptimeRowHeight,
                  child: _StatusUptimeLine(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusUptimeLine extends StatelessWidget {
  const _StatusUptimeLine();

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final textSecondary = context.colors.textSecondary;

    return BlocSelector<VpnConnectionBloc, VpnConnectionState, Duration>(
      selector: (state) => state.connectedDuration,
      builder: (context, duration) {
        final label = '${strings.uptime} ${_formatVpnDuration(duration)}';
        return Align(
          alignment: Alignment.center,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: Text(
              label,
              key: ValueKey(label),
              style: AppTypography.mono(
                '',
                color: textSecondary,
                size: 12,
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        );
      },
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
          backgroundColor: _manualPanelBackground(context),
          gradient: LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [
              AppColors.primary.withValues(alpha: 0.08),
              AppColors.accent.withValues(alpha: 0.05),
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
