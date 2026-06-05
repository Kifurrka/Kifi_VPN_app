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

  const ServerListLoaded({
    required this.servers,
    this.selectedServerId,
  });

  Server? get selectedServer =>
      servers.where((s) => s.id == selectedServerId).firstOrNull;

  @override
  List<Object?> get props => [servers, selectedServerId];
}

class ServerListError extends ServerListState {
  final String message;
  const ServerListError(this.message);

  @override
  List<Object?> get props => [message];
}
