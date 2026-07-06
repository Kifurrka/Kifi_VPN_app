import 'package:mocktail/mocktail.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/utils/proxy_head_pinger.dart';
import 'package:vless_vpn_app/core/utils/server_latency_tester.dart';
import 'package:vless_vpn_app/core/utils/singbox_config_builder.dart';
import 'package:vless_vpn_app/domain/entities/dev_settings.dart';
import 'package:vless_vpn_app/domain/entities/ping_target.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/repositories/ephemeral_proxy_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/core/utils/server_pinger.dart';

class MockServerPinger extends Mock implements ServerPinger {}

class MockEphemeralProxyRepository extends Mock
    implements EphemeralProxyRepository {}

class MockSingBoxConfigBuilder extends Mock implements SingBoxConfigBuilder {}

class MockProxyHeadPinger extends Mock implements ProxyHeadPinger {}

void main() {
  late MockServerPinger mockPinger;
  late MockEphemeralProxyRepository mockRepo;
  late MockSingBoxConfigBuilder mockBuilder;
  late MockProxyHeadPinger mockHeadPinger;
  late ServerLatencyTester tester;

  final server = Server(
    id: 's1',
    name: 'Test',
    address: 'host.com',
    port: 443,
    uuid: 'uuid',
  );

  final deadServer = Server(
    id: 'dead',
    name: 'Dead',
    address: 'dead.com',
    port: 443,
    uuid: 'uuid-dead',
  );

  final vkProxy = Server(
    id: AppConstants.vkTurnProxyServerId,
    name: 'VK',
    address: '127.0.0.1',
    port: 9000,
    uuid: '',
    protocol: Server.protocolVkTurnProxy,
  );

  setUpAll(() {
    registerFallbackValue(const Duration(seconds: 30));
    registerFallbackValue(<Server>[]);
    registerFallbackValue(DevSettings.defaults);
    registerFallbackValue(Uri.parse('http://cp.cloudflare.com/generate_204'));
    registerFallbackValue(server);
  });

  setUp(() {
    mockPinger = MockServerPinger();
    mockRepo = MockEphemeralProxyRepository();
    mockBuilder = MockSingBoxConfigBuilder();
    mockHeadPinger = MockProxyHeadPinger();

    when(() => mockRepo.applyConfig(configJson: any(named: 'configJson')))
        .thenAnswer((_) async {});
    when(() => mockRepo.stop()).thenAnswer((_) async {});
    when(() => mockBuilder.buildSingleOutboundProbeConfig(any()))
        .thenReturn('{}');
    when(
      () => mockHeadPinger.probeDelayMs(
        testUrl: any(named: 'testUrl'),
        timeout: any(named: 'timeout'),
        proxyPort: any(named: 'proxyPort'),
      ),
    ).thenAnswer((_) async => 120);
    when(
      () => mockBuilder.buildBatchUrlTestProbeConfig(
        any(),
        testUrl: any(named: 'testUrl'),
        allowXhttp: any(named: 'allowXhttp'),
      ),
    ).thenReturn('{}');
    when(
      () => mockRepo.measureAllUrlTestDelays(
        groupTag: any(named: 'groupTag'),
        outboundTags: any(named: 'outboundTags'),
        timeout: any(named: 'timeout'),
        onTagResult: any(named: 'onTagResult'),
        isCancelled: any(named: 'isCancelled'),
      ),
    ).thenAnswer((invocation) async {
      final onTagResult = invocation.namedArguments[#onTagResult]
          as void Function(String, int?)?;
      final tags =
          invocation.namedArguments[#outboundTags] as List<String>;
      for (final tag in tags) {
        onTagResult?.call(tag, tag.contains('dead') ? null : 120);
      }
      return {
        for (final tag in tags) tag: tag.contains('dead') ? null : 120,
      };
    });
    when(
      () => mockPinger.pingAll(
        any(),
        onResult: any(named: 'onResult'),
        isCancelled: any(named: 'isCancelled'),
      ),
    ).thenAnswer((invocation) async {
      final servers = invocation.positionalArguments[0] as List<Server>;
      final onResult = invocation.namedArguments[#onResult]
          as void Function(String, int?)?;
      final results = <String, int?>{};
      for (final s in servers) {
        final latency = s.id == 'dead' ? null : 42;
        results[s.id] = latency;
        onResult?.call(s.id, latency);
      }
      return results;
    });

    tester = ServerLatencyTester(
      mockPinger,
      mockRepo,
      mockBuilder,
      mockHeadPinger,
    );
  });

  test('uses batch urltest with pingTarget testUrl', () async {
    await tester.pingAll(
      [server],
      PingTarget.google,
      devSettings: DevSettings.defaults,
    );

    verify(
      () => mockBuilder.buildBatchUrlTestProbeConfig(
        [server],
        testUrl: PingTarget.google.testUrl,
        allowXhttp: false,
      ),
    ).called(1);
    verify(
      () => mockRepo.measureAllUrlTestDelays(
        groupTag: SingBoxConfigBuilder.urlTestGroupTag,
        outboundTags: ['node-s1'],
        timeout: any(named: 'timeout'),
        onTagResult: any(named: 'onTagResult'),
        isCancelled: any(named: 'isCancelled'),
      ),
    ).called(1);
  });

  test('urltests all servers including dead TCP', () async {
    final result = await tester.pingAll(
      [server, deadServer],
      PingTarget.telegram,
      devSettings: DevSettings.defaults.copyWith(pingNodeEnabled: true),
    );

    expect(result.nodePings['s1'], 42);
    expect(result.nodePings['dead'], isNull);
    expect(result.targetPings['s1'], 120);
    expect(result.targetPings['dead'], 120);

    verify(
      () => mockBuilder.buildBatchUrlTestProbeConfig(
        [server, deadServer],
        testUrl: any(named: 'testUrl'),
      ),
    ).called(1);
  });

  test('HEAD fallback runs when batch urltest returns null', () async {
    when(
      () => mockRepo.measureAllUrlTestDelays(
        groupTag: any(named: 'groupTag'),
        outboundTags: any(named: 'outboundTags'),
        timeout: any(named: 'timeout'),
        onTagResult: any(named: 'onTagResult'),
        isCancelled: any(named: 'isCancelled'),
      ),
    ).thenAnswer((invocation) async {
      final onTagResult = invocation.namedArguments[#onTagResult]
          as void Function(String, int?)?;
      onTagResult?.call('node-dead', null);
      return {'node-dead': null};
    });
    when(
      () => mockHeadPinger.probeDelayMs(
        testUrl: any(named: 'testUrl'),
        timeout: any(named: 'timeout'),
        proxyPort: any(named: 'proxyPort'),
      ),
    ).thenAnswer((_) async => 99);

    final result = await tester.pingAll(
      [deadServer],
      PingTarget.telegram,
      devSettings: DevSettings.defaults.copyWith(pingNodeEnabled: false),
    );

    expect(result.targetPings['dead'], 99);
    verify(() => mockBuilder.buildSingleOutboundProbeConfig(deadServer)).called(1);
    verify(
      () => mockHeadPinger.probeDelayMs(
        testUrl: Uri.parse(PingTarget.telegram.testUrl),
        timeout: any(named: 'timeout'),
        proxyPort: any(named: 'proxyPort'),
      ),
    ).called(1);
  });

  test('skips vk_turn_proxy entirely', () async {
    final result = await tester.pingAll(
      [server, vkProxy],
      PingTarget.telegram,
      devSettings: DevSettings.defaults.copyWith(pingNodeEnabled: true),
    );

    expect(result.nodePings.containsKey(vkProxy.id), isFalse);
    expect(result.targetPings.containsKey(vkProxy.id), isFalse);
    verify(
      () => mockBuilder.buildBatchUrlTestProbeConfig(
        [server],
        testUrl: any(named: 'testUrl'),
      ),
    ).called(1);
    verify(
      () => mockPinger.pingAll(
        [server],
        onResult: any(named: 'onResult'),
        isCancelled: any(named: 'isCancelled'),
      ),
    ).called(1);
  });

  test('includes hysteria2 in batch urltest without TCP ping', () async {
    final hy2 = Server(
      id: 'hy2',
      name: 'Hy2',
      address: 'hy2.host',
      port: 443,
      uuid: '',
      protocol: Server.protocolHysteria2,
      password: 'pw',
    );

    when(
      () => mockRepo.measureAllUrlTestDelays(
        groupTag: any(named: 'groupTag'),
        outboundTags: any(named: 'outboundTags'),
        timeout: any(named: 'timeout'),
        onTagResult: any(named: 'onTagResult'),
        isCancelled: any(named: 'isCancelled'),
      ),
    ).thenAnswer((invocation) async {
      final onTagResult = invocation.namedArguments[#onTagResult]
          as void Function(String, int?)?;
      onTagResult?.call('node-hy2', 88);
      return {'node-hy2': 88};
    });

    final result = await tester.pingAll(
      [hy2],
      PingTarget.telegram,
      devSettings: DevSettings.defaults,
    );

    expect(result.nodePings['hy2'], isNull);
    expect(result.targetPings['hy2'], 88);
    verifyNever(
      () => mockPinger.pingAll(
        any(),
        onResult: any(named: 'onResult'),
        isCancelled: any(named: 'isCancelled'),
      ),
    );
    verify(
      () => mockBuilder.buildBatchUrlTestProbeConfig(
        [hy2],
        testUrl: any(named: 'testUrl'),
      ),
    ).called(1);
  });

  test('xhttp batch urltest success skips HEAD probe', () async {
    final xhttp = Server(
      id: 'xhttp-1',
      name: 'XHTTP',
      address: 'xhttp.host',
      port: 443,
      uuid: 'uuid-xhttp',
      security: 'reality',
      network: 'xhttp',
      wsPath: '/api',
      publicKey: 'pk',
    );

    when(
      () => mockRepo.measureAllUrlTestDelays(
        groupTag: any(named: 'groupTag'),
        outboundTags: any(named: 'outboundTags'),
        timeout: any(named: 'timeout'),
        onTagResult: any(named: 'onTagResult'),
        isCancelled: any(named: 'isCancelled'),
      ),
    ).thenAnswer((invocation) async {
      final onTagResult = invocation.namedArguments[#onTagResult]
          as void Function(String, int?)?;
      onTagResult?.call('node-xhttp-1', 77);
      return {'node-xhttp-1': 77};
    });

    final result = await tester.pingAll(
      [xhttp],
      PingTarget.telegram,
      devSettings: DevSettings.defaults,
    );

    expect(result.targetPings['xhttp-1'], 77);
    verifyNever(() => mockBuilder.buildSingleOutboundProbeConfig(xhttp));
    verifyNever(
      () => mockHeadPinger.probeDelayMs(
        testUrl: any(named: 'testUrl'),
        timeout: any(named: 'timeout'),
        proxyPort: any(named: 'proxyPort'),
      ),
    );
  });

  test('uses batch urltest pilot for vless xhttp then HEAD fallback', () async {
    final xhttp = Server(
      id: 'xhttp-1',
      name: 'XHTTP',
      address: 'xhttp.host',
      port: 443,
      uuid: 'uuid-xhttp',
      security: 'reality',
      network: 'xhttp',
      wsPath: '/api',
      publicKey: 'pk',
    );

    when(
      () => mockRepo.measureAllUrlTestDelays(
        groupTag: any(named: 'groupTag'),
        outboundTags: any(named: 'outboundTags'),
        timeout: any(named: 'timeout'),
        onTagResult: any(named: 'onTagResult'),
        isCancelled: any(named: 'isCancelled'),
      ),
    ).thenAnswer((invocation) async {
      final onTagResult = invocation.namedArguments[#onTagResult]
          as void Function(String, int?)?;
      onTagResult?.call('node-xhttp-1', null);
      return {'node-xhttp-1': null};
    });

    final result = await tester.pingAll(
      [xhttp],
      PingTarget.telegram,
      devSettings: DevSettings.defaults,
    );

    expect(result.targetPings['xhttp-1'], 120);
    verify(
      () => mockBuilder.buildBatchUrlTestProbeConfig(
        [xhttp],
        testUrl: PingTarget.telegram.testUrl,
        allowXhttp: true,
      ),
    ).called(1);
    verify(() => mockBuilder.buildSingleOutboundProbeConfig(xhttp)).called(1);
    verify(
      () => mockHeadPinger.probeDelayMs(
        testUrl: Uri.parse(PingTarget.telegram.testUrl),
        timeout: any(named: 'timeout'),
        proxyPort: any(named: 'proxyPort'),
      ),
    ).called(1);
  });

  test('xhttp HEAD runs before batch fallback when mixed with dead TCP', () async {
    final xhttp = Server(
      id: 'xhttp-1',
      name: 'XHTTP',
      address: 'xhttp.host',
      port: 443,
      uuid: 'uuid-xhttp',
      security: 'reality',
      network: 'xhttp',
      wsPath: '/api',
      publicKey: 'pk',
    );

    final callOrder = <String>[];

    when(
      () => mockBuilder.buildBatchUrlTestProbeConfig(
        any(),
        testUrl: any(named: 'testUrl'),
        allowXhttp: any(named: 'allowXhttp'),
      ),
    ).thenAnswer((invocation) {
      final allowXhttp = invocation.namedArguments[#allowXhttp] as bool;
      final servers = invocation.positionalArguments[0] as List<Server>;
      callOrder.add(
        allowXhttp
            ? 'xhttp-batch:${servers.map((s) => s.id).join(',')}'
            : 'batch:${servers.map((s) => s.id).join(',')}',
      );
      return '{}';
    });

    when(() => mockBuilder.buildSingleOutboundProbeConfig(any())).thenAnswer(
      (invocation) {
        final server = invocation.positionalArguments[0] as Server;
        callOrder.add('head:${server.id}');
        return '{}';
      },
    );

    when(
      () => mockRepo.measureAllUrlTestDelays(
        groupTag: any(named: 'groupTag'),
        outboundTags: any(named: 'outboundTags'),
        timeout: any(named: 'timeout'),
        onTagResult: any(named: 'onTagResult'),
        isCancelled: any(named: 'isCancelled'),
      ),
    ).thenAnswer((invocation) async {
      final onTagResult = invocation.namedArguments[#onTagResult]
          as void Function(String, int?)?;
      final tags =
          invocation.namedArguments[#outboundTags] as List<String>;
      for (final tag in tags) {
        onTagResult?.call(tag, tag.contains('dead') ? null : 120);
      }
      return {for (final tag in tags) tag: tag.contains('dead') ? null : 120};
    });

    when(
      () => mockHeadPinger.probeDelayMs(
        testUrl: any(named: 'testUrl'),
        timeout: any(named: 'timeout'),
        proxyPort: any(named: 'proxyPort'),
      ),
    ).thenAnswer((invocation) async {
      callOrder.add('probe');
      return 55;
    });

    await tester.pingAll(
      [server, deadServer, xhttp],
      PingTarget.telegram,
      devSettings: DevSettings.defaults.copyWith(pingNodeEnabled: false),
    );

    final headDeadIndex = callOrder.indexOf('head:dead');
    final headXhttpIndex = callOrder.indexOf('head:xhttp-1');
    expect(headXhttpIndex, greaterThan(-1));
    expect(headDeadIndex, greaterThan(-1));
    expect(headXhttpIndex, lessThan(headDeadIndex));
  });

  test('stops when isCancelled returns true before urltest', () async {
    final result = await tester.pingAll(
      [server],
      PingTarget.telegram,
      devSettings: DevSettings.defaults.copyWith(pingNodeEnabled: true),
      isCancelled: () => true,
    );

    expect(result.nodePings['s1'], 42);
    expect(result.targetPings, isEmpty);
    verifyNever(
      () => mockRepo.applyConfig(configJson: any(named: 'configJson')),
    );
  });

  test('skips TCP ping when pingNodeEnabled is false', () async {
    final result = await tester.pingAll(
      [server],
      PingTarget.telegram,
      devSettings: DevSettings.defaults.copyWith(pingNodeEnabled: false),
    );

    expect(result.nodePings, isEmpty);
    expect(result.targetPings['s1'], 120);
    verifyNever(
      () => mockPinger.pingAll(
        any(),
        onResult: any(named: 'onResult'),
        isCancelled: any(named: 'isCancelled'),
      ),
    );
  });

  test('batchUrlTestTimeout scales down for small chunks', () {
    const configured = Duration(seconds: 30);
    expect(
      ServerLatencyTester.batchUrlTestTimeout(1, configured).inSeconds,
      8,
    );
    expect(
      ServerLatencyTester.batchUrlTestTimeout(1, configured, hasQuic: true)
          .inSeconds,
      12,
    );
    expect(
      ServerLatencyTester.batchUrlTestTimeout(50, configured).inSeconds,
      14,
    );
    expect(
      ServerLatencyTester.batchUrlTestTimeout(200, configured).inSeconds,
      30,
    );
  });

  test('calls stop once after all batch chunks', () async {
    final servers = List.generate(
      55,
      (i) => Server(
        id: 's$i',
        name: 'S$i',
        address: 'host$i.com',
        port: 443,
        uuid: 'uuid-$i',
      ),
    );

    await tester.pingAll(
      servers,
      PingTarget.telegram,
      devSettings: DevSettings.defaults,
    );

    verify(() => mockRepo.stop()).called(1);
    verify(
      () => mockBuilder.buildBatchUrlTestProbeConfig(
        any(),
        testUrl: any(named: 'testUrl'),
      ),
    ).called(2);
  });
}
