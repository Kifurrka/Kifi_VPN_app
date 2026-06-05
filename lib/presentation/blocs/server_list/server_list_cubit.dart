import 'dart:async';
import 'dart:developer' as dev;
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/utils/deep_link_service.dart';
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

  StreamSubscription<String>? _deepLinkSub;

  ServerListCubit({
    required this.getServers,
    required this.addServerFromLink,
    required this.addServersFromSubscription,
    required this.updateSubscription,
    required this.deleteServer,
    required this.serverRepository,
    required this.deepLinkService,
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
      emit(ServerListLoaded(
        servers: current.servers,
        selectedServerId: id,
      ));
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
