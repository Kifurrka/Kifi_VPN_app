part of 'split_tunnel_cubit.dart';

abstract class SplitTunnelState extends Equatable {
  const SplitTunnelState();

  @override
  List<Object?> get props => [];
}

class SplitTunnelInitial extends SplitTunnelState {}

class SplitTunnelLoading extends SplitTunnelState {}

class SplitTunnelLoaded extends SplitTunnelState {
  final SplitTunnelConfig config;
  final List<AppRule> filteredRules;
  final String searchQuery;

  const SplitTunnelLoaded({
    required this.config,
    required this.filteredRules,
    this.searchQuery = '',
  });

  @override
  List<Object?> get props => [config, filteredRules, searchQuery];
}

class SplitTunnelError extends SplitTunnelState {
  final String message;
  const SplitTunnelError(this.message);

  @override
  List<Object?> get props => [message];
}
