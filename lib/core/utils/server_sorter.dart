import 'package:vless_vpn_app/core/utils/ping_delay_normalizer.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/entities/server_sort_mode.dart';

/// Sorts servers within each [sourceGroup] while preserving group block order.
class ServerSorter {
  const ServerSorter._();

  static String _groupKey(Server server) =>
      server.sourceGroup.isEmpty ? 'direct' : server.sourceGroup;

  static List<Server> sortWithinGroups(
    List<Server> servers,
    ServerSortMode mode, {
    required Map<String, int?> nodePings,
    required Map<String, int?> targetPings,
  }) {
    if (servers.isEmpty) return servers;

    final groupOrder = <String>[];
    final byGroup = <String, List<Server>>{};
    for (final server in servers) {
      final key = _groupKey(server);
      if (!byGroup.containsKey(key)) {
        groupOrder.add(key);
        byGroup[key] = [];
      }
      byGroup[key]!.add(server);
    }

    final result = <Server>[];
    for (final key in groupOrder) {
      final groupServers = List<Server>.from(byGroup[key]!);
      groupServers.sort((a, b) => _compareInGroup(
            a,
            b,
            mode,
            nodePings: nodePings,
            targetPings: targetPings,
          ));
      result.addAll(groupServers);
    }
    return result;
  }

  static int _compareInGroup(
    Server a,
    Server b,
    ServerSortMode mode, {
    required Map<String, int?> nodePings,
    required Map<String, int?> targetPings,
  }) {
    return switch (mode) {
      ServerSortMode.subscriptionOrder =>
        a.addedAt.compareTo(b.addedAt),
      ServerSortMode.nodePing => _compareByPing(
          _effectiveNodePing(a, nodePings[a.id]),
          _effectiveNodePing(b, nodePings[b.id]),
          a,
          b,
        ),
      ServerSortMode.targetPing => _compareByPing(
          normalizeUrlTestDelay(targetPings[a.id]),
          normalizeUrlTestDelay(targetPings[b.id]),
          a,
          b,
        ),
    };
  }

  /// QUIC protocols have no TCP node ping — treat null as unranked, not dead.
  static int? _effectiveNodePing(Server server, int? ping) {
    if (server.isQuicProtocol) return null;
    return normalizeUrlTestDelay(ping);
  }

  static int _compareByPing(
    int? pa,
    int? pb,
    Server a,
    Server b,
  ) {
    final aValid = pa != null && pa > 0;
    final bValid = pb != null && pb > 0;
    if (!aValid && !bValid) return a.addedAt.compareTo(b.addedAt);
    if (!aValid) return 1;
    if (!bValid) return -1;
    final cmp = pa.compareTo(pb);
    if (cmp != 0) return cmp;
    return a.addedAt.compareTo(b.addedAt);
  }

  /// Server with lowest valid target-site ping, or null if none measured.
  static Server? bestTargetPingServer(
    List<Server> servers,
    Map<String, int?> targetPings,
  ) {
    Server? best;
    int? bestMs;
    for (final server in servers) {
      final ms = normalizeUrlTestDelay(targetPings[server.id]);
      if (ms == null || ms <= 0) continue;
      if (bestMs == null || ms < bestMs) {
        bestMs = ms;
        best = server;
      }
    }
    return best;
  }
}
