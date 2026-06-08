import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/core/utils/server_grouper.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';

Server _server(String id, {String sourceGroup = 'direct'}) => Server(
      id: id,
      name: id,
      address: '1.2.3.4',
      port: 443,
      uuid: 'uuid-$id',
      sourceGroup: sourceGroup,
    );

void main() {
  group('ServerGrouper', () {
    test('sorts subscription groups by saved order', () {
      final servers = [
        _server('a', sourceGroup: 'alpha.host'),
        _server('b', sourceGroup: 'beta.host'),
        _server('c', sourceGroup: 'gamma.host'),
      ];

      final groups = ServerGrouper.group(
        servers,
        groupOrder: ['gamma.host', 'alpha.host'],
      );

      expect(groups.map((g) => g.id).toList(), [
        'gamma.host',
        'alpha.host',
        'beta.host',
      ]);
    });

    test('keeps direct links group last', () {
      final servers = [
        _server('sub', sourceGroup: 'sub.host'),
        _server('dir'),
      ];

      final groups = ServerGrouper.group(
        servers,
        groupOrder: ['sub.host'],
      );

      expect(groups.last.id, 'direct');
    });
  });
}
