import 'dart:io';

import 'package:vless_vpn_app/domain/entities/server.dart';

/// Removes subscription duplicates where the same node appears as IP and domain.
class ServerDeduplicator {
  const ServerDeduplicator._();

  /// Stable node identity: protocol + port + uuid.
  static String identityKey(Server server) =>
      '${server.protocol}|${server.port}|${server.uuid}';

  /// Aggressive IP-vs-domain dedup applies only to our k1f1 subscriptions.
  static bool shouldDeduplicateForSubscription({
    required String subscriptionUrl,
    String? sourceGroup,
  }) =>
      subscriptionUrl.contains('k1f1.xyz') ||
      (sourceGroup?.contains('k1f1.xyz') ?? false);

  static bool isIpAddress(String host) {
    try {
      InternetAddress(host);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// When [protocol], [port], and [uuid] match, keep the domain entry over IP.
  static List<Server> deduplicateDomainOverIp(List<Server> servers) {
    final grouped = <String, List<Server>>{};
    for (final server in servers) {
      grouped.putIfAbsent(identityKey(server), () => []).add(server);
    }

    final result = <Server>[];
    for (final group in grouped.values) {
      if (group.length == 1) {
        result.add(group.first);
        continue;
      }

      final domains = group.where((s) => !isIpAddress(s.address)).toList();
      if (domains.isNotEmpty) {
        result.add(domains.first);
      } else {
        result.add(group.first);
      }
    }

    return result;
  }

  /// IDs of stored IP servers that duplicate a domain twin by [identityKey].
  static List<String> findIpDuplicateIds(
    List<Server> stored,
    List<Server> reference,
  ) {
    final domainKeys = reference
        .where((s) => !isIpAddress(s.address))
        .map(identityKey)
        .toSet();

    return stored
        .where(
          (s) =>
              isIpAddress(s.address) && domainKeys.contains(identityKey(s)),
        )
        .map((s) => s.id)
        .toList();
  }
}
