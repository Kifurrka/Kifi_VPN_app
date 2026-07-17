import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/core/utils/xhttp_transport_extra.dart';

void main() {
  test('maps camelCase extra fields to sing-box camelCase transport keys', () {
    final transport = XhttpTransportExtra.apply(
      {'type': 'xhttp', 'mode': 'stream-one'},
      '{"scMaxEachPostBytes":"1000000","scMinPostsIntervalMs":"30",'
      '"noGRPCHeader":true,"xmux":{"maxConcurrency":4,"cMaxLifetimeMs":300000}}',
    );

    expect(transport['scMaxEachPostBytes'], '1000000');
    expect(transport['scMinPostsIntervalMs'], '30');
    expect(transport['noGRPCHeader'], isTrue);
    // xmux keeps Xray's camelCase tags — the core reads those, not snake_case.
    expect((transport['xmux'] as Map)['maxConcurrency'], 4);
    expect((transport['xmux'] as Map)['cMaxLifetimeMs'], 300000);
  });

  test('maps scMaxConcurrentPosts (Xray alias) to scMaxBufferedPosts', () {
    final transport = XhttpTransportExtra.apply(
      {'type': 'xhttp'},
      '{"scMaxConcurrentPosts":100}',
    );
    expect(transport['scMaxBufferedPosts'], 100);
  });

  test('numeric values are kept as numbers, not coerced to strings', () {
    final transport = XhttpTransportExtra.apply(
      {'type': 'xhttp'},
      '{"scMaxEachPostBytes":1000000,"scMinPostsIntervalMs":30}',
    );
    expect(transport['scMaxEachPostBytes'], 1000000);
    expect(transport['scMinPostsIntervalMs'], 30);
  });

  test('xPaddingBytes string range is passed through', () {
    final transport = XhttpTransportExtra.apply(
      {'type': 'xhttp'},
      '{"xPaddingBytes":"100-1000"}',
    );
    expect(transport['xPaddingBytes'], '100-1000');
  });

  test('noGRPCHeader false is mapped correctly', () {
    final transport = XhttpTransportExtra.apply(
      {'type': 'xhttp'},
      '{"noGRPCHeader":false}',
    );
    expect(transport['noGRPCHeader'], isFalse);
  });

  test('ignores malformed extra JSON', () {
    final transport = XhttpTransportExtra.apply(
      {'type': 'xhttp'},
      'not-json',
    );
    expect(transport.containsKey('scMaxEachPostBytes'), isFalse);
  });

  test('maps downloadSettings server and port', () {
    final transport = XhttpTransportExtra.apply(
      {'type': 'xhttp'},
      '{"scMaxEachPostBytes":1000000,'
      '"downloadSettings":{"address":"cdn.example.com","port":8443,"path":"/dl"}}',
    );

    expect(transport['scMaxEachPostBytes'], 1000000);
    final download = transport['download'] as Map<String, dynamic>;
    expect(download['server'], 'cdn.example.com');
    expect(download['server_port'], 8443);
    expect(download['path'], '/dl');
  });
}
