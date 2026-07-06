import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/core/utils/server_sorter.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/entities/server_sort_mode.dart';

Server _server({
  required String id,
  required String group,
  DateTime? addedAt,
}) {
  return Server(
    id: id,
    name: id,
    address: '1.2.3.4',
    port: 443,
    uuid: 'uuid-$id',
    sourceGroup: group,
    addedAt: addedAt ?? DateTime(2026, 1, 1),
  );
}

void main() {
  group('ServerSorter', () {
    test('subscription order sorts by addedAt ascending within group', () {
      final servers = [
        _server(id: 'b', group: 'sub', addedAt: DateTime(2026, 1, 2)),
        _server(id: 'a', group: 'sub', addedAt: DateTime(2026, 1, 1)),
        _server(id: 'd', group: 'direct', addedAt: DateTime(2026, 1, 3)),
      ];

      final sorted = ServerSorter.sortWithinGroups(
        servers,
        ServerSortMode.subscriptionOrder,
        nodePings: const {},
        targetPings: const {},
      );

      expect(sorted.map((s) => s.id).toList(), ['a', 'b', 'd']);
    });

    test('target ping puts unreachable last within group', () {
      final servers = [
        _server(id: 'slow', group: 'sub'),
        _server(id: 'fast', group: 'sub'),
      ];
      final sorted = ServerSorter.sortWithinGroups(
        servers,
        ServerSortMode.targetPing,
        nodePings: const {},
        targetPings: {'slow': 200, 'fast': 50},
      );
      expect(sorted.map((s) => s.id).toList(), ['fast', 'slow']);
    });

    test('bestTargetPingServer ignores 65535 sentinel', () {
      final servers = [
        _server(id: 'a', group: 'sub'),
        _server(id: 'b', group: 'sub'),
      ];
      final best = ServerSorter.bestTargetPingServer(
        servers,
        {'a': 65535, 'b': 80},
      );
      expect(best?.id, 'b');
    });

    test('bestTargetPingServer picks minimum valid target ping', () {
      final servers = [
        _server(id: 'a', group: 'sub'),
        _server(id: 'b', group: 'sub'),
      ];
      final best = ServerSorter.bestTargetPingServer(
        servers,
        {'a': 120, 'b': 80, 'missing': 40},
      );
      expect(best?.id, 'b');
    });
  });
}
