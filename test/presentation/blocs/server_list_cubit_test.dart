import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:vless_vpn_app/core/utils/deep_link_service.dart';
import 'package:vless_vpn_app/core/utils/server_latency_tester.dart';
import 'package:vless_vpn_app/domain/entities/dev_settings.dart';
import 'package:vless_vpn_app/domain/entities/ping_target.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/entities/split_tunnel_rule.dart';
import 'package:vless_vpn_app/domain/entities/vpn_status.dart';
import 'package:vless_vpn_app/domain/repositories/ephemeral_proxy_repository.dart';
import 'package:vless_vpn_app/domain/repositories/server_repository.dart';
import 'package:vless_vpn_app/domain/usecases/add_server_from_link.dart';
import 'package:vless_vpn_app/domain/usecases/add_servers_from_subscription.dart';
import 'package:vless_vpn_app/core/services/vpn_command_gateway.dart';
import 'package:vless_vpn_app/domain/usecases/delete_server.dart';
import 'package:vless_vpn_app/domain/usecases/get_dev_settings.dart';
import 'package:vless_vpn_app/domain/usecases/get_servers.dart';
import 'package:vless_vpn_app/domain/usecases/get_split_tunnel_config.dart';
import 'package:vless_vpn_app/domain/usecases/get_vpn_status.dart';
import 'package:vless_vpn_app/domain/usecases/set_dev_settings.dart';
import 'package:vless_vpn_app/domain/usecases/update_subscription.dart';
import 'package:vless_vpn_app/presentation/blocs/server_list/server_list_cubit.dart';

class MockGetServers extends Mock implements GetServers {}
class MockAddServerFromLink extends Mock implements AddServerFromLink {}
class MockAddServersFromSubscription extends Mock implements AddServersFromSubscription {}
class MockDeleteServer extends Mock implements DeleteServer {}
class MockUpdateSubscription extends Mock implements UpdateSubscription {}
class MockServerRepository extends Mock implements ServerRepository {}
class MockServerLatencyTester extends Mock implements ServerLatencyTester {}
class MockGetDevSettings extends Mock implements GetDevSettings {}
class MockSetDevSettings extends Mock implements SetDevSettings {}
class MockVpnCommandGateway extends Mock implements VpnCommandGateway {}
class MockGetVpnStatus extends Mock implements GetVpnStatus {}
class MockGetSplitTunnelConfig extends Mock implements GetSplitTunnelConfig {}
class MockEphemeralProxyRepository extends Mock
    implements EphemeralProxyRepository {}

void main() {
  late MockGetServers mockGetServers;
  late MockAddServerFromLink mockAddServerFromLink;
  late MockAddServersFromSubscription mockAddServersFromSubscription;
  late MockDeleteServer mockDeleteServer;
  late MockUpdateSubscription mockUpdateSubscription;
  late MockServerRepository mockRepo;
  late MockServerLatencyTester mockLatencyTester;
  late MockGetDevSettings mockGetDevSettings;
  late MockSetDevSettings mockSetDevSettings;
  late MockVpnCommandGateway mockVpnCommandGateway;
  late MockGetVpnStatus mockGetVpnStatus;
  late MockGetSplitTunnelConfig mockGetSplitTunnelConfig;
  late MockEphemeralProxyRepository mockEphemeralProxy;

  final testServer = Server(
    id: 'id-1',
    name: 'Test',
    address: 'host.com',
    port: 443,
    uuid: 'uuid-1',
  );

  final testServerB = Server(
    id: 'id-2',
    name: 'Test B',
    address: 'other.host.com',
    port: 443,
    uuid: 'uuid-2',
  );

  setUpAll(() {
    registerFallbackValue(testServer);
    registerFallbackValue(testServerB);
    registerFallbackValue(PingTarget.telegram);
    registerFallbackValue(<Server>[]);
    registerFallbackValue(DevSettings.defaults);
    registerFallbackValue(const SplitTunnelConfig());
    registerFallbackValue(
      PingCacheSnapshot(
        measuredAt: DateTime(2026, 6, 9),
        nodePings: const {'id-1': 10},
        targetPings: const {'id-1': 20},
        pingTarget: PingTarget.telegram,
      ),
    );
  });

  setUp(() {
    mockGetServers = MockGetServers();
    mockAddServerFromLink = MockAddServerFromLink();
    mockAddServersFromSubscription = MockAddServersFromSubscription();
    mockDeleteServer = MockDeleteServer();
    mockUpdateSubscription = MockUpdateSubscription();
    mockRepo = MockServerRepository();
    mockLatencyTester = MockServerLatencyTester();
    mockGetDevSettings = MockGetDevSettings();
    mockSetDevSettings = MockSetDevSettings();
    mockVpnCommandGateway = MockVpnCommandGateway();
    mockGetVpnStatus = MockGetVpnStatus();
    mockGetSplitTunnelConfig = MockGetSplitTunnelConfig();
    mockEphemeralProxy = MockEphemeralProxyRepository();

    when(() => mockGetDevSettings()).thenAnswer(
      (_) async => DevSettings.defaults.copyWith(pingCacheTtlMin: 0),
    );
    when(() => mockSetDevSettings(any())).thenAnswer((_) async {});
    when(() => mockRepo.getPingCache()).thenAnswer((_) async => null);
    when(() => mockRepo.savePingCache(any())).thenAnswer((_) async {});
    when(() => mockRepo.clearPingCache()).thenAnswer((_) async {});
    when(() => mockRepo.getLastRecommendedServerId())
        .thenAnswer((_) async => null);
    when(() => mockRepo.setLastRecommendedServerId(any()))
        .thenAnswer((_) async {});
    when(() => mockVpnCommandGateway.disconnect()).thenAnswer((_) async {});
    when(() => mockVpnCommandGateway.connect(any(), any()))
        .thenAnswer((_) async {});
    when(() => mockGetVpnStatus())
        .thenAnswer((_) async => VpnStatus.initial);
    when(() => mockGetSplitTunnelConfig())
        .thenAnswer((_) async => const SplitTunnelConfig());
    when(() => mockEphemeralProxy.stop()).thenAnswer((_) async {});
    when(() => mockRepo.getSubscriptionGroupOrder())
        .thenAnswer((_) async => []);
    when(() => mockRepo.saveSubscriptionGroupOrder(any()))
        .thenAnswer((_) async {});
    when(() => mockRepo.getAccountOwnedGroupIds())
        .thenAnswer((_) async => []);
    when(() => mockRepo.saveAccountOwnedGroupIds(any()))
        .thenAnswer((_) async {});
  });

  ServerListCubit buildCubit() => ServerListCubit(
        getServers: mockGetServers,
        addServerFromLink: mockAddServerFromLink,
        addServersFromSubscription: mockAddServersFromSubscription,
        deleteServer: mockDeleteServer,
        updateSubscription: mockUpdateSubscription,
        serverRepository: mockRepo,
        deepLinkService: DeepLinkService(),
        latencyTester: mockLatencyTester,
        getDevSettings: mockGetDevSettings,
        setDevSettings: mockSetDevSettings,
        vpnCommandGateway: mockVpnCommandGateway,
        getVpnStatus: mockGetVpnStatus,
        getSplitTunnelConfig: mockGetSplitTunnelConfig,
        ephemeralProxy: mockEphemeralProxy,
      );

  group('ServerListCubit.loadServers', () {
    blocTest<ServerListCubit, ServerListState>(
      'emits [Loading, Loaded] when servers load successfully',
      build: () {
        when(() => mockGetServers()).thenAnswer((_) async => [testServer]);
        when(() => mockRepo.getSelectedServerId()).thenAnswer((_) async => null);
        return buildCubit();
      },
      act: (cubit) => cubit.loadServers(),
      expect: () => [
        isA<ServerListLoading>(),
        isA<ServerListLoaded>(),
      ],
    );

    blocTest<ServerListCubit, ServerListState>(
      'emits [Loading, Error] when getServers throws',
      build: () {
        when(() => mockGetServers()).thenThrow(Exception('DB error'));
        return buildCubit();
      },
      act: (cubit) => cubit.loadServers(),
      expect: () => [
        isA<ServerListLoading>(),
        isA<ServerListError>(),
      ],
    );

    blocTest<ServerListCubit, ServerListState>(
      'sanitizes 65535 sentinel from ping cache on load',
      build: () {
        when(() => mockGetServers()).thenAnswer((_) async => [testServer]);
        when(() => mockRepo.getSelectedServerId()).thenAnswer((_) async => null);
        when(() => mockRepo.getPingCache()).thenAnswer(
          (_) async => PingCacheSnapshot(
            measuredAt: DateTime.now(),
            nodePings: const {'id-1': 42},
            targetPings: const {'id-1': 65535},
            pingTarget: PingTarget.telegram,
          ),
        );
        return buildCubit();
      },
      act: (cubit) => cubit.loadServers(),
      verify: (cubit) {
        final state = cubit.state as ServerListLoaded;
        expect(state.pings['id-1'], 42);
        expect(state.targetSitePings['id-1'], isNull);
      },
    );

    blocTest<ServerListCubit, ServerListState>(
      'restores fresh ping cache without auto ping when TTL is manual',
      build: () {
        when(() => mockGetServers()).thenAnswer((_) async => [testServer]);
        when(() => mockRepo.getSelectedServerId()).thenAnswer((_) async => null);
        when(() => mockRepo.getPingCache()).thenAnswer(
          (_) async => PingCacheSnapshot(
            measuredAt: DateTime.now(),
            nodePings: const {'id-1': 42},
            targetPings: const {'id-1': 99},
            pingTarget: PingTarget.telegram,
          ),
        );
        return buildCubit();
      },
      act: (cubit) => cubit.loadServers(),
      verify: (cubit) {
        final state = cubit.state as ServerListLoaded;
        expect(state.pings['id-1'], 42);
        expect(state.targetSitePings['id-1'], 99);
        verifyNever(() => mockLatencyTester.pingAll(
              any(),
              any(),
              devSettings: any(named: 'devSettings'),
              isCancelled: any(named: 'isCancelled'),
              onNodeResult: any(named: 'onNodeResult'),
              onTargetResult: any(named: 'onTargetResult'),
            ));
      },
    );

    test('restores expired ping cache for display when pingTarget matches',
        () async {
      when(() => mockGetDevSettings()).thenAnswer(
        (_) async => DevSettings.defaults.copyWith(pingCacheTtlMin: 30),
      );
      when(() => mockGetServers()).thenAnswer((_) async => [testServer]);
      when(() => mockRepo.getSelectedServerId()).thenAnswer((_) async => null);
      when(() => mockRepo.getPingCache()).thenAnswer(
        (_) async => PingCacheSnapshot(
          measuredAt: DateTime.now().subtract(const Duration(hours: 2)),
          nodePings: const {'id-1': 55},
          targetPings: const {'id-1': 77},
          pingTarget: PingTarget.telegram,
        ),
      );
      when(
        () => mockLatencyTester.pingAll(
          any(),
          any(),
          devSettings: any(named: 'devSettings'),
          isCancelled: any(named: 'isCancelled'),
          onNodeResult: any(named: 'onNodeResult'),
          onTargetResult: any(named: 'onTargetResult'),
        ),
      ).thenAnswer(
        (_) => Future.delayed(
          const Duration(seconds: 30),
          () => (nodePings: <String, int?>{}, targetPings: <String, int?>{}),
        ),
      );

      final cubit = buildCubit();
      await cubit.loadServers();

      final state = cubit.state as ServerListLoaded;
      expect(state.pings['id-1'], 55);
      expect(state.targetSitePings['id-1'], 77);
      await cubit.close();
    });
  });

  group('ServerListCubit.addFromLink', () {
    blocTest<ServerListCubit, ServerListState>(
      'adds server and reloads list',
      build: () {
        when(() => mockAddServerFromLink(any()))
            .thenAnswer((_) async => testServer);
        when(() => mockGetServers()).thenAnswer((_) async => [testServer]);
        when(() => mockRepo.getSelectedServerId()).thenAnswer((_) async => null);
        return buildCubit();
      },
      act: (cubit) => cubit.addFromLink('vless://...'),
      expect: () => [
        isA<ServerListLoading>(),
        isA<ServerListLoaded>(),
      ],
    );
  });

  group('ServerListCubit.pingAll', () {
    blocTest<ServerListCubit, ServerListState>(
      'fills node and target pings via ServerLatencyTester',
      build: () {
        when(() => mockGetServers()).thenAnswer((_) async => [testServer]);
        when(() => mockRepo.getSelectedServerId()).thenAnswer((_) async => null);
        when(
          () => mockLatencyTester.pingAll(
            any(),
            any(),
            devSettings: any(named: 'devSettings'),
            isCancelled: any(named: 'isCancelled'),
            onNodeResult: any(named: 'onNodeResult'),
            onTargetResult: any(named: 'onTargetResult'),
          ),
        ).thenAnswer((invocation) async {
          final onNode = invocation.namedArguments[#onNodeResult]
              as void Function(String, int?)?;
          final onTarget = invocation.namedArguments[#onTargetResult]
              as void Function(String, int?)?;
          onNode?.call('id-1', 42);
          onTarget?.call('id-1', 120);
          return (
            nodePings: {'id-1': 42},
            targetPings: {'id-1': 120},
          );
        });
        return buildCubit();
      },
      act: (cubit) async {
        await cubit.loadServers();
        await cubit.pingAll();
      },
      verify: (cubit) {
        final state = cubit.state as ServerListLoaded;
        expect(state.pings['id-1'], 42);
        expect(state.targetSitePings['id-1'], 120);
        expect(state.isPinging, isFalse);
      },
    );

    test('pingAll keeps existing pings in first emit', () async {
      when(() => mockGetServers()).thenAnswer((_) async => [testServer]);
      when(() => mockRepo.getSelectedServerId()).thenAnswer((_) async => null);
      when(() => mockRepo.getPingCache()).thenAnswer(
        (_) async => PingCacheSnapshot(
          measuredAt: DateTime.now(),
          nodePings: const {'id-1': 10},
          targetPings: const {'id-1': 20},
          pingTarget: PingTarget.telegram,
        ),
      );

      final pingStarted = Completer<void>();
      when(
        () => mockLatencyTester.pingAll(
          any(),
          any(),
          devSettings: any(named: 'devSettings'),
          isCancelled: any(named: 'isCancelled'),
          onNodeResult: any(named: 'onNodeResult'),
          onTargetResult: any(named: 'onTargetResult'),
        ),
      ).thenAnswer((_) async {
        pingStarted.complete();
        await Future<void>.delayed(const Duration(milliseconds: 100));
        return (
          nodePings: {'id-1': 99},
          targetPings: {'id-1': 88},
        );
      });

      final cubit = buildCubit();
      await cubit.loadServers();

      final statesDuringPing = <ServerListLoaded>[];
      final sub = cubit.stream.listen((s) {
        if (s is ServerListLoaded && s.isPinging) {
          statesDuringPing.add(s);
        }
      });

      final pingFuture = cubit.pingAll();
      await pingStarted.future;

      expect(statesDuringPing, isNotEmpty);
      expect(statesDuringPing.first.pings['id-1'], 10);
      expect(statesDuringPing.first.targetSitePings['id-1'], 20);

      await pingFuture;
      await sub.cancel();
      await cubit.close();
    });

    test('ignores concurrent pingAll while first ping is in flight', () async {
      final pingStarted = Completer<void>();
      var pingCallCount = 0;

      when(() => mockGetServers()).thenAnswer((_) async => [testServer]);
      when(() => mockRepo.getSelectedServerId()).thenAnswer((_) async => null);
      when(
        () => mockLatencyTester.pingAll(
          any(),
          any(),
          devSettings: any(named: 'devSettings'),
          isCancelled: any(named: 'isCancelled'),
          onNodeResult: any(named: 'onNodeResult'),
          onTargetResult: any(named: 'onTargetResult'),
        ),
      ).thenAnswer((_) async {
        pingCallCount++;
        pingStarted.complete();
        await Future<void>.delayed(const Duration(milliseconds: 80));
        return (nodePings: <String, int?>{}, targetPings: <String, int?>{});
      });

      final cubit = buildCubit();
      await cubit.loadServers();

      final first = cubit.pingAll();
      await pingStarted.future;
      await cubit.pingAll();
      await first;

      expect(pingCallCount, 1);
      await cubit.close();
    });

    test('cancelPing prevents VPN restore after ping disconnected VPN', () async {
      when(() => mockGetServers()).thenAnswer((_) async => [testServer]);
      when(() => mockRepo.getSelectedServerId()).thenAnswer((_) async => 'id-1');
      when(() => mockGetVpnStatus()).thenAnswer(
        (_) async => const VpnStatus(status: VpnConnectionStatus.connected),
      );
      when(() => mockGetSplitTunnelConfig())
          .thenAnswer((_) async => const SplitTunnelConfig());

      final pingGate = Completer<void>();
      when(
        () => mockLatencyTester.pingAll(
          any(),
          any(),
          devSettings: any(named: 'devSettings'),
          isCancelled: any(named: 'isCancelled'),
          onNodeResult: any(named: 'onNodeResult'),
          onTargetResult: any(named: 'onTargetResult'),
        ),
      ).thenAnswer((_) async {
        await pingGate.future;
        return (nodePings: <String, int?>{}, targetPings: <String, int?>{});
      });

      final cubit = buildCubit();
      await cubit.loadServers();

      final pingFuture = cubit.pingAll();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await cubit.cancelPing();
      pingGate.complete();
      await pingFuture;

      verify(() => mockVpnCommandGateway.disconnect()).called(1);
      verifyNever(() => mockVpnCommandGateway.connect(any(), any()));
      await cubit.close();
    });

    test('ignores concurrent pingAll during VPN restore window', () async {
      when(() => mockGetServers()).thenAnswer((_) async => [testServer]);
      when(() => mockRepo.getSelectedServerId()).thenAnswer((_) async => 'id-1');
      when(() => mockGetVpnStatus()).thenAnswer(
        (_) async => const VpnStatus(status: VpnConnectionStatus.connected),
      );
      when(() => mockGetSplitTunnelConfig())
          .thenAnswer((_) async => const SplitTunnelConfig());

      var pingCallCount = 0;
      when(
        () => mockLatencyTester.pingAll(
          any(),
          any(),
          devSettings: any(named: 'devSettings'),
          isCancelled: any(named: 'isCancelled'),
          onNodeResult: any(named: 'onNodeResult'),
          onTargetResult: any(named: 'onTargetResult'),
        ),
      ).thenAnswer((_) async {
        pingCallCount++;
        return (nodePings: <String, int?>{}, targetPings: <String, int?>{});
      });

      final restoreStarted = Completer<void>();
      final restoreGate = Completer<void>();
      when(() => mockVpnCommandGateway.connect(any(), any())).thenAnswer(
        (_) async {
          restoreStarted.complete();
          await restoreGate.future;
        },
      );

      final cubit = buildCubit();
      await cubit.loadServers();

      final first = cubit.pingAll();
      await restoreStarted.future;
      await cubit.pingAll();
      expect(pingCallCount, 1);

      restoreGate.complete();
      await first;
      await cubit.close();
    });

    test('cancelPing during restore window prevents VPN reconnect', () async {
      when(() => mockGetServers()).thenAnswer((_) async => [testServer]);
      when(() => mockRepo.getSelectedServerId()).thenAnswer((_) async => 'id-1');
      when(() => mockGetVpnStatus()).thenAnswer(
        (_) async => const VpnStatus(status: VpnConnectionStatus.connected),
      );
      when(() => mockGetSplitTunnelConfig())
          .thenAnswer((_) async => const SplitTunnelConfig());

      when(
        () => mockLatencyTester.pingAll(
          any(),
          any(),
          devSettings: any(named: 'devSettings'),
          isCancelled: any(named: 'isCancelled'),
          onNodeResult: any(named: 'onNodeResult'),
          onTargetResult: any(named: 'onTargetResult'),
        ),
      ).thenAnswer((_) async {
        return (nodePings: <String, int?>{}, targetPings: <String, int?>{});
      });

      final cubit = buildCubit();
      await cubit.loadServers();

      final pingFuture = cubit.pingAll();
      await Future<void>.delayed(Duration.zero);
      await cubit.cancelPing();
      await pingFuture;

      verify(() => mockVpnCommandGateway.disconnect()).called(1);
      verifyNever(() => mockVpnCommandGateway.connect(any(), any()));
      await cubit.close();
    });

    test('restores VPN to newly selected server after ping', () async {
      when(() => mockGetServers())
          .thenAnswer((_) async => [testServer, testServerB]);
      when(() => mockRepo.getSelectedServerId()).thenAnswer((_) async => 'id-1');
      when(() => mockRepo.setSelectedServerId(any())).thenAnswer((_) async {});
      when(() => mockGetVpnStatus()).thenAnswer(
        (_) async => const VpnStatus(status: VpnConnectionStatus.connected),
      );
      when(() => mockGetSplitTunnelConfig())
          .thenAnswer((_) async => const SplitTunnelConfig());

      final allowPingFinish = Completer<void>();
      when(
        () => mockLatencyTester.pingAll(
          any(),
          any(),
          devSettings: any(named: 'devSettings'),
          isCancelled: any(named: 'isCancelled'),
          onNodeResult: any(named: 'onNodeResult'),
          onTargetResult: any(named: 'onTargetResult'),
        ),
      ).thenAnswer((_) async {
        await allowPingFinish.future;
        return (
          nodePings: {'id-1': 10, 'id-2': 20},
          targetPings: {'id-1': 100, 'id-2': 200},
        );
      });

      final cubit = buildCubit();
      await cubit.loadServers();

      final pingFuture = cubit.pingAll();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await cubit.selectServer('id-2');
      allowPingFinish.complete();
      await pingFuture;

      final captured = verify(
        () => mockVpnCommandGateway.connect(captureAny(), any()),
      ).captured;
      expect(captured.length, 1);
      expect((captured.first as Server).id, 'id-2');
      await cubit.close();
    });

    test('loadServers preserves isPinging while ping is active', () async {
      when(() => mockGetServers()).thenAnswer((_) async => [testServer]);
      when(() => mockRepo.getSelectedServerId()).thenAnswer((_) async => null);

      final pingGate = Completer<void>();
      when(
        () => mockLatencyTester.pingAll(
          any(),
          any(),
          devSettings: any(named: 'devSettings'),
          isCancelled: any(named: 'isCancelled'),
          onNodeResult: any(named: 'onNodeResult'),
          onTargetResult: any(named: 'onTargetResult'),
        ),
      ).thenAnswer((_) async {
        await pingGate.future;
        return (nodePings: <String, int?>{}, targetPings: <String, int?>{});
      });

      final cubit = buildCubit();
      await cubit.loadServers();

      final pingFuture = cubit.pingAll();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect((cubit.state as ServerListLoaded).isPinging, isTrue);

      when(() => mockGetServers())
          .thenAnswer((_) async => [testServer, testServerB]);
      await cubit.loadServers();

      expect((cubit.state as ServerListLoaded).isPinging, isTrue);

      pingGate.complete();
      await pingFuture;
      await cubit.close();
    });
  });

  group('ServerListLoaded.displayRecommendedServer', () {
    test('falls back to lastRecommendedServerId when best ping is unknown', () {
      final state = ServerListLoaded(
        servers: [testServer, testServerB],
        selectedServerId: 'id-1',
        lastRecommendedServerId: 'id-2',
      );

      expect(state.bestTargetPingServer, isNull);
      expect(state.displayRecommendedServer?.id, 'id-2');
    });

    test('prefers fresh bestTargetPingServer over lastRecommendedServerId', () {
      final state = ServerListLoaded(
        servers: [testServer, testServerB],
        selectedServerId: 'id-1',
        lastRecommendedServerId: 'id-2',
        targetSitePings: const {'id-1': 80, 'id-2': 200},
      );

      expect(state.displayRecommendedServer?.id, 'id-1');
    });
  });

  group('ServerListCubit lastRecommendedServerId', () {
    blocTest<ServerListCubit, ServerListState>(
      'loadServers restores lastRecommendedServerId from repository',
      build: () {
        when(() => mockGetServers())
            .thenAnswer((_) async => [testServer, testServerB]);
        when(() => mockRepo.getSelectedServerId()).thenAnswer((_) async => 'id-1');
        when(() => mockRepo.getLastRecommendedServerId())
            .thenAnswer((_) async => 'id-2');
        return buildCubit();
      },
      act: (cubit) => cubit.loadServers(),
      verify: (cubit) {
        final state = cubit.state as ServerListLoaded;
        expect(state.lastRecommendedServerId, 'id-2');
        expect(state.displayRecommendedServer?.id, 'id-2');
      },
    );

    blocTest<ServerListCubit, ServerListState>(
      'pingAll persists best target-ping server as last recommended',
      build: () {
        when(() => mockGetServers())
            .thenAnswer((_) async => [testServer, testServerB]);
        when(() => mockRepo.getSelectedServerId()).thenAnswer((_) async => 'id-1');
        when(
          () => mockLatencyTester.pingAll(
            any(),
            any(),
            devSettings: any(named: 'devSettings'),
            isCancelled: any(named: 'isCancelled'),
            onNodeResult: any(named: 'onNodeResult'),
            onTargetResult: any(named: 'onTargetResult'),
          ),
        ).thenAnswer((invocation) async {
          final onTarget = invocation.namedArguments[#onTargetResult]
              as void Function(String, int?)?;
          onTarget?.call('id-1', 120);
          onTarget?.call('id-2', 45);
          return (
            nodePings: {'id-1': 10, 'id-2': 12},
            targetPings: {'id-1': 120, 'id-2': 45},
          );
        });
        return buildCubit();
      },
      act: (cubit) async {
        await cubit.loadServers();
        await cubit.pingAll();
      },
      verify: (cubit) {
        final state = cubit.state as ServerListLoaded;
        expect(state.lastRecommendedServerId, 'id-2');
        expect(state.displayRecommendedServer?.id, 'id-2');
        verify(() => mockRepo.setLastRecommendedServerId('id-2')).called(1);
      },
    );

    test('pingAll skips servers in collapsed groups', () async {
      final subServer = testServer.copyWith(sourceGroup: 'sub-a');
      final visibleServer = testServerB.copyWith(sourceGroup: 'direct');

      when(() => mockGetServers())
          .thenAnswer((_) async => [subServer, visibleServer]);
      when(() => mockRepo.getSelectedServerId()).thenAnswer((_) async => null);
      when(
        () => mockLatencyTester.pingAll(
          any(),
          any(),
          devSettings: any(named: 'devSettings'),
          isCancelled: any(named: 'isCancelled'),
          onNodeResult: any(named: 'onNodeResult'),
          onTargetResult: any(named: 'onTargetResult'),
        ),
      ).thenAnswer(
        (_) async => (
          nodePings: {'id-2': 10},
          targetPings: {'id-2': 20},
        ),
      );

      final cubit = buildCubit();
      await cubit.loadServers();
      cubit.toggleGroupExpanded('sub-a');
      await cubit.pingAll();

      final captured = verify(
        () => mockLatencyTester.pingAll(
          captureAny(),
          any(),
          devSettings: any(named: 'devSettings'),
          isCancelled: any(named: 'isCancelled'),
          onNodeResult: any(named: 'onNodeResult'),
          onTargetResult: any(named: 'onTargetResult'),
        ),
      ).captured.single as List<Server>;

      expect(captured, hasLength(1));
      expect(captured.first.id, 'id-2');
    });

    test('partial refresh pings only servers missing fresh target ping', () async {
      final fresh = testServer.copyWith(id: 'fresh');
      final stale = testServerB.copyWith(id: 'stale');

      when(() => mockGetDevSettings()).thenAnswer(
        (_) async => DevSettings.defaults.copyWith(pingCacheTtlMin: 30),
      );
      when(() => mockGetServers())
          .thenAnswer((_) async => [fresh, stale]);
      when(() => mockRepo.getSelectedServerId()).thenAnswer((_) async => null);
      when(() => mockRepo.getPingCache()).thenAnswer(
        (_) async => PingCacheSnapshot(
          measuredAt: DateTime.now().subtract(const Duration(minutes: 5)),
          nodePings: const {'fresh': 10},
          targetPings: const {'fresh': 99},
          pingTarget: PingTarget.telegram,
        ),
      );
      when(
        () => mockLatencyTester.pingAll(
          any(),
          any(),
          devSettings: any(named: 'devSettings'),
          isCancelled: any(named: 'isCancelled'),
          onNodeResult: any(named: 'onNodeResult'),
          onTargetResult: any(named: 'onTargetResult'),
        ),
      ).thenAnswer(
        (_) async => (
          nodePings: {'stale': 22},
          targetPings: {'stale': 33},
        ),
      );

      final cubit = buildCubit();
      await cubit.loadServers();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final captured = verify(
        () => mockLatencyTester.pingAll(
          captureAny(),
          any(),
          devSettings: any(named: 'devSettings'),
          isCancelled: any(named: 'isCancelled'),
          onNodeResult: any(named: 'onNodeResult'),
          onTargetResult: any(named: 'onTargetResult'),
        ),
      ).captured.single as List<Server>;

      expect(captured, hasLength(1));
      expect(captured.first.id, 'stale');

      final state = cubit.state as ServerListLoaded;
      expect(state.pings['fresh'], 10);
      expect(state.targetSitePings['fresh'], 99);
      expect(state.pings['stale'], 22);
      expect(state.targetSitePings['stale'], 33);
    });
  });

  group('ServerListCubit.toggleGroupExpanded', () {
    test('loadServers preserves collapsedGroupIds', () async {
      when(() => mockGetServers()).thenAnswer((_) async => [testServer]);
      when(() => mockRepo.getSelectedServerId()).thenAnswer((_) async => null);

      final cubit = buildCubit();
      await cubit.loadServers();
      cubit.toggleGroupExpanded('direct');
      await cubit.loadServers();

      final state = cubit.state as ServerListLoaded;
      expect(state.collapsedGroupIds, contains('direct'));
    });
  });
}
