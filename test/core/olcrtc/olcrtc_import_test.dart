import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/core/olcrtc/olcrtc_server_mapping.dart';
import 'package:vless_vpn_app/core/utils/proxy_link_parser.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/repositories/server_repository.dart';
import 'package:vless_vpn_app/domain/usecases/add_server_from_link.dart';
import 'package:vless_vpn_app/models/olcrtc_config.dart';

class _FakeServerRepo implements ServerRepository {
  final List<Server> added = [];
  @override
  Future<void> addServer(Server server) async => added.add(server);
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}

void main() {
  const room = '1b4d3c2a-e5f6-7890-abcd-ef1234567890';
  const key =
      'aabbccddeeff00112233445566778899aabbccddeeff00112233445566778899';

  group('OlcrtcConfig ↔ Server mapping', () {
    test('round-trips through Server fields', () {
      const cfg = OlcrtcConfig(
        carrier: 'wbstream',
        transport: 'datachannel',
        roomId: room,
        keyHex: key,
        mimo: 4,
        profileName: 'olcRTC (wbstream · DC)',
      );
      final server = cfg.toServer(id: 'srv-1');
      expect(server.protocol, Server.protocolOlcrtc);
      expect(server.isOlcrtc, isTrue);

      final back = server.toOlcrtcConfig()!;
      expect(back.carrier, cfg.carrier);
      expect(back.transport, cfg.transport);
      expect(back.roomId, cfg.roomId);
      expect(back.keyHex, cfg.keyHex);
      expect(back.mimo, cfg.mimo);
    });

    test('non-olcrtc server maps to null', () {
      final vless = Server(id: 'x', name: 'n', address: 'a', port: 1, uuid: 'u');
      expect(vless.toOlcrtcConfig(), isNull);
    });
  });

  group('AddServerFromLink olcrtc branch', () {
    test('imports olcrtc:// link as an olcRTC server', () async {
      final repo = _FakeServerRepo();
      // ProxyLinkParser is unused for olcrtc links; pass a throwing stub via
      // the real one is unnecessary — olcrtc branch short-circuits first.
      final usecase = AddServerFromLink(repo, _ThrowingProxyParser());

      final server = await usecase
          .call('olcrtc://wbstream?datachannel@$room#$key\$RU / free');

      expect(repo.added.single.id, server.id);
      expect(server.isOlcrtc, isTrue);
      final cfg = server.toOlcrtcConfig()!;
      expect(cfg.transport, 'datachannel');
      expect(cfg.roomId, room);
      expect(cfg.profileName, 'RU / free');
    });
  });
}

// Ensures the olcrtc branch does not touch the generic proxy parser.
class _ThrowingProxyParser implements ProxyLinkParser {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('proxy parser must not be called for olcrtc links');
}
