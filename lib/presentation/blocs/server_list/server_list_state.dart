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

  const ServerListLoaded({
    required this.servers,
    this.selectedServerId,
    this.pings = const {},
    this.isPinging = false,
  });

  Server? get selectedServer =>
      servers.where((s) => s.id == selectedServerId).firstOrNull;

  ServerListLoaded copyWith({
    List<Server>? servers,
    String? selectedServerId,
    Map<String, int?>? pings,
    bool? isPinging,
  }) {
    return ServerListLoaded(
      servers: servers ?? this.servers,
      selectedServerId: selectedServerId ?? this.selectedServerId,
      pings: pings ?? this.pings,
      isPinging: isPinging ?? this.isPinging,
    );
  }

  @override
  List<Object?> get props => [servers, selectedServerId, pings, isPinging];
}

class ServerListError extends ServerListState {
  final String message;
  const ServerListError(this.message);

  @override
  List<Object?> get props => [message];
}
