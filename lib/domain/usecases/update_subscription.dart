import 'package:vless_vpn_app/core/utils/server_deduplicator.dart';
import 'package:vless_vpn_app/core/utils/server_grouper.dart';
import 'package:vless_vpn_app/core/utils/subscription_fetcher.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/repositories/server_repository.dart';
import 'package:vless_vpn_app/domain/repositories/vpn_repository.dart';

/// Fetches the saved subscription URL, merges the results into local storage,
/// and optionally hot-reloads the VPN tunnel if the active server changed.
///
/// Merge rules:
///   • New server (no matching address+port+protocol in Hive) → add.
///   • Existing server whose config changed → update in-place (preserve ID
///     and addedAt so the UI doesn't jump around).
///   • Servers that disappeared from the subscription → kept as-is (user may
///     have manually added them).
///
/// Returns the list of servers whose configuration was updated.
class UpdateSubscription {
  final ServerRepository _serverRepository;
  final VpnRepository _vpnRepository;
  final SubscriptionFetcher _fetcher;

  const UpdateSubscription(
    this._serverRepository,
    this._vpnRepository,
    this._fetcher,
  );

  Future<List<Server>> call({bool reloadIfConnected = true}) async {
    final url = await _serverRepository.getSubscriptionUrl();
    if (url == null) return [];

    final groupKey = ServerGrouper.subscriptionGroupKey(url);
    var fresh = await _fetcher.fetch(url);
    final deduplicate = ServerDeduplicator.shouldDeduplicateForSubscription(
      subscriptionUrl: url,
      sourceGroup: groupKey,
    );
    if (deduplicate) {
      fresh = ServerDeduplicator.deduplicateDomainOverIp(fresh);
    }
    var existing = await _serverRepository.getServers();
    final changed = <Server>[];

    if (deduplicate) {
      for (final duplicateId in ServerDeduplicator.findIpDuplicateIds(
        existing,
        fresh,
      )) {
        await _serverRepository.deleteServer(duplicateId);
      }
      existing = await _serverRepository.getServers();
    }

    for (final newSrv in fresh) {
      final grouped = newSrv.copyWith(sourceGroup: groupKey);
      // Match by (protocol, port, uuid) — stable identity per Marzban node.
      final match = existing.where(
        (e) =>
            e.protocol == newSrv.protocol &&
            e.port == newSrv.port &&
            e.uuid == newSrv.uuid,
      ).firstOrNull;

      if (match == null) {
        await _serverRepository.addServer(grouped);
      } else if (_configChanged(match, grouped)) {
        // Preserve the original ID and addedAt; update everything else.
        final updated = Server(
          id:          match.id,
          name:        grouped.name.isNotEmpty ? grouped.name : match.name,
          address:     grouped.address,
          port:        grouped.port,
          uuid:        grouped.uuid,
          flow:        grouped.flow,
          security:    grouped.security,
          publicKey:   grouped.publicKey,
          shortId:     grouped.shortId,
          fingerprint: grouped.fingerprint,
          serverName:  grouped.serverName,
          spiderX:     grouped.spiderX,
          network:     grouped.network,
          serviceName: grouped.serviceName,
          sourceGroup: groupKey,
          protocol:    grouped.protocol,
          wsPath:      grouped.wsPath,
          wsHost:      grouped.wsHost,
          alterId:     grouped.alterId,
          encryption:  grouped.encryption,
          addedAt:     match.addedAt,
        );
        await _serverRepository.addServer(updated);
        changed.add(updated);
      }
    }

    await _serverRepository.saveSubscriptionLastUpdate(DateTime.now());

    // Hot-reload if the currently-selected server was among the changed ones.
    if (reloadIfConnected && changed.isNotEmpty) {
      final selectedId = await _serverRepository.getSelectedServerId();
      final updatedSelected = changed.where((s) => s.id == selectedId).firstOrNull;
      if (updatedSelected != null) {
        final status = await _vpnRepository.getStatus();
        if (status.isConnected) {
          await _vpnRepository.reloadVpn(updatedSelected);
        }
      }
    }

    return changed;
  }

  bool _configChanged(Server a, Server b) =>
      a.uuid        != b.uuid        ||
      a.publicKey   != b.publicKey   ||
      a.shortId     != b.shortId     ||
      a.serverName  != b.serverName  ||
      a.flow        != b.flow        ||
      a.network     != b.network     ||
      a.serviceName != b.serviceName ||
      a.protocol    != b.protocol    ||
      a.wsPath      != b.wsPath      ||
      a.wsHost      != b.wsHost      ||
      a.alterId     != b.alterId     ||
      a.encryption  != b.encryption;
}
