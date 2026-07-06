import 'package:vless_vpn_app/core/utils/server_deduplicator.dart';
import 'package:vless_vpn_app/core/utils/server_grouper.dart';
import 'package:vless_vpn_app/core/utils/subscription_fetcher.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/entities/subscription_import_result.dart';
import 'package:vless_vpn_app/domain/repositories/server_repository.dart';

class AddServersFromSubscription {
  final ServerRepository _serverRepository;
  final SubscriptionFetcher _fetcher;

  const AddServersFromSubscription(this._serverRepository, this._fetcher);

  /// Fetches [subscriptionUrl], merges by [ServerDeduplicator.identityKey].
  Future<SubscriptionImportResult> call(String subscriptionUrl) async {
    final groupKey = ServerGrouper.subscriptionGroupKey(subscriptionUrl);
    final result = await _fetcher.fetchWithStats(subscriptionUrl);

    if (result.servers.isEmpty) {
      throw Exception('Subscription contained no supported proxy links');
    }

    var servers = result.servers;
    if (ServerDeduplicator.shouldDeduplicateForSubscription(
      subscriptionUrl: subscriptionUrl,
      sourceGroup: groupKey,
    )) {
      servers = ServerDeduplicator.deduplicateDomainOverIp(servers);
    }

    var existing = await _serverRepository.getServers();
    if (ServerDeduplicator.shouldDeduplicateForSubscription(
      subscriptionUrl: subscriptionUrl,
      sourceGroup: groupKey,
    )) {
      for (final duplicateId in ServerDeduplicator.findIpDuplicateIds(
        existing,
        servers,
      )) {
        await _serverRepository.deleteServer(duplicateId);
      }
      existing = await _serverRepository.getServers();
    }

    final imported = <Server>[];
    for (final server in servers) {
      final grouped = server.copyWith(sourceGroup: groupKey);
      final key = ServerDeduplicator.identityKey(server);
      final match = existing
          .where((e) => ServerDeduplicator.identityKey(e) == key)
          .firstOrNull;

      if (match == null) {
        await _serverRepository.addServer(grouped);
        imported.add(grouped);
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
        imported.add(updated);
      }
    }

    return SubscriptionImportResult(
      importedCount: imported.length,
      unknownSkipped: result.unknownSkipped,
      parseFailed: result.parseFailed,
    );
  }
}
