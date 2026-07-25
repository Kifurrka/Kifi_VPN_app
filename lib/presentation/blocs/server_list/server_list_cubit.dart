import 'dart:async';
import 'dart:convert';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/platform/clipboard_utils.dart';
import 'package:vless_vpn_app/core/utils/deep_link_service.dart';
import 'package:vless_vpn_app/core/utils/ping_delay_normalizer.dart';
import 'package:vless_vpn_app/core/utils/server_sorter.dart';
import 'package:vless_vpn_app/core/utils/server_grouper.dart';
import 'package:vless_vpn_app/core/utils/server_latency_tester.dart';
import 'package:vless_vpn_app/core/utils/subscription_fetcher.dart';
import 'package:vless_vpn_app/core/di/injection.dart';
import 'package:vless_vpn_app/core/errors/exceptions.dart';
import 'package:vless_vpn_app/core/utils/app_log.dart';
import 'package:vless_vpn_app/core/utils/vk_turn_link_parser.dart';
import 'package:vless_vpn_app/core/utils/vk_turn_proxy_subscription_importer.dart';
import 'package:vless_vpn_app/domain/entities/account.dart';
import 'package:vless_vpn_app/domain/entities/dev_settings.dart';
import 'package:vless_vpn_app/domain/entities/ping_target.dart';
import 'package:vless_vpn_app/domain/entities/server_sort_mode.dart';
import 'package:vless_vpn_app/domain/entities/ping_thresholds.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/entities/subscription_import_result.dart';
import 'package:vless_vpn_app/domain/entities/split_tunnel_rule.dart';
import 'package:vless_vpn_app/domain/repositories/ephemeral_proxy_repository.dart';
import 'package:vless_vpn_app/domain/repositories/server_repository.dart';
import 'package:vless_vpn_app/domain/usecases/add_server_from_link.dart';
import 'package:vless_vpn_app/domain/usecases/add_servers_from_subscription.dart';
import 'package:vless_vpn_app/core/services/vk_turn_proxy_access_service.dart';
import 'package:vless_vpn_app/core/services/vpn_command_gateway.dart';
import 'package:vless_vpn_app/domain/usecases/delete_server.dart';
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
  final VpnCommandGateway vpnCommandGateway;
  final GetVpnStatus getVpnStatus;
  final GetSplitTunnelConfig getSplitTunnelConfig;
  final EphemeralProxyRepository ephemeralProxy;

  StreamSubscription<String>? _deepLinkSub;
  StreamSubscription<void>? _vkTurnAccessSub;
  int _pingGeneration = 0;
  bool _isPinging = false;
  bool _isRestoringVpn = false;
  bool _vpnRestoreCancelled = false;

  bool get _pingSessionBusy => _isPinging || _isRestoringVpn;
  Timer? _pingEmitTimer;
  Map<String, int?>? _pendingNodePings;
  Map<String, int?>? _pendingTargetPings;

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
    required this.vpnCommandGateway,
    required this.getVpnStatus,
    required this.getSplitTunnelConfig,
    required this.ephemeralProxy,
  }) : super(ServerListInitial()) {
    _deepLinkSub = deepLinkService.linkStream.listen(_handleIncomingLink);
    _vkTurnAccessSub =
        deepLinkService.vkTurnAccessChanged.listen((_) {
      unawaited(syncVkTurnProxySettings());
    });
  }

  // ── Public ───────────────────────────────────────────────────────────────

  Future<void> loadServers() async {
    final prior = state;
    final preservePing = _pingSessionBusy;
    Map<String, int?> preservedPings = const {};
    Map<String, int?> preservedTargetPings = const {};
    Set<String> preservedCollapsed = const {};
    PingTarget? preservedPingTarget;
    PingThresholds? preservedThresholds;
    String? preservedLastRecommended;
    String? preservedPingingSourceGroupId;

    if (prior is ServerListLoaded) {
      preservedCollapsed = prior.collapsedGroupIds;
      preservedPings = prior.pings;
      preservedTargetPings = prior.targetSitePings;
      preservedPingTarget = prior.pingTarget;
      preservedThresholds = prior.pingThresholds;
      preservedLastRecommended = prior.lastRecommendedServerId;
      if (preservePing) {
        preservedPingingSourceGroupId = prior.pingingSourceGroupId;
      }
    }

    final softReload = prior is ServerListLoaded && !preservePing;
    if (!preservePing && !softReload) {
      emit(ServerListLoading());
    }

    try {
      final servers = await getServers();
      final selectedId = await serverRepository.getSelectedServerId();
      final devSettings = await getDevSettings();
      final groupOrder = await serverRepository.getSubscriptionGroupOrder();
      final accountOwnedGroupIds =
          await serverRepository.getAccountOwnedGroupIds();
      final pingCache = await serverRepository.getPingCache();
      final lastRecommendedId = preservedLastRecommended ??
          await serverRepository.getLastRecommendedServerId();
      final now = DateTime.now();

      Map<String, int?> initialPings = const {};
      Map<String, int?> initialTargetPings = const {};
      final effectivePingTarget =
          preservedPingTarget ?? devSettings.pingTarget;

      if (pingCache != null && pingCache.pingTarget == effectivePingTarget) {
        initialPings = sanitizePingMap(pingCache.nodePings);
        initialTargetPings = sanitizePingMap(pingCache.targetPings);
      }

      if (preservedPings.isNotEmpty || preservedTargetPings.isNotEmpty) {
        initialPings = {...initialPings, ...preservedPings};
        initialTargetPings = {...initialTargetPings, ...preservedTargetPings};
      }

      final sortedServers = ServerSorter.sortWithinGroups(
        servers,
        devSettings.serverSortMode,
        nodePings: initialPings,
        targetPings: initialTargetPings,
      );

      emit(
        ServerListLoaded(
          servers: sortedServers,
          selectedServerId: selectedId,
          pingTarget: preservedPingTarget ?? devSettings.pingTarget,
          subscriptionGroupOrder: groupOrder,
          pingThresholds: preservedThresholds ?? devSettings.pingThresholds,
          serverSortMode: devSettings.serverSortMode,
          isPinging: _isPinging,
          isRestoringVpn: _isRestoringVpn,
          pingingSourceGroupId: preservedPingingSourceGroupId,
          pings: initialPings,
          targetSitePings: initialTargetPings,
          collapsedGroupIds: preservedCollapsed,
          lastRecommendedServerId: lastRecommendedId,
          configEditingEnabled: devSettings.configEditingEnabled,
          vkTurnProxySectionVisible: devSettings.vkTurnProxySectionVisible,
          xhttpHiddenGroupIds: devSettings.xhttpHiddenGroupIds,
          accountOwnedGroupIds: accountOwnedGroupIds,
          vkTurnProxyUnlocked: devSettings.vkTurnProxyUnlocked,
          pingNodeEnabled: devSettings.pingNodeEnabled,
        ),
      );

      final loaded = state;
      if (loaded is ServerListLoaded) {
        await _syncLastRecommendedServer(loaded);
      }

      _maybeAutoRefresh();
      await _maybeRefreshPing(devSettings, pingCache, now);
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

  /// Fetches a subscription URL, saves it after success, merges by identity.
  Future<SubscriptionImportResult> addFromSubscriptionUrl(String url) async {
    if (VkTurnProxySubscriptionImporter.isVkTurnProxySubscriptionUrl(url)) {
      return addFromVkTurnProxySubscriptionUrl(url);
    }
    try {
      final result = await addServersFromSubscription(url);
      await serverRepository.saveSubscriptionUrl(url);
      await serverRepository.saveSubscriptionLastUpdate(DateTime.now());
      final groupKey = ServerGrouper.subscriptionGroupKey(url);
      await _ensureGroupInOrder(groupKey);
      await loadServers();
      return result;
    } catch (e) {
      emit(ServerListError(e.toString()));
      await loadServers();
      return const SubscriptionImportResult(importedCount: 0);
    }
  }

  Future<SubscriptionImportResult> addFromVkTurnProxySubscriptionUrl(
    String url,
  ) async {
    try {
      await sl<VkTurnProxySubscriptionImporter>().importSubscriptionUrl(url);
      await syncVkTurnProxySettings();
      return const SubscriptionImportResult(
        importedCount: 1,
        vkTurnUnlocked: true,
      );
    } catch (e) {
      emit(ServerListError(e.toString()));
      await loadServers();
      return const SubscriptionImportResult(importedCount: 0);
    }
  }

  Future<SubscriptionImportResult> importVkTurnLink(String input) async {
    try {
      await sl<VkTurnProxySubscriptionImporter>().importUnlockLink(input);
      await syncVkTurnProxySettings();
      return const SubscriptionImportResult(
        importedCount: 1,
        vkTurnUnlocked: true,
      );
    } on InvalidLinkException {
      return const SubscriptionImportResult(
        importedCount: 0,
        errorCode: SubscriptionImportErrorCode.invalidVkTurnLink,
      );
    } catch (e) {
      emit(ServerListError(e.toString()));
      await loadServers();
      return const SubscriptionImportResult(importedCount: 0);
    }
  }

  Future<SubscriptionImportResult> importVkTurnProxyUnlock(String input) async {
    try {
      await sl<VkTurnProxySubscriptionImporter>().importUnlockLink(input);
      await syncVkTurnProxySettings();
      return const SubscriptionImportResult(
        importedCount: 1,
        vkTurnUnlocked: true,
      );
    } on InvalidLinkException {
      return const SubscriptionImportResult(
        importedCount: 0,
        errorCode: SubscriptionImportErrorCode.invalidVkTurnLink,
      );
    } catch (e) {
      emit(ServerListError(e.toString()));
      await loadServers();
      return const SubscriptionImportResult(importedCount: 0);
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
    // "Our" account subscriptions are managed by the account and cannot be
    // deleted from the list.
    if (current.accountOwnedGroupIds.contains(groupId)) return;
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
  /// Returns `null` when clipboard is empty / unrecognized.
  Future<SubscriptionImportResult?> tryImportFromClipboard() async {
    final clip = await readImportableFromClipboard();
    if (!clip.isValid) return null;

    if (clip.vkTurnLink != null) {
      return importVkTurnLink(clip.vkTurnLink!);
    }
    if (clip.vkTurnUnlock != null) {
      return importVkTurnProxyUnlock(clip.vkTurnUnlock!);
    }
    if (clip.subscription != null) {
      // If this subscription is already imported, don't silently re-add it —
      // the caller opens the manual sheet instead (returning null signals that).
      if (_isSubscriptionAlreadyImported(clip.subscription!)) return null;
      return addFromSubscriptionUrl(clip.subscription!);
    }
    if (_isLinkAlreadyImported(clip.link!)) return null;
    final server = await addFromLink(clip.link!);
    if (server == null) {
      return const SubscriptionImportResult(importedCount: 0);
    }
    return const SubscriptionImportResult(importedCount: 1);
  }

  /// True when a subscription with the same group key is already in the list.
  bool _isSubscriptionAlreadyImported(String url) {
    final current = state;
    if (current is! ServerListLoaded) return false;
    final groupKey = ServerGrouper.subscriptionGroupKey(url);
    return current.servers.any((s) => s.sourceGroup == groupKey);
  }

  /// True when a single node with the same connection endpoint already exists.
  bool _isLinkAlreadyImported(String link) {
    final current = state;
    if (current is! ServerListLoaded) return false;
    final incoming = Uri.tryParse(link.trim());
    if (incoming == null || incoming.host.isEmpty) return false;
    return current.servers.any((s) =>
        s.address == incoming.host && s.port == incoming.port);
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
    final current = state;
    if (current is ServerListLoaded && current.selectedServerId != id) {
      emit(current.copyWith(selectedServerId: id));
    }
    await serverRepository.setSelectedServerId(id);
    if (_pingSessionBusy) {
      _vpnRestoreCancelled = false;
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
    await serverRepository.clearPingCache();
  }

  Future<void> setServerSortMode(ServerSortMode mode) async {
    final current = state;
    if (current is! ServerListLoaded) return;

    final devSettings = await getDevSettings();
    await setDevSettings(devSettings.copyWith(serverSortMode: mode));

    final sorted = ServerSorter.sortWithinGroups(
      current.servers,
      mode,
      nodePings: current.pings,
      targetPings: current.targetSitePings,
    );
    emit(current.copyWith(servers: sorted, serverSortMode: mode));
  }

  Future<void> setPingCacheTtlMin(int minutes) async {
    final devSettings = await getDevSettings();
    await setDevSettings(devSettings.copyWith(pingCacheTtlMin: minutes));
  }

  /// Toggle hiding of VLESS-XHTTP nodes for a single subscription group.
  Future<void> toggleHideXhttpNodes(String groupId) async {
    final current = state;
    if (current is! ServerListLoaded) return;
    final next = List<String>.from(current.xhttpHiddenGroupIds);
    if (next.contains(groupId)) {
      next.remove(groupId);
    } else {
      next.add(groupId);
    }
    final devSettings = await getDevSettings();
    await setDevSettings(devSettings.copyWith(xhttpHiddenGroupIds: next));
    emit(current.copyWith(xhttpHiddenGroupIds: next));
  }

  /// Imports the account's subscriptions and records their group ids as
  /// account-owned, so they render as non-deletable "our" subscriptions.
  ///
  /// VK TURN subscriptions arrive as `vk-turn://` links and configure the VK
  /// TURN proxy instead of creating a deletable server group.
  ///
  /// Returns the set of group ids that were successfully imported.
  Future<Set<String>> importAccountSubscriptions(
    List<AccountSubscription> subscriptions,
  ) async {
    final owned = <String>{};

    for (final sub in subscriptions) {
      final url = sub.importUrl?.trim() ?? '';
      final label = sub.serviceName.isEmpty ? sub.id : sub.serviceName;
      final base64 = sub.subscriptionContentBase64?.trim();

      // olcRTC: wake-on-demand service with no import_url. Represent it as a
      // single placeholder tile in its own group; tapping it runs the wake
      // flow (create room → wake → connect) rather than a static config.
      if (sub.isOlcrtc) {
        await _ensureOlcrtcPlaceholder(label);
        owned.add(AppConstants.olcrtcGroupId);
        _log('account sub "$label": olcRTC placeholder ensured');
        continue;
      }

      // VK TURN service: may arrive as a vk-turn:// link in import_url, or as
      // an inline base64 payload. Either way it configures the VK TURN proxy
      // rather than creating a deletable server group.
      final vkPayload = _vkTurnPayloadFor(url, base64);
      if (vkPayload != null) {
        final result = await importVkTurnLink(vkPayload);
        _log('account sub "$label" (VK TURN, '
            'src=${url.isNotEmpty ? "url" : "base64"}): '
            'unlocked=${result.vkTurnUnlocked}, err=${result.errorCode}');
        continue;
      }

      if (url.isEmpty) {
        _log('account sub "$label": no import_url '
            '(base64=${base64 != null}) — skipped');
        continue;
      }

      final groupKey = ServerGrouper.subscriptionGroupKey(url);
      final alreadyOwned = owned.contains(groupKey);
      // Same host imported twice in one run just refreshes nodes; still mark
      // it owned but skip the redundant fetch.
      if (alreadyOwned) {
        _log('account sub "$label": group "$groupKey" already imported '
            'this run — skipped');
        continue;
      }

      final result = await addFromSubscriptionUrl(url);
      _log('account sub "$label" ($url) → group "$groupKey": '
          'imported ${result.importedCount}, err=${result.errorCode}');
      // A VK TURN http subscription unlocks the proxy — it has no server group.
      if (result.vkTurnUnlocked) continue;
      if (result.importedCount > 0 || _isSubscriptionAlreadyImported(url)) {
        owned.add(groupKey);
      }
    }

    // Collapse identical physical servers that several subscriptions expose
    // under different per-subscription credentials (same address:port, but a
    // different uuid/password, so the generic identity dedup misses them).
    await _dedupAccountOwnedServersByEndpoint(owned);

    await _persistAccountOwnedGroups(owned);
    return owned;
  }

  /// Ensures a single olcRTC placeholder server exists in the olcRTC group.
  /// The tile carries no live config — the wake flow supplies a fresh uri on
  /// connect — so re-importing just refreshes its label.
  Future<void> _ensureOlcrtcPlaceholder(String label) async {
    final name = label.isEmpty ? 'olcRTC' : label;
    final placeholder = Server(
      id: AppConstants.olcrtcLiveServerId,
      name: name,
      address: AppConstants.olcrtcDefaultCarrier,
      port: 0,
      uuid: '',
      password: '',
      network: 'vp8channel',
      protocol: Server.protocolOlcrtc,
      sourceGroup: AppConstants.olcrtcGroupId,
    );
    // addServer upserts by id, so this refreshes an existing placeholder.
    await serverRepository.addServer(placeholder);
    await loadServers();
  }

  /// Returns a VK TURN payload string to import when [url] or the decoded
  /// [base64] content is a VK TURN link / unlock payload; null otherwise.
  String? _vkTurnPayloadFor(String url, String? base64) {
    if (url.isNotEmpty &&
        (VkTurnLinkParser.isVkTurnLink(url) ||
            VkTurnProxySubscriptionImporter.isInlineUnlockPayload(url))) {
      return url;
    }
    if (base64 != null && base64.isNotEmpty) {
      String? decoded;
      try {
        decoded = utf8.decode(base64Decode(base64));
      } catch (_) {
        decoded = null;
      }
      if (decoded != null &&
          (VkTurnLinkParser.isVkTurnLink(decoded) ||
              VkTurnProxySubscriptionImporter.isInlineUnlockPayload(decoded))) {
        return decoded;
      }
    }
    return null;
  }

  /// Removes duplicate account-owned servers that share the same connection
  /// endpoint (address + port), keeping the currently selected one if any,
  /// otherwise the first encountered.
  Future<void> _dedupAccountOwnedServersByEndpoint(
    Set<String> ownedGroups,
  ) async {
    if (ownedGroups.isEmpty) return;
    final servers = await serverRepository.getServers();
    final selectedId = await serverRepository.getSelectedServerId();

    final byEndpoint = <String, List<Server>>{};
    for (final s in servers) {
      if (!ownedGroups.contains(s.sourceGroup)) continue;
      final key = '${s.address}|${s.port}';
      byEndpoint.putIfAbsent(key, () => []).add(s);
    }

    final toDelete = <String>[];
    for (final group in byEndpoint.values) {
      if (group.length < 2) continue;
      // Keep the selected server if it is one of the duplicates.
      Server keep = group.firstWhere(
        (s) => s.id == selectedId,
        orElse: () => group.first,
      );
      for (final s in group) {
        if (s.id != keep.id) toDelete.add(s.id);
      }
    }

    if (toDelete.isEmpty) return;
    _log('account dedup: removing ${toDelete.length} duplicate '
        'server(s) by endpoint');
    for (final id in toDelete) {
      await deleteServer(id);
    }
    await loadServers();
  }

  /// Replaces the set of account-owned (non-deletable) subscription groups.
  Future<void> setAccountOwnedGroups(Set<String> groupIds) =>
      _persistAccountOwnedGroups(groupIds);

  /// Clears account ownership marks (e.g. on logout) — the subscriptions
  /// themselves stay; they simply become deletable again.
  Future<void> clearAccountOwnedGroups() =>
      _persistAccountOwnedGroups(const {});

  Future<void> _persistAccountOwnedGroups(Set<String> groupIds) async {
    final list = groupIds.toList();
    await serverRepository.saveAccountOwnedGroupIds(list);
    final current = state;
    if (current is ServerListLoaded) {
      emit(current.copyWith(accountOwnedGroupIds: list));
    }
  }

  Future<void> syncConfigEditingEnabled() async {
    final devSettings = await getDevSettings();
    final current = state;
    if (current is ServerListLoaded) {
      emit(
        current.copyWith(
          configEditingEnabled: devSettings.configEditingEnabled,
        ),
      );
    }
  }

  Future<void> syncVkTurnProxySettings() async {
    final devSettings = await getDevSettings();
    final current = state;
    if (current is ServerListLoaded) {
      emit(
        current.copyWith(
          vkTurnProxySectionVisible: devSettings.vkTurnProxySectionVisible,
          xhttpHiddenGroupIds: devSettings.xhttpHiddenGroupIds,
          vkTurnProxyUnlocked: devSettings.vkTurnProxyUnlocked,
          pingNodeEnabled: devSettings.pingNodeEnabled,
        ),
      );
    }
  }

  /// Clears VK TURN subscription, stops active bridge/VPN, locks the panel.
  Future<void> removeVkTurnSubscription() async {
    try {
      await sl<VkTurnProxyAccessService>().lock();
      await syncVkTurnProxySettings();
    } catch (e) {
      emit(ServerListError(e.toString()));
      await loadServers();
    }
  }

  /// Hides VK TURN panel on Nodes (toggle in dev settings).
  Future<void> hideVkTurnPanel() async {
    try {
      final devSettings = await getDevSettings();
      await setDevSettings(
        devSettings.copyWith(vkTurnProxySectionVisible: false),
      );
      await syncVkTurnProxySettings();
    } catch (e) {
      emit(ServerListError(e.toString()));
    }
  }

  Server? findBestTargetPingServer() {
    final current = state;
    if (current is! ServerListLoaded) return null;
    return ServerSorter.bestTargetPingServer(
      current.servers,
      current.targetSitePings,
    );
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

  /// Stops an in-flight ping or pending VPN restore after ping.
  /// Awaits ephemeral teardown so VPN connect can start safely after.
  Future<void> cancelPing() async {
    _vpnRestoreCancelled = true;

    if (_isPinging) {
      _pingGeneration++;
      _pingEmitTimer?.cancel();
      _pingEmitTimer = null;

      await ephemeralProxy.stop();
      _isPinging = false;
    }

    final current = state;
    if (current is ServerListLoaded &&
        (current.isPinging || current.isRestoringVpn)) {
      emit(current.copyWith(
        isPinging: false,
        isRestoringVpn: false,
        clearPingingSourceGroupId: true,
      ));
    }
  }

  /// Servers in expanded subscription/direct groups — collapsed groups are skipped.
  /// When [sourceGroupId] is set, only that group is measured (collapse ignored).
  List<Server> _serversEligibleForPing(
    ServerListLoaded state, {
    String? sourceGroupId,
  }) {
    final collapsed = state.collapsedGroupIds;
    return state.servers.where((s) {
      if (s.isVkTurnTunnel) return false;
      final groupId = s.sourceGroup.isEmpty ? 'direct' : s.sourceGroup;
      if (sourceGroupId != null) {
        return groupId == sourceGroupId;
      }
      return !collapsed.contains(groupId);
    }).toList();
  }

  /// Visible servers to measure; partial refresh skips servers with fresh target ping.
  List<Server> _serversToPing(
    ServerListLoaded state, {
    required bool remeasureAll,
    PingCacheSnapshot? cache,
    required DevSettings devSettings,
    required DateTime now,
    String? sourceGroupId,
  }) {
    final eligible = _serversEligibleForPing(
      state,
      sourceGroupId: sourceGroupId,
    );
    if (remeasureAll) return eligible;

    final snapshot = cache ??
        PingCacheSnapshot(
          measuredAt: DateTime.fromMillisecondsSinceEpoch(0),
          nodePings: state.pings,
          targetPings: state.targetSitePings,
          pingTarget: state.pingTarget,
        );

    return eligible
        .where((s) => !snapshot.hasFreshTargetPingFor(s.id, devSettings, now))
        .toList();
  }

  /// Pings visible servers (TCP + proxy HEAD) and updates state incrementally.
  /// [remeasureAll] false: only servers without a fresh cached target ping.
  /// [sourceGroupId]: measure only servers from one subscription/direct group.
  Future<void> pingAll({
    bool remeasureAll = true,
    String? sourceGroupId,
  }) async {
    final current = state;
    if (current is! ServerListLoaded || current.servers.isEmpty) return;
    if (_pingSessionBusy) return;

    final devSettings = await getDevSettings();
    final now = DateTime.now();
    final pingCache = remeasureAll ? null : await serverRepository.getPingCache();
    final serversToPing = _serversToPing(
      current,
      remeasureAll: remeasureAll,
      cache: pingCache,
      devSettings: devSettings,
      now: now,
      sourceGroupId: sourceGroupId,
    );
    if (serversToPing.isEmpty) return;

    _isPinging = true;
    _vpnRestoreCancelled = false;
    final pingGen = _pingGeneration;

    emit(
      current.copyWith(
        isPinging: true,
        pingingSourceGroupId: sourceGroupId,
      ),
    );

    Server? restoreServer;
    SplitTunnelConfig? restoreSplit;
    var shouldRestoreVpn = false;
    final restoreServerIdAtStart = current.selectedServerId;
    final nodePings = Map<String, int?>.from(current.pings);
    final targetPings = Map<String, int?>.from(current.targetSitePings);

    try {
      if (pingGen != _pingGeneration) return;

      final pingTarget = current.pingTarget;
      final serversSnapshot = serversToPing;

      final vpnStatus = await getVpnStatus();
      if (pingGen != _pingGeneration) return;

      if (vpnStatus.isConnected || vpnStatus.isConnecting) {
        restoreServer = current.selectedServer;
        // olcRTC has no persisted config to reconnect with — the tile is a
        // placeholder (empty room id) until a fresh wake hands it a real
        // uri, and that handshake needs a UI (a BuildContext for the wake
        // sheet/tile blink), which this cubit doesn't have. Disconnecting it
        // here and blindly reconnecting the placeholder would send an empty
        // room id straight to the native engine ("roomID is required"), so
        // leave an active olcRTC session alone — it isn't measured by ping
        // anyway.
        if (restoreServer != null && restoreServer.isOlcrtc) {
          restoreServer = null;
        }
        if (restoreServer != null) {
          shouldRestoreVpn = true;
          restoreSplit = await getSplitTunnelConfig();
          await vpnCommandGateway.disconnect();
        }
      }

      if (pingGen != _pingGeneration) return;
      final result = await latencyTester.pingAll(
        serversSnapshot,
        pingTarget,
        devSettings: devSettings,
        isCancelled: () => pingGen != _pingGeneration,
        onNodeResult: (id, latency) {
          if (pingGen != _pingGeneration) return;
          nodePings[id] = latency;
          _pendingNodePings = Map<String, int?>.from(nodePings);
          _scheduleThrottledPingEmit(pingGen);
        },
        onTargetResult: (id, latency) {
          if (pingGen != _pingGeneration) return;
          targetPings[id] = latency;
          _pendingTargetPings = Map<String, int?>.from(targetPings);
          _scheduleThrottledPingEmit(pingGen);
        },
      );

      if (pingGen != _pingGeneration) return;

      _flushThrottledPingEmit(pingGen);

      final s = state;
      if (s is! ServerListLoaded) return;

      final mergedNodePings = Map<String, int?>.from(current.pings)
        ..addAll(result.nodePings);
      final mergedTargetPings = Map<String, int?>.from(current.targetSitePings)
        ..addAll(result.targetPings);

      final sorted = ServerSorter.sortWithinGroups(
        s.servers,
        devSettings.serverSortMode,
        nodePings: mergedNodePings,
        targetPings: mergedTargetPings,
      );

      emit(
        s.copyWith(
          servers: sorted,
          pings: mergedNodePings,
          targetSitePings: mergedTargetPings,
          isPinging: false,
          clearPingingSourceGroupId: true,
        ),
      );

      final afterPing = state;
      if (afterPing is ServerListLoaded) {
        await _syncLastRecommendedServer(afterPing);
      }

      await serverRepository.savePingCache(
        PingCacheSnapshot(
          measuredAt: DateTime.now(),
          nodePings: mergedNodePings,
          targetPings: mergedTargetPings,
          pingTarget: pingTarget,
        ),
      );
    } catch (e, st) {
      _log('pingAll failed: $e\n$st');
      _flushThrottledPingEmit(pingGen);
      final s = state;
      if (s is ServerListLoaded && pingGen == _pingGeneration) {
        emit(
          s.copyWith(
            pings: Map<String, int?>.from(nodePings),
            targetSitePings: Map<String, int?>.from(targetPings),
            isPinging: false,
            clearPingingSourceGroupId: true,
          ),
        );
      }
    } finally {
      _pingEmitTimer?.cancel();
      _pingEmitTimer = null;
      _pendingNodePings = null;
      _pendingTargetPings = null;
      _isPinging = false;

      if (pingGen != _pingGeneration) {
        final s = state;
        if (s is ServerListLoaded && s.isPinging) {
          emit(s.copyWith(isPinging: false, clearPingingSourceGroupId: true));
        }
      }

      if (shouldRestoreVpn &&
          restoreSplit != null &&
          pingGen == _pingGeneration &&
          !_vpnRestoreCancelled) {
        _isRestoringVpn = true;
        try {
          final s = state;
          if (s is ServerListLoaded) {
            emit(s.copyWith(isRestoringVpn: true));
          }

          if (pingGen != _pingGeneration || _vpnRestoreCancelled) return;

          final loaded = state;
          if (loaded is ServerListLoaded) {
            final targetId = loaded.selectedServerId ?? restoreServerIdAtStart;
            Server? serverToRestore = restoreServer;
            if (targetId != null) {
              for (final srv in loaded.servers) {
                if (srv.id == targetId) {
                  serverToRestore = srv;
                  break;
                }
              }
            }
            if (serverToRestore != null &&
                pingGen == _pingGeneration &&
                !_vpnRestoreCancelled) {
              await Future<void>.delayed(Duration.zero);
              if (pingGen != _pingGeneration || _vpnRestoreCancelled) return;
              await vpnCommandGateway.connect(serverToRestore, restoreSplit);
            }
          }
        } catch (e, st) {
          _log('pingAll VPN restore failed: $e\n$st');
        } finally {
          _isRestoringVpn = false;
          final s = state;
          if (s is ServerListLoaded && s.isRestoringVpn) {
            emit(s.copyWith(isRestoringVpn: false));
          }
        }
      }
    }
  }

  void _scheduleThrottledPingEmit(int pingGen) {
    _pingEmitTimer ??= Timer(const Duration(milliseconds: 100), () {
      _flushThrottledPingEmit(pingGen);
    });
  }

  void _flushThrottledPingEmit(int pingGen) {
    _pingEmitTimer?.cancel();
    _pingEmitTimer = null;
    if (pingGen != _pingGeneration) return;

    final s = state;
    if (s is! ServerListLoaded) return;

    emit(
      s.copyWith(
        pings: _pendingNodePings != null
            ? Map<String, int?>.from(_pendingNodePings!)
            : s.pings,
        targetSitePings: _pendingTargetPings != null
            ? Map<String, int?>.from(_pendingTargetPings!)
            : s.targetSitePings,
      ),
    );
  }

  @override
  Future<void> close() async {
    _deepLinkSub?.cancel();
    _vkTurnAccessSub?.cancel();
    _pingEmitTimer?.cancel();
    await cancelPing();
    return super.close();
  }

  // ── Internals ─────────────────────────────────────────────────────────

  Future<void> _syncLastRecommendedServer(ServerListLoaded loaded) async {
    final best = loaded.bestTargetPingServer;
    if (best == null) return;
    if (loaded.lastRecommendedServerId == best.id) return;

    await serverRepository.setLastRecommendedServerId(best.id);
    final current = state;
    if (current is ServerListLoaded) {
      emit(current.copyWith(lastRecommendedServerId: best.id));
    }
  }

  Future<void> _maybeRefreshPing(
    DevSettings devSettings,
    PingCacheSnapshot? cache,
    DateTime now,
  ) async {
    final current = state;
    if (current is! ServerListLoaded || current.servers.isEmpty) return;
    if (_pingSessionBusy) return;

    final shouldFullRefresh = cache == null
        ? devSettings.pingCacheTtlMin > 0
        : cache.shouldAutoRemeasure(devSettings, now);

    final needsPartial = devSettings.pingCacheTtlMin > 0 &&
        cache != null &&
        cache.isFreshFor(devSettings, now) &&
        _serversEligibleForPing(current).any(
          (s) => !cache.hasFreshTargetPingFor(s.id, devSettings, now),
        );

    if (shouldFullRefresh) {
      unawaited(pingAll(remeasureAll: true));
    } else if (needsPartial) {
      unawaited(pingAll(remeasureAll: false));
    }
  }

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

  static void _log(String msg) => appLog(_tag, msg);
}
