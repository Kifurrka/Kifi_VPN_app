import 'dart:async';
import 'dart:developer' as dev;
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/platform/clipboard_utils.dart';
import 'package:vless_vpn_app/core/utils/deep_link_service.dart';
import 'package:vless_vpn_app/core/utils/server_grouper.dart';
import 'package:vless_vpn_app/core/utils/server_pinger.dart';
import 'package:vless_vpn_app/core/utils/subscription_fetcher.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/repositories/server_repository.dart';
import 'package:vless_vpn_app/domain/usecases/add_server_from_link.dart';
import 'package:vless_vpn_app/domain/usecases/add_servers_from_subscription.dart';
import 'package:vless_vpn_app/domain/usecases/delete_server.dart';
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
  final ServerPinger serverPinger;

  StreamSubscription<String>? _deepLinkSub;

  ServerListCubit({
    required this.getServers,
    required this.addServerFromLink,
    required this.addServersFromSubscription,
    required this.updateSubscription,
    required this.deleteServer,
    required this.serverRepository,
    required this.deepLinkService,
    required this.serverPinger,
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
    final text = await readClipboardText();
    if (text == null || text.trim().isEmpty) return -1;
    final trimmed = text.trim();

    if (SubscriptionFetcher.isSubscriptionUrl(trimmed)) {
      return addFromSubscriptionUrl(trimmed);
    }
    if (trimmed.startsWith('vless://')) {
      final server = await addFromLink(trimmed);
      return server != null ? 1 : 0;
    }
    return -1;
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

  /// Pings every server (TCP connect latency) and updates the state as each
  /// result arrives, then sorts the list ascending by latency.
  Future<void> pingAll() async {
    final current = state;
    if (current is! ServerListLoaded || current.servers.isEmpty) return;
    if (current.isPinging) return;

    emit(current.copyWith(isPinging: true, pings: const {}));

    final pings = <String, int?>{};
    await serverPinger.pingAll(
      current.servers,
      onResult: (id, latency) {
        pings[id] = latency;
        final s = state;
        if (s is ServerListLoaded) {
          emit(s.copyWith(pings: Map<String, int?>.from(pings)));
        }
      },
    );

    final s = state;
    if (s is! ServerListLoaded) return;

    // Sort ascending by latency; unreachable / unpinged servers sink to the end.
    final sorted = [...s.servers]..sort((a, b) {
        final pa = pings[a.id];
        final pb = pings[b.id];
        if (pa == null && pb == null) return 0;
        if (pa == null) return 1;
        if (pb == null) return -1;
        return pa.compareTo(pb);
      });

    emit(s.copyWith(servers: sorted, isPinging: false));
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

  /// Checks whether the subscription is older than [AppConstants.subscriptionRefreshIntervalMin]
  /// minutes and, if so, runs a background refresh.
  void _maybeAutoRefresh() async {
    try {
      final url = await serverRepository.getSubscriptionUrl();
      if (url == null) return;

      final lastUpdate = await serverRepository.getSubscriptionLastUpdate();
      final now        = DateTime.now();
      final stale      = lastUpdate == null ||
          now.difference(lastUpdate).inMinutes >=
              AppConstants.subscriptionRefreshIntervalMin;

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
