import 'dart:async';
import 'dart:developer' as dev;
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vless_vpn_app/core/platform/clipboard_utils.dart';
import 'package:vless_vpn_app/core/utils/deep_link_service.dart';
import 'package:vless_vpn_app/core/utils/server_grouper.dart';
import 'package:vless_vpn_app/core/utils/server_latency_tester.dart';
import 'package:vless_vpn_app/core/utils/subscription_fetcher.dart';
import 'package:vless_vpn_app/domain/entities/ping_target.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/repositories/server_repository.dart';
import 'package:vless_vpn_app/domain/usecases/add_server_from_link.dart';
import 'package:vless_vpn_app/domain/usecases/add_servers_from_subscription.dart';
import 'package:vless_vpn_app/domain/usecases/delete_server.dart';
import 'package:vless_vpn_app/domain/usecases/get_connection_settings.dart';
import 'package:vless_vpn_app/domain/usecases/get_dev_settings.dart';
import 'package:vless_vpn_app/domain/usecases/get_servers.dart';
import 'package:vless_vpn_app/domain/usecases/update_subscription.dart';

part 'server_list_state.dart';

class ServerListCubit extends Cubit<ServerListState> {
  static const _tag = 'ServerListCubit';

  final GetServers getServers;
  final AddServerFromLink addServerFromLink;
  final AddServersFromSubscription addServersFromSubscription;
  final UpdateSubscription updateSubscription;
  final DeleteServer deleteServer;
  final ServerRepository serverRepository;
  final DeepLinkService deepLinkService;
  final ServerLatencyTester latencyTester;
  final GetConnectionSettings getConnectionSettings;
  final GetDevSettings getDevSettings;

  StreamSubscription<String>? _deepLinkSub;

  ServerListCubit({
    required this.getServers,
    required this.addServerFromLink,
    required this.addServersFromSubscription,
    required this.updateSubscription,
    required this.deleteServer,
    required this.serverRepository,
    required this.deepLinkService,
    required this.latencyTester,
    required this.getConnectionSettings,
    required this.getDevSettings,
  }) : super(ServerListInitial()) {
    _deepLinkSub = deepLinkService.linkStream.listen(_handleIncomingLink);
  }

  // ── Public ───────────────────────────────────────────────────────────────

  Future<void> loadServers() async {
    emit(ServerListLoading());
    try {
      final servers    = await getServers();
      final selectedId = await serverRepository.getSelectedServerId();
      emit(ServerListLoaded(servers: servers, selectedServerId: selectedId));

      // Trigger auto-refresh in the background if the subscription is stale.
      _maybeAutoRefresh();
    } catch (e) {
      emit(ServerListError(e.toString()));
    }
  }

  /// Adds a single server from a vless:// link.
  Future<Server?> addFromLink(String link) async {
    try {
      final server = await addServerFromLink(link);
      await loadServers();
      return server;
    } catch (e) {
      emit(ServerListError(e.toString()));
      await loadServers();
      return null;
    }
  }

  /// Fetches a subscription URL, saves it for future auto-refresh,
  /// and adds all returned servers.  Returns the count of added servers.
  Future<int> addFromSubscriptionUrl(String url) async {
    try {
      await serverRepository.saveSubscriptionUrl(url);
      final servers = await addServersFromSubscription(url);
      await serverRepository.saveSubscriptionLastUpdate(DateTime.now());
      await loadServers();
      return servers.length;
    } catch (e) {
      emit(ServerListError(e.toString()));
      await loadServers();
      return 0;
    }
  }

  /// Manually triggers a subscription refresh and returns the number of
  /// servers whose configuration changed.
  Future<int> refreshSubscription() async {
    _log('refreshSubscription: manual trigger');
    try {
      final changed = await updateSubscription();
      if (changed.isNotEmpty) {
        _log('refreshSubscription: ${changed.length} server(s) updated');
        await loadServers();
      }
      return changed.length;
    } catch (e) {
      _log('refreshSubscription error: $e');
      return 0;
    }
  }

  Future<void> removeServer(String id) async {
    try {
      await deleteServer(id);
      await loadServers();
    } catch (e) {
      emit(ServerListError(e.toString()));
    }
  }

  /// Fully removes a subscription: deletes every server in the group and, if it
  /// is the saved subscription group, clears the stored subscription URL so it
  /// no longer auto-refreshes.
  Future<void> deleteSubscriptionGroup(String groupId) async {
    final current = state;
    if (current is! ServerListLoaded) return;
    try {
      final toDelete = current.servers
          .where((s) => (s.sourceGroup.isEmpty ? 'direct' : s.sourceGroup) == groupId)
          .map((s) => s.id)
          .toList();
      for (final id in toDelete) {
        await deleteServer(id);
      }

      // Clear the saved subscription URL when removing its group.
      final url = await serverRepository.getSubscriptionUrl();
      if (url != null && ServerGrouper.subscriptionGroupKey(url) == groupId) {
        await serverRepository.saveSubscriptionUrl(null);
        await serverRepository.clearSubscriptionLastUpdate();
      }

      await loadServers();
    } catch (e) {
      emit(ServerListError(e.toString()));
    }
  }

  /// Smart clipboard import: tries to import a vless:// link or subscription URL
  /// straight from the clipboard with no intermediate dialog.
  ///
  /// Returns:
  ///   > 0  number of nodes imported
  ///     0  a link was recognized but import failed
  ///    -1  clipboard empty / not a recognizable link (caller should open the
  ///        manual entry sheet)
  Future<int> tryImportFromClipboard() async {
    final clip = await readImportableFromClipboard();
    if (!clip.isValid) return -1;

    if (clip.subscription != null) {
      return addFromSubscriptionUrl(clip.subscription!);
    }
    final server = await addFromLink(clip.link!);
    return server != null ? 1 : 0;
  }

  Future<void> restoreServer(Server server) async {
    try {
      await serverRepository.addServer(server);
      await loadServers();
    } catch (e) {
      emit(ServerListError(e.toString()));
    }
  }

  Future<void> selectServer(String id) async {
    await serverRepository.setSelectedServerId(id);
    final current = state;
    if (current is ServerListLoaded) {
      emit(current.copyWith(selectedServerId: id));
    }
  }

  void toggleGroupExpanded(String groupId) {
    final current = state;
    if (current is! ServerListLoaded) return;
    final collapsed = Set<String>.from(current.collapsedGroupIds);
    if (collapsed.contains(groupId)) {
      collapsed.remove(groupId);
    } else {
      collapsed.add(groupId);
    }
    emit(current.copyWith(collapsedGroupIds: collapsed));
  }

  void setPingTarget(PingTarget target) {
    final current = state;
    if (current is! ServerListLoaded) return;
    emit(current.copyWith(pingTarget: target, targetSitePings: const {}));
  }

  /// Pings every server (TCP + batch urltest) and updates state incrementally.
  /// Returns true when target urltest was skipped because VPN is active.
  Future<bool> pingAll() async {
    final current = state;
    if (current is! ServerListLoaded || current.servers.isEmpty) return false;
    if (current.isPinging) return false;

    final connectionSettings = await getConnectionSettings();
    final devSettings = await getDevSettings();
    final pingTarget = current.pingTarget;

    emit(
      current.copyWith(
        isPinging: true,
        pings: const {},
        targetSitePings: const {},
      ),
    );

    final nodePings = <String, int?>{};
    final targetPings = <String, int?>{};

    try {
      final result = await latencyTester.pingAll(
        current.servers,
        pingTarget,
        connectionSettings: connectionSettings,
        devSettings: devSettings,
        onNodeResult: (id, latency) {
          nodePings[id] = latency;
          final s = state;
          if (s is ServerListLoaded) {
            emit(s.copyWith(pings: Map<String, int?>.from(nodePings)));
          }
        },
        onTargetResult: (id, latency) {
          targetPings[id] = latency;
          final s = state;
          if (s is ServerListLoaded) {
            emit(
              s.copyWith(
                targetSitePings: Map<String, int?>.from(targetPings),
              ),
            );
          }
        },
      );

      final s = state;
      if (s is! ServerListLoaded) return result.targetSkippedDueToVpn;

      final sorted = [...s.servers]..sort((a, b) {
          final pa = result.nodePings[a.id];
          final pb = result.nodePings[b.id];
          if (pa == null && pb == null) return 0;
          if (pa == null) return 1;
          if (pb == null) return -1;
          return pa.compareTo(pb);
        });

      emit(
        s.copyWith(
          servers: sorted,
          pings: result.nodePings,
          targetSitePings: result.targetPings,
          isPinging: false,
        ),
      );

      return result.targetSkippedDueToVpn;
    } catch (e, st) {
      _log('pingAll failed: $e\n$st');
      final s = state;
      if (s is ServerListLoaded) {
        emit(
          s.copyWith(
            pings: Map<String, int?>.from(nodePings),
            targetSitePings: Map<String, int?>.from(targetPings),
            isPinging: false,
          ),
        );
      }
      return false;
    }
  }

  @override
  Future<void> close() {
    _deepLinkSub?.cancel();
    return super.close();
  }

  // ── Internals ─────────────────────────────────────────────────────────

  /// Routes an incoming link from [DeepLinkService] to the right handler.
  void _handleIncomingLink(String link) {
    if (SubscriptionFetcher.isSubscriptionUrl(link)) {
      addFromSubscriptionUrl(link);
    } else {
      addFromLink(link);
    }
  }

  /// Checks whether the subscription is older than the configured refresh
  /// interval and, if so, runs a background refresh.
  void _maybeAutoRefresh() async {
    try {
      final url = await serverRepository.getSubscriptionUrl();
      if (url == null) return;

      final intervalMin =
          await serverRepository.getSubscriptionRefreshIntervalMin();
      if (intervalMin <= 0) {
        _log('_maybeAutoRefresh: auto-refresh disabled');
        return;
      }

      final lastUpdate = await serverRepository.getSubscriptionLastUpdate();
      final now        = DateTime.now();
      final stale      = lastUpdate == null ||
          now.difference(lastUpdate).inMinutes >= intervalMin;

      if (!stale) {
        _log('_maybeAutoRefresh: subscription is fresh (last update: $lastUpdate)');
        return;
      }

      _log('_maybeAutoRefresh: subscription is stale — refreshing…');
      final changed = await updateSubscription();
      if (changed.isNotEmpty) {
        _log('_maybeAutoRefresh: ${changed.length} server(s) updated');
        await loadServers();
      } else {
        _log('_maybeAutoRefresh: no changes detected');
      }
    } catch (e) {
      // Auto-refresh errors are non-fatal — log and continue.
      _log('_maybeAutoRefresh error (ignored): $e');
    }
  }

  static void _log(String msg) => dev.log(msg, name: _tag, level: 800);
}
