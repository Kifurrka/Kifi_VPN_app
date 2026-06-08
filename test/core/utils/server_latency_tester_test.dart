import 'package:mocktail/mocktail.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/utils/server_latency_tester.dart';
import 'package:vless_vpn_app/core/utils/singbox_config_builder.dart';
import 'package:vless_vpn_app/domain/entities/connection_settings.dart';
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

  setUpAll(() {
    registerFallbackValue(const Duration(seconds: 30));
    registerFallbackValue(<Server>[]);
    registerFallbackValue(const ConnectionSettings());
    registerFallbackValue(DevSettings.defaults);
  });

  setUp(() {
    mockPinger = MockServerPinger();
    mockRepo = MockEphemeralProxyRepository();
    mockBuilder = MockSingBoxConfigBuilder();

    when(() => mockRepo.isVpnActive).thenAnswer((_) async => false);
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
        connectionSettings: any(named: 'connectionSettings'),
      ),
    ).thenReturn('{}');
    when(
      () => mockPinger.pingAll(any(), onResult: any(named: 'onResult')),
    ).thenAnswer((invocation) async {
      final onResult = invocation.namedArguments[#onResult]
          as void Function(String, int?)?;
      onResult?.call('s1', 42);
      return <String, int?>{'s1': 42};
    });

    tester = ServerLatencyTester(mockPinger, mockRepo, mockBuilder);
  });

  test('runs one applyConfig, one measureAllUrlTestDelays, one stop', () async {
    final result = await tester.pingAll(
      [server],
      PingTarget.telegram,
      connectionSettings: const ConnectionSettings(),
      devSettings: DevSettings.defaults,
    );

    expect(result.nodePings['s1'], 42);
    expect(result.targetPings['s1'], 120);
    expect(result.targetSkippedDueToVpn, isFalse);

    verify(() => mockRepo.applyConfig(configJson: any(named: 'configJson')))
        .called(1);
    verify(
      () => mockRepo.measureAllUrlTestDelays(
        groupTag: AppConstants.urlTestGroupTag,
        outboundTags: ['node-s1'],
        timeout: any(named: 'timeout'),
      ),
    ).called(1);
    verify(() => mockRepo.stop()).called(1);
  });

  test('skips target batch when VPN is active', () async {
    when(() => mockRepo.isVpnActive).thenAnswer((_) async => true);

    final result = await tester.pingAll(
      [server],
      PingTarget.telegram,
      connectionSettings: const ConnectionSettings(),
      devSettings: DevSettings.defaults,
    );

    expect(result.nodePings['s1'], 42);
    expect(result.targetPings, isEmpty);
    expect(result.targetSkippedDueToVpn, isTrue);
    verifyNever(
      () => mockRepo.applyConfig(configJson: any(named: 'configJson')),
    );
  });
}
