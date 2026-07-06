import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vless_vpn_app/core/utils/ru_app_filter.dart';
import 'package:vless_vpn_app/data/datasources/installed_apps_datasource.dart';
import 'package:vless_vpn_app/domain/entities/split_tunnel_rule.dart';
import 'package:vless_vpn_app/domain/repositories/server_repository.dart';
import 'package:vless_vpn_app/domain/usecases/get_split_tunnel_config.dart';
import 'package:vless_vpn_app/domain/usecases/set_split_tunnel_config.dart';

part 'split_tunnel_state.dart';

class SplitTunnelCubit extends Cubit<SplitTunnelState> {
  final GetSplitTunnelConfig getSplitTunnelConfig;
  final SetSplitTunnelConfig setSplitTunnelConfig;
  final ServerRepository serverRepository;

  bool _pinEnabled = true;

  SplitTunnelCubit({
    required this.getSplitTunnelConfig,
    required this.setSplitTunnelConfig,
    required this.serverRepository,
  }) : super(SplitTunnelInitial());

  Future<void> load(List<AppRule> deviceApps) async {
    await _mergeAndEmit(deviceApps);
  }

  /// Loads installed apps from [datasource], showing cached data instantly when
  /// available and refreshing in the background.
  Future<void> loadApps(InstalledAppsDatasource datasource) async {
    final cached = datasource.cachedApps;
    if (cached != null && cached.isNotEmpty) {
      await _mergeAndEmit(cached);
    } else {
      emit(SplitTunnelLoading());
    }

    try {
      final apps = await datasource.getInstalledApps();
      await _mergeAndEmit(apps);
    } catch (e) {
      if (state is! SplitTunnelLoaded) {
        emit(SplitTunnelError(e.toString()));
      }
    }
  }

  Future<void> _mergeAndEmit(List<AppRule> deviceApps) async {
    try {
      _pinEnabled = await serverRepository.getPinEnabledApps();
      final saved = await getSplitTunnelConfig();
      final savedMap = {
        for (final rule in saved.rules) rule.packageName: rule,
      };
      final mergedRules = deviceApps.map((app) {
        final savedRule = savedMap[app.packageName];
        return app.copyWith(isEnabled: savedRule?.isEnabled ?? false);
      }).toList();

      final config = saved.copyWith(rules: mergedRules);
      emit(SplitTunnelLoaded(
        config: config,
        filteredRules: _sorted(mergedRules),
      ));
    } catch (e) {
      emit(SplitTunnelError(e.toString()));
    }
  }

  void search(String query) {
    final current = state;
    if (current is! SplitTunnelLoaded) return;
    emit(SplitTunnelLoaded(
      config: current.config,
      filteredRules: _filterAndSort(current.config.rules, query),
      searchQuery: query,
    ));
  }

  Future<void> toggleApp(String packageName) async {
    final current = state;
    if (current is! SplitTunnelLoaded) return;

    final updatedRules = current.config.rules.map((r) {
      if (r.packageName == packageName) {
        return r.copyWith(isEnabled: !r.isEnabled);
      }
      return r;
    }).toList();

    final newConfig = current.config.copyWith(rules: updatedRules);
    await setSplitTunnelConfig(newConfig);

    emit(SplitTunnelLoaded(
      config: newConfig,
      filteredRules: _filterAndSort(updatedRules, current.searchQuery),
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

  /// Live-updates the "pin enabled apps on top" preference and re-sorts.
  void setPinEnabled(bool value) {
    _pinEnabled = value;
    final current = state;
    if (current is! SplitTunnelLoaded) return;
    emit(SplitTunnelLoaded(
      config: current.config,
      filteredRules: _filterAndSort(current.config.rules, current.searchQuery),
      searchQuery: current.searchQuery,
    ));
  }

  /// Switches to Exclude mode and enables every app detected as Russian.
  /// Returns the number of apps that were newly matched.
  Future<int> autoConfigureRussianApps() async {
    final current = state;
    if (current is! SplitTunnelLoaded) return 0;

    var matched = 0;
    final updatedRules = current.config.rules.map((r) {
      final isRu = RuAppFilter.isRussianApp(r.packageName);
      if (isRu) matched++;
      return r.copyWith(isEnabled: isRu ? true : r.isEnabled);
    }).toList();

    final newConfig = current.config.copyWith(
      mode: SplitTunnelMode.excludeApps,
      rules: updatedRules,
    );
    await setSplitTunnelConfig(newConfig);

    emit(SplitTunnelLoaded(
      config: newConfig,
      filteredRules: _filterAndSort(updatedRules, current.searchQuery),
      searchQuery: current.searchQuery,
    ));
    return matched;
  }

  // ── Helpers ───────────────────────────────────────────────────────────

  List<AppRule> _filterAndSort(List<AppRule> rules, String query) {
    final q = query.toLowerCase();
    final filtered = q.isEmpty
        ? rules
        : rules
            .where((r) =>
                r.appName.toLowerCase().contains(q) ||
                r.packageName.toLowerCase().contains(q))
            .toList();
    return _sorted(filtered);
  }

  /// Sorts alphabetically, optionally pinning enabled apps to the top.
  List<AppRule> _sorted(List<AppRule> rules) {
    final sorted = [...rules];
    sorted.sort((a, b) {
      if (_pinEnabled && a.isEnabled != b.isEnabled) {
        return a.isEnabled ? -1 : 1;
      }
      return a.appName.toLowerCase().compareTo(b.appName.toLowerCase());
    });
    return sorted;
  }
}
