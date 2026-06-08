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

  /// Group ids (sourceGroup keys) that are collapsed in the Nodes list.
  final Set<String> collapsedGroupIds;

  /// Urltest latency (ms) per server id toward [pingTarget].
  final Map<String, int?> targetSitePings;

  /// Active urltest target (Telegram / Google).
  final PingTarget pingTarget;

  /// User-defined order of subscription group ids (hosts).
  final List<String> subscriptionGroupOrder;

  final PingThresholds pingThresholds;

  const ServerListLoaded({
    required this.servers,
    this.selectedServerId,
    this.pings = const {},
    this.isPinging = false,
    this.collapsedGroupIds = const {},
    this.targetSitePings = const {},
    this.pingTarget = PingTarget.defaultTarget,
    this.subscriptionGroupOrder = const [],
    this.pingThresholds = PingThresholds.defaults,
  });

  Server? get selectedServer =>
      servers.where((s) => s.id == selectedServerId).firstOrNull;

  ServerListLoaded copyWith({
    List<Server>? servers,
    String? selectedServerId,
    Map<String, int?>? pings,
    bool? isPinging,
    Set<String>? collapsedGroupIds,
    Map<String, int?>? targetSitePings,
    PingTarget? pingTarget,
    List<String>? subscriptionGroupOrder,
    PingThresholds? pingThresholds,
  }) {
    return ServerListLoaded(
      servers: servers ?? this.servers,
      selectedServerId: selectedServerId ?? this.selectedServerId,
      pings: pings ?? this.pings,
      isPinging: isPinging ?? this.isPinging,
      collapsedGroupIds: collapsedGroupIds ?? this.collapsedGroupIds,
      targetSitePings: targetSitePings ?? this.targetSitePings,
      pingTarget: pingTarget ?? this.pingTarget,
      subscriptionGroupOrder:
          subscriptionGroupOrder ?? this.subscriptionGroupOrder,
      pingThresholds: pingThresholds ?? this.pingThresholds,
    );
  }

  @override
  List<Object?> get props => [
        servers,
        selectedServerId,
        pings,
        isPinging,
        collapsedGroupIds,
        targetSitePings,
        pingTarget,
        subscriptionGroupOrder,
        pingThresholds,
      ];
}

class ServerListError extends ServerListState {
  final String message;
  const ServerListError(this.message);

  @override
  List<Object?> get props => [message];
}
