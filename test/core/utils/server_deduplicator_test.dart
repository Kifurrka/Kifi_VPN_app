import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/core/utils/server_deduplicator.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';

void main() {
  const uuid = '550e8400-e29b-41d4-a716-446655440000';

  Server vlessServer({
    required String id,
    required String address,
    String name = 'Node',
  }) {
    return Server(
      id: id,
      name: name,
      address: address,
      port: 8447,
      uuid: uuid,
      protocol: Server.protocolVless,
      security: 'reality',
    );
  }

  group('ServerDeduplicator', () {
    test('keeps domain when IPv6 twin shares protocol port uuid', () {
      final servers = [
        vlessServer(id: 'ip6', address: '2001:db8::1'),
        vlessServer(id: 'domain', address: 'vpn.example.com'),
      ];

      final deduped = ServerDeduplicator.deduplicateDomainOverIp(servers);

      expect(deduped, hasLength(1));
      expect(deduped.first.address, 'vpn.example.com');
    });

    test('keeps domain when IP twin shares protocol port uuid', () {
      final servers = [
        vlessServer(id: 'ip', address: '88.218.122.81'),
        vlessServer(id: 'domain', address: 'vpn.example.com'),
      ];

      final deduped = ServerDeduplicator.deduplicateDomainOverIp(servers);

      expect(deduped, hasLength(1));
      expect(deduped.first.address, 'vpn.example.com');
    });

    test('keeps both servers when uuid differs', () {
      final servers = [
        vlessServer(id: 'a', address: '88.218.122.81'),
        Server(
          id: 'b',
          name: 'Other',
          address: 'vpn.example.com',
          port: 8447,
          uuid: 'other-uuid',
          protocol: Server.protocolVless,
        ),
      ];

      final deduped = ServerDeduplicator.deduplicateDomainOverIp(servers);

      expect(deduped, hasLength(2));
    });

    test('keeps IP when no domain twin exists', () {
      final servers = [vlessServer(id: 'ip', address: '88.218.122.81')];

      final deduped = ServerDeduplicator.deduplicateDomainOverIp(servers);

      expect(deduped, hasLength(1));
      expect(deduped.first.address, '88.218.122.81');
    });

    test('shouldDeduplicateForSubscription is true for k1f1 hosts', () {
      expect(
        ServerDeduplicator.shouldDeduplicateForSubscription(
          subscriptionUrl: 'https://vpn.k1f1.xyz/sub',
        ),
        isTrue,
      );
      expect(
        ServerDeduplicator.shouldDeduplicateForSubscription(
          subscriptionUrl: 'https://example.com/sub',
          sourceGroup: 'vpn.k1f1.xyz',
        ),
        isTrue,
      );
      expect(
        ServerDeduplicator.shouldDeduplicateForSubscription(
          subscriptionUrl: 'https://provider.net/sub',
          sourceGroup: 'provider.net',
        ),
        isFalse,
      );
    });

    test('configChanged detects security and spiderX', () {
      final a = vlessServer(id: 'a', address: 'host');
      final securityChanged = a.copyWith(security: 'tls');
      final spiderChanged = a.copyWith(spiderX: '/x');

      expect(ServerDeduplicator.configChanged(a, securityChanged), isTrue);
      expect(ServerDeduplicator.configChanged(a, spiderChanged), isTrue);
      expect(ServerDeduplicator.configChanged(a, a), isFalse);
    });

    test('trojan identity uses password not uuid', () {
      final a = Server(
        id: 'a',
        name: 'Trojan',
        address: 'host',
        port: 443,
        uuid: '',
        protocol: Server.protocolTrojan,
        password: 'pass1',
      );
      final b = a.copyWith(id: 'b', password: 'pass2');
      expect(
        ServerDeduplicator.identityKey(a),
        isNot(ServerDeduplicator.identityKey(b)),
      );
    });

    test('findIpDuplicateIds returns stored IP ids with domain reference', () {
      final stored = [
        vlessServer(id: 'stored-ip', address: '88.218.122.81'),
        vlessServer(id: 'stored-domain', address: 'vpn.example.com'),
      ];
      final reference = [vlessServer(id: 'fresh-domain', address: 'vpn.example.com')];

      final ids = ServerDeduplicator.findIpDuplicateIds(stored, reference);

      expect(ids, ['stored-ip']);
    });
  });
}
