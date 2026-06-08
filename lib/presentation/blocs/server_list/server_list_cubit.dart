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
import 'package:vless_vpn_app/domain/entities/ping_thresholds.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/entities/split_tunnel_rule.dart';
import 'package:vless_vpn_app/domain/entities/vpn_status.dart';
import 'package:vless_vpn_app/domain/repositories/ephemeral_proxy_repository.dart';
import 'package:vless_vpn_app/domain/repositories/server_repository.dart';
import 'package:vless_vpn_app/domain/usecases/add_server_from_link.dart';
import 'package:vless_vpn_app/domain/usecases/add_servers_from_subscription.dart';
import 'package:vless_vpn_app/domain/usecases/connect_vpn.dart';
import 'package:vless_vpn_app/domain/usecases/delete_server.dart';
import 'package:vless_vpn_app/domain/usecases/disconnect_vpn.dart';
import 'package:vless_vpn_app/domain/usecases/get_dev_settings.dart';
import 'package:vless_vpn_app/domain/usecases/get_servers.dart';
import 'package:vless_vpn_app/domain/usecases/get_split_tunnel_config.dart';
import 'package:vless_vpn_app/domain/usecases/get_vpn_status.dart';
import 'package:vless_vpn_app/domain/usecases/set_dev_settings.dart';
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
  final GetDevSettings getDevSettings;
  final SetDevSettings setDevSettings;
  final DisconnectVpn disconnectVpn;
  final ConnectVpn connectVpn;
  final GetVpnStatus getVpnStatus;
  final GetSplitTunnelConfig getSplitTunnelConfig;
  final EphemeralProxyRepository ephemeralProxy;

  StreamSubscription<String>? _deepLinkSub;
  int _pingGeneration = 0;
  bool _startupPingTriggered = false;

  ServerListCubit({
    required this.getServers,
    required this.addServerFromLink,
    required this.addServersFromSubscription,
    required this.updateSubscription,
    required this.deleteServer,
    required this.serverRepository,
    required this.deepLinkService,
    required this.latencyTester,
    required this.getDevSettings,
    required this.setDevSettings,
    required this.disconnectVpn,
    required this.connectVpn,
    required this.getVpnStatus,
    required this.getSplitTunnelConfig,
    required this.ephemeralProxy,
  }) : super(ServerListInitial()) {
    _deepLinkSub = deepLinkService.linkStream.listen(_handleIncomingLink);
  }

  // ── Public ───────────────────────────────────────────────────────────────

  Future<void> loadServers() async {
    emit(ServerListLoading());
    try {
      final servers = await getServers();
      final selectedId = await serverRepository.getSelectedServerId();
      final devSettings = await getDevSettings();
      final groupOrder = await serverRepository.getSubscriptionGroupOrder();
      emit(
        ServerListLoaded(
          servers: servers,
          selectedServerId: selectedId,
          pingTarget: devSettings.pingTarget,
          subscriptionGroupOrder: groupOrder,
          pingThresholds: devSettings.pingThresholds,
        ),
      );

      _maybeAutoRefresh();

      if (!_startupPingTriggered &&
          devSettings.autoPingOnStartup &&
          servers.isNotEmpty) {
        _startupPingTriggered = true;
        unawaited(pingAll());
      }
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
      final groupKey = ServerGrouper.subscriptionGroupKey(url);
      await _ensureGroupInOrder(groupKey);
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

      final order = await serverRepository.getSubscriptionGroupOrder();
      if (order.contains(groupId)) {
        await serverRepository.saveSubscriptionGroupOrder(
          order.where((id) => id != groupId).toList(),
        );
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

  /// Moves a subscription group to the top of the Nodes list.
  Future<void> moveSubscriptionGroupToTop(String groupId) async {
    if (groupId == 'direct') return;

    final current = state;
    if (current is! ServerListLoaded) return;

    final order = List<String>.from(current.subscriptionGroupOrder);
    order.remove(groupId);
    order.insert(0, groupId);

    await serverRepository.saveSubscriptionGroupOrder(order);
    emit(current.copyWith(subscriptionGroupOrder: order));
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

  Future<void> setPingTarget(PingTarget target) async {
    final current = state;
    if (current is! ServerListLoaded) return;
    emit(current.copyWith(pingTarget: target, targetSitePings: const {}));

    final devSettings = await getDevSettings();
    await setDevSettings(devSettings.copyWith(pingTarget: target));
  }

  Future<void> setPingThresholds(PingThresholds thresholds) async {
    final normalized = thresholds.normalized();
    final current = state;
    if (current is ServerListLoaded) {
      emit(current.copyWith(pingThresholds: normalized));
    }

    final devSettings = await getDevSettings();
    await setDevSettings(devSettings.copyWith(pingThresholds: normalized));
  }

  /// Stops an in-flight ping (ephemeral core + UI spinner).
  void cancelPing() {
    _pingGeneration++;
    unawaited(ephemeralProxy.stop());
    final current = state;
    if (current is ServerListLoaded && current.isPinging) {
      emit(current.copyWith(isPinging: false));
    }
  }

  /// Pings every server (TCP + batch urltest) and updates state incrementally.
  Future<void> pingAll() async {
    final current = state;
    if (current is! ServerListLoaded || current.servers.isEmpty) return;
    if (current.isPinging) return;

    final devSettings = await getDevSettings();
    final pingTarget = current.pingTarget;
    final pingGen = ++_pingGeneration;

    Server? restoreServer;
    SplitTunnelConfig? restoreSplit;
    var shouldRestoreVpn = false;

    final vpnStatus = await getVpnStatus();
    if (vpnStatus.isConnected || vpnStatus.isConnecting) {
      restoreServer = current.selectedServer;
      if (restoreServer != null) {
        shouldRestoreVpn = true;
        restoreSplit = await getSplitTunnelConfig();
        await disconnectVpn();
        await _waitForVpnStatus(VpnConnectionStatus.disconnected);
      }
    }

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
        devSettings: devSettings,
        isCancelled: () => pingGen != _pingGeneration,
        onNodeResult: (id, latency) {
          if (pingGen != _pingGeneration) return;
          nodePings[id] = latency;
          final s = state;
          if (s is ServerListLoaded) {
            emit(s.copyWith(pings: Map<String, int?>.from(nodePings)));
          }
        },
        onTargetResult: (id, latency) {
          if (pingGen != _pingGeneration) return;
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

      if (pingGen != _pingGeneration) return;

      final s = state;
      if (s is! ServerListLoaded) return;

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
    } catch (e, st) {
      _log('pingAll failed: $e\n$st');
      final s = state;
      if (s is ServerListLoaded && pingGen == _pingGeneration) {
        emit(
          s.copyWith(
            pings: Map<String, int?>.from(nodePings),
            targetSitePings: Map<String, int?>.from(targetPings),
            isPinging: false,
          ),
        );
      }
    } finally {
      if (shouldRestoreVpn &&
          restoreServer != null &&
          restoreSplit != null &&
          pingGen == _pingGeneration) {
        try {
          await connectVpn(restoreServer, restoreSplit);
          await _waitForVpnStatus(VpnConnectionStatus.connected);
        } catch (e, st) {
          _log('pingAll VPN restore failed: $e\n$st');
        }
      }
    }
  }

  Future<void> _waitForVpnStatus(
    VpnConnectionStatus target, {
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      final status = await getVpnStatus();
      if (status.status == target) return;
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    throw TimeoutException('VPN did not reach $target within ${timeout.inSeconds}s');
  }

  @override
  Future<void> close() {
    _deepLinkSub?.cancel();
    return super.close();
  }

  // ── Internals ─────────────────────────────────────────────────────────

  Future<void> _ensureGroupInOrder(String groupId) async {
    if (groupId == 'direct') return;
    final order = await serverRepository.getSubscriptionGroupOrder();
    if (order.contains(groupId)) return;
    await serverRepository.saveSubscriptionGroupOrder([...order, groupId]);
  }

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
