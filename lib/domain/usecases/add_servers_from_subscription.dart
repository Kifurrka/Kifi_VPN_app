import 'package:vless_vpn_app/core/utils/server_deduplicator.dart';
import 'package:vless_vpn_app/core/utils/server_grouper.dart';
import 'package:vless_vpn_app/core/utils/subscription_fetcher.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/repositories/server_repository.dart';

class AddServersFromSubscription {
  final ServerRepository _serverRepository;
  final SubscriptionFetcher _fetcher;

  const AddServersFromSubscription(this._serverRepository, this._fetcher);

  /// Fetches [subscriptionUrl], parses all VLESS servers, saves them all.
  /// Returns the list of added [Server]s.
  Future<List<Server>> call(String subscriptionUrl) async {
    final groupKey = ServerGrouper.subscriptionGroupKey(subscriptionUrl);
    var servers = await _fetcher.fetch(subscriptionUrl);
    if (ServerDeduplicator.shouldDeduplicateForSubscription(
      subscriptionUrl: subscriptionUrl,
      sourceGroup: groupKey,
    )) {
      servers = ServerDeduplicator.deduplicateDomainOverIp(servers);
    }
    for (final server in servers) {
      await _serverRepository.addServer(
        server.copyWith(sourceGroup: groupKey),
      );
    }
    return servers;
  }
}
