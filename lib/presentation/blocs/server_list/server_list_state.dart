part of 'server_list_cubit.dart';

abstract class ServerListState extends Equatable {
  const ServerListState();

  @override
  List<Object?> get props => [];
}

class ServerListInitial extends ServerListState {}

class ServerListLoading extends ServerListState {}

class ServerListLoaded extends ServerListState {
  final List<Server> servers;
  final String? selectedServerId;

  /// Latency (ms) per server id. Missing key = not pinged; null value = timeout.
  final Map<String, int?> pings;

  /// True while a "Ping All" operation is in progress.
  final bool isPinging;

  /// Subscription group id when [pingAll] runs for one group only.
  final String? pingingSourceGroupId;

  /// True while reconnecting VPN after a ping that disconnected the tunnel.
  final bool isRestoringVpn;

  /// Group ids (sourceGroup keys) that are collapsed in the Nodes list.
  final Set<String> collapsedGroupIds;

  /// Urltest latency (ms) per server id toward [pingTarget].
  final Map<String, int?> targetSitePings;

  /// Active urltest target (Telegram / Google).
  final PingTarget pingTarget;

  /// User-defined order of subscription group ids (hosts).
  final List<String> subscriptionGroupOrder;

  final PingThresholds pingThresholds;

  final ServerSortMode serverSortMode;

  /// Last server recommended by target-ping sort; kept when fresh best is unknown.
  final String? lastRecommendedServerId;

  /// When true, long-press on server tiles opens the config inspector.
  final bool configEditingEnabled;

  /// VK TURN section visibility on Nodes (dev toggle).
  final bool vkTurnProxySectionVisible;

  /// VK TURN full panel unlocked via bot deep link.
  final bool vkTurnProxyUnlocked;

  /// Subscription group ids whose VLESS-XHTTP nodes are hidden.
  final List<String> xhttpHiddenGroupIds;

  /// Subscription group ids owned by the linked account ("our" subscriptions);
  /// these cannot be deleted by the user.
  final List<String> accountOwnedGroupIds;

  /// When false, node (TCP) ping is disabled — node badge shows as not measured.
  final bool pingNodeEnabled;

  const ServerListLoaded({
    required this.servers,
    this.selectedServerId,
    this.pings = const {},
    this.isPinging = false,
    this.pingingSourceGroupId,
    this.isRestoringVpn = false,
    this.collapsedGroupIds = const {},
    this.targetSitePings = const {},
    this.pingTarget = PingTarget.defaultTarget,
    this.subscriptionGroupOrder = const [],
    this.pingThresholds = PingThresholds.defaults,
    this.serverSortMode = ServerSortMode.subscriptionOrder,
    this.lastRecommendedServerId,
    this.configEditingEnabled = false,
    this.vkTurnProxySectionVisible = true,
    this.xhttpHiddenGroupIds = const [],
    this.accountOwnedGroupIds = const [],
    this.vkTurnProxyUnlocked = false,
    this.pingNodeEnabled = false,
  });

  Server? get selectedServer =>
      servers.where((s) => s.id == selectedServerId).firstOrNull;

  Server? get bestTargetPingServer => ServerSorter.bestTargetPingServer(
        servers,
        targetSitePings,
      );

  Server? get displayRecommendedServer {
    final best = bestTargetPingServer;
    if (best != null) return best;
    final id = lastRecommendedServerId;
    if (id == null) return null;
    return servers.where((s) => s.id == id).firstOrNull;
  }

  ServerListLoaded copyWith({
    List<Server>? servers,
    String? selectedServerId,
    Map<String, int?>? pings,
    bool? isPinging,
    String? pingingSourceGroupId,
    bool clearPingingSourceGroupId = false,
    bool? isRestoringVpn,
    Set<String>? collapsedGroupIds,
    Map<String, int?>? targetSitePings,
    PingTarget? pingTarget,
    List<String>? subscriptionGroupOrder,
    PingThresholds? pingThresholds,
    ServerSortMode? serverSortMode,
    String? lastRecommendedServerId,
    bool? configEditingEnabled,
    bool? vkTurnProxySectionVisible,
    List<String>? xhttpHiddenGroupIds,
    List<String>? accountOwnedGroupIds,
    bool? vkTurnProxyUnlocked,
    bool? pingNodeEnabled,
  }) {
    return ServerListLoaded(
      servers: servers ?? this.servers,
      selectedServerId: selectedServerId ?? this.selectedServerId,
      pings: pings ?? this.pings,
      isPinging: isPinging ?? this.isPinging,
      pingingSourceGroupId: clearPingingSourceGroupId
          ? null
          : (pingingSourceGroupId ?? this.pingingSourceGroupId),
      isRestoringVpn: isRestoringVpn ?? this.isRestoringVpn,
      collapsedGroupIds: collapsedGroupIds ?? this.collapsedGroupIds,
      targetSitePings: targetSitePings ?? this.targetSitePings,
      pingTarget: pingTarget ?? this.pingTarget,
      subscriptionGroupOrder:
          subscriptionGroupOrder ?? this.subscriptionGroupOrder,
      pingThresholds: pingThresholds ?? this.pingThresholds,
      serverSortMode: serverSortMode ?? this.serverSortMode,
      lastRecommendedServerId:
          lastRecommendedServerId ?? this.lastRecommendedServerId,
      configEditingEnabled:
          configEditingEnabled ?? this.configEditingEnabled,
      vkTurnProxySectionVisible:
          vkTurnProxySectionVisible ?? this.vkTurnProxySectionVisible,
      xhttpHiddenGroupIds: xhttpHiddenGroupIds ?? this.xhttpHiddenGroupIds,
      accountOwnedGroupIds:
          accountOwnedGroupIds ?? this.accountOwnedGroupIds,
      vkTurnProxyUnlocked:
          vkTurnProxyUnlocked ?? this.vkTurnProxyUnlocked,
      pingNodeEnabled: pingNodeEnabled ?? this.pingNodeEnabled,
    );
  }

  @override
  List<Object?> get props => [
        servers,
        selectedServerId,
        pings,
        isPinging,
        pingingSourceGroupId,
        isRestoringVpn,
        collapsedGroupIds,
        targetSitePings,
        pingTarget,
        subscriptionGroupOrder,
        pingThresholds,
        serverSortMode,
        lastRecommendedServerId,
        configEditingEnabled,
        vkTurnProxySectionVisible,
        xhttpHiddenGroupIds,
        accountOwnedGroupIds,
        vkTurnProxyUnlocked,
        pingNodeEnabled,
      ];
}

class ServerListError extends ServerListState {
  final String message;
  const ServerListError(this.message);

  @override
  List<Object?> get props => [message];
}
