import 'package:vless_vpn_app/core/utils/server_deduplicator.dart';
import 'package:vless_vpn_app/core/utils/server_grouper.dart';
import 'package:vless_vpn_app/core/utils/subscription_fetcher.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/repositories/server_repository.dart';
import 'package:vless_vpn_app/domain/repositories/vpn_repository.dart';

/// Fetches the saved subscription URL, merges the results into local storage,
/// and optionally hot-reloads the VPN tunnel if the active server changed.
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
      final key = ServerDeduplicator.identityKey(newSrv);
      final match = existing
          .where((e) => ServerDeduplicator.identityKey(e) == key)
          .firstOrNull;

      if (match == null) {
        await _serverRepository.addServer(grouped);
      } else if (match.userEdited) {
        continue;
      } else if (ServerDeduplicator.configChanged(match, grouped)) {
        final updated = grouped.copyWith(
          id: match.id,
          addedAt: match.addedAt,
          sourceGroup: groupKey,
          name: grouped.name.isNotEmpty ? grouped.name : match.name,
        );
        await _serverRepository.addServer(updated);
        changed.add(updated);
      }
    }

    await _serverRepository.saveSubscriptionLastUpdate(DateTime.now());

    if (reloadIfConnected && changed.isNotEmpty) {
      final selectedId = await _serverRepository.getSelectedServerId();
      final updatedSelected =
          changed.where((s) => s.id == selectedId).firstOrNull;
      if (updatedSelected != null) {
        final status = await _vpnRepository.getStatus();
        if (status.isConnected) {
          await _vpnRepository.reloadVpn(updatedSelected);
        }
      }
    }

    return changed;
  }
}
