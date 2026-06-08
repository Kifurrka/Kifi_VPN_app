import 'package:mocktail/mocktail.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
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

void main() {
  late MockServerPinger mockPinger;
  late MockEphemeralProxyRepository mockRepo;
  late MockSingBoxConfigBuilder mockBuilder;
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

  setUpAll(() {
    registerFallbackValue(const Duration(seconds: 30));
    registerFallbackValue(<Server>[]);
    registerFallbackValue(DevSettings.defaults);
  });

  setUp(() {
    mockPinger = MockServerPinger();
    mockRepo = MockEphemeralProxyRepository();
    mockBuilder = MockSingBoxConfigBuilder();

    when(() => mockRepo.applyConfig(configJson: any(named: 'configJson')))
        .thenAnswer((_) async {});
    when(() => mockRepo.stop()).thenAnswer((_) async {});
    when(
      () => mockRepo.measureAllUrlTestDelays(
        groupTag: any(named: 'groupTag'),
        outboundTags: any(named: 'outboundTags'),
        timeout: any(named: 'timeout'),
      ),
    ).thenAnswer((_) async => {'node-s1': 120});
    when(
      () => mockBuilder.buildBatchUrlTestProbeConfig(
        any(),
        testUrl: any(named: 'testUrl'),
      ),
    ).thenReturn('{}');
    when(
      () => mockPinger.pingAll(any(), onResult: any(named: 'onResult')),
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

    tester = ServerLatencyTester(mockPinger, mockRepo, mockBuilder);
  });

  test('runs batch urltest only for alive TCP nodes', () async {
    final result = await tester.pingAll(
      [server, deadServer],
      PingTarget.telegram,
      devSettings: DevSettings.defaults,
    );

    expect(result.nodePings['s1'], 42);
    expect(result.nodePings['dead'], isNull);
    expect(result.targetPings['s1'], 120);
    expect(result.targetPings['dead'], isNull);

    verify(
      () => mockBuilder.buildBatchUrlTestProbeConfig(
        [server],
        testUrl: any(named: 'testUrl'),
      ),
    ).called(1);
    verify(
      () => mockRepo.measureAllUrlTestDelays(
        groupTag: AppConstants.urlTestGroupTag,
        outboundTags: ['node-s1'],
        timeout: any(named: 'timeout'),
      ),
    ).called(1);
    verify(() => mockRepo.stop()).called(1);
  });

  test('skips ephemeral when all TCP pings fail', () async {
    when(
      () => mockPinger.pingAll(any(), onResult: any(named: 'onResult')),
    ).thenAnswer((invocation) async {
      final onResult = invocation.namedArguments[#onResult]
          as void Function(String, int?)?;
      onResult?.call('s1', null);
      return <String, int?>{'s1': null};
    });

    final result = await tester.pingAll(
      [server],
      PingTarget.telegram,
      devSettings: DevSettings.defaults,
    );

    expect(result.targetPings['s1'], isNull);
    verifyNever(
      () => mockRepo.applyConfig(configJson: any(named: 'configJson')),
    );
  });

  test('stops when isCancelled returns true after TCP', () async {
    final result = await tester.pingAll(
      [server],
      PingTarget.telegram,
      devSettings: DevSettings.defaults,
      isCancelled: () => true,
    );

    expect(result.nodePings['s1'], 42);
    expect(result.targetPings, isEmpty);
    verifyNever(
      () => mockRepo.applyConfig(configJson: any(named: 'configJson')),
    );
  });
}
