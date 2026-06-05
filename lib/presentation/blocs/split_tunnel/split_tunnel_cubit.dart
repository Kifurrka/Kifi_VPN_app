import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vless_vpn_app/domain/entities/split_tunnel_rule.dart';
import 'package:vless_vpn_app/domain/usecases/get_split_tunnel_config.dart';
import 'package:vless_vpn_app/domain/usecases/set_split_tunnel_config.dart';

part 'split_tunnel_state.dart';

class SplitTunnelCubit extends Cubit<SplitTunnelState> {
  final GetSplitTunnelConfig getSplitTunnelConfig;
  final SetSplitTunnelConfig setSplitTunnelConfig;

  SplitTunnelCubit({
    required this.getSplitTunnelConfig,
    required this.setSplitTunnelConfig,
  }) : super(SplitTunnelInitial());

  Future<void> load(List<AppRule> deviceApps) async {
    emit(SplitTunnelLoading());
    try {
      final saved = await getSplitTunnelConfig();
      // Merge device apps with saved enabled state
      final mergedRules = deviceApps.map((app) {
        final savedRule = saved.rules.where((r) => r.packageName == app.packageName).firstOrNull;
        return app.copyWith(isEnabled: savedRule?.isEnabled ?? false);
      }).toList();

      final config = saved.copyWith(rules: mergedRules);
      emit(SplitTunnelLoaded(config: config, filteredRules: mergedRules));
    } catch (e) {
      emit(SplitTunnelError(e.toString()));
    }
  }

  void search(String query) {
    final current = state;
    if (current is! SplitTunnelLoaded) return;
    final q = query.toLowerCase();
    final filtered = q.isEmpty
        ? current.config.rules
        : current.config.rules
            .where((r) =>
                r.appName.toLowerCase().contains(q) ||
                r.packageName.toLowerCase().contains(q))
            .toList();
    emit(SplitTunnelLoaded(
      config: current.config,
      filteredRules: filtered,
      searchQuery: query,
    ));
  }

  Future<void> toggleApp(String packageName) async {
    final current = state;
    if (current is! SplitTunnelLoaded) return;

    final updatedRules = current.config.rules.map((r) {
      if (r.packageName == packageName) return r.copyWith(isEnabled: !r.isEnabled);
      return r;
    }).toList();

    final newConfig = current.config.copyWith(rules: updatedRules);
    await setSplitTunnelConfig(newConfig);

    final q = current.searchQuery.toLowerCase();
    final filtered = q.isEmpty
        ? updatedRules
        : updatedRules
            .where((r) =>
                r.appName.toLowerCase().contains(q) ||
                r.packageName.toLowerCase().contains(q))
            .toList();

    emit(SplitTunnelLoaded(
      config: newConfig,
      filteredRules: filtered,
      searchQuery: current.searchQuery,
    ));
  }

  Future<void> setMode(SplitTunnelMode mode) async {
    final current = state;
    if (current is! SplitTunnelLoaded) return;
    final newConfig = current.config.copyWith(mode: mode);
    await setSplitTunnelConfig(newConfig);
    emit(SplitTunnelLoaded(
      config: newConfig,
      filteredRules: current.filteredRules,
      searchQuery: current.searchQuery,
    ));
  }
}
