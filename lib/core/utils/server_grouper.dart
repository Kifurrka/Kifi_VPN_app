import 'package:vless_vpn_app/domain/entities/server.dart';

class ServerGroup {
  final String id;
  final String title;
  final String? subtitle;
  final List<Server> servers;

  const ServerGroup({
    required this.id,
    required this.title,
    this.subtitle,
    required this.servers,
  });
}

class ServerGrouper {
  ServerGrouper._();

  static List<ServerGroup> group(
    List<Server> servers, {
    List<String> groupOrder = const [],
  }) {
    if (servers.isEmpty) return [];

    final buckets = <String, List<Server>>{};
    for (final server in servers) {
      final key = server.sourceGroup.isEmpty ? 'direct' : server.sourceGroup;
      buckets.putIfAbsent(key, () => []).add(server);
    }

    final groups = buckets.entries.map((entry) {
      final id = entry.key;
      final items = entry.value;
      if (id == 'direct') {
        return ServerGroup(
          id: id,
          title: 'DIRECT LINKS',
          subtitle: '${items.length} server${items.length == 1 ? '' : 's'}',
          servers: items,
        );
      }
      return ServerGroup(
        id: id,
        title: 'SUBSCRIPTION',
        subtitle: id,
        servers: items,
      );
    }).toList();

    groups.sort((a, b) => _compareGroupOrder(a, b, groupOrder));

    return groups;
  }

  static int _compareGroupOrder(
    ServerGroup a,
    ServerGroup b,
    List<String> groupOrder,
  ) {
    if (a.id == 'direct') return 1;
    if (b.id == 'direct') return -1;

    final ai = groupOrder.indexOf(a.id);
    final bi = groupOrder.indexOf(b.id);
    if (ai >= 0 && bi >= 0) return ai.compareTo(bi);
    if (ai >= 0) return -1;
    if (bi >= 0) return 1;

    return (a.subtitle ?? a.id).compareTo(b.subtitle ?? b.id);
  }

  static String subscriptionGroupKey(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return 'subscription';
    return uri.host;
  }
}
