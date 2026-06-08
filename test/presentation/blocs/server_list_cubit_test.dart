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
import 'package:vless_vpn_app/domain/usecases/connect_vpn.dart';
import 'package:vless_vpn_app/domain/usecases/delete_server.dart';
import 'package:vless_vpn_app/domain/usecases/disconnect_vpn.dart';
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
class MockDisconnectVpn extends Mock implements DisconnectVpn {}
class MockConnectVpn extends Mock implements ConnectVpn {}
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
  late MockDisconnectVpn mockDisconnectVpn;
  late MockConnectVpn mockConnectVpn;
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

  setUpAll(() {
    registerFallbackValue(testServer);
    registerFallbackValue(PingTarget.telegram);
    registerFallbackValue(<Server>[]);
    registerFallbackValue(DevSettings.defaults);
    registerFallbackValue(const SplitTunnelConfig());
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
    mockDisconnectVpn = MockDisconnectVpn();
    mockConnectVpn = MockConnectVpn();
    mockGetVpnStatus = MockGetVpnStatus();
    mockGetSplitTunnelConfig = MockGetSplitTunnelConfig();
    mockEphemeralProxy = MockEphemeralProxyRepository();

    when(() => mockGetDevSettings()).thenAnswer(
      (_) async => DevSettings.defaults.copyWith(autoPingOnStartup: false),
    );
    when(() => mockSetDevSettings(any())).thenAnswer((_) async {});
    when(() => mockDisconnectVpn()).thenAnswer((_) async {});
    when(() => mockConnectVpn(any(), any())).thenAnswer((_) async {});
    when(() => mockGetVpnStatus())
        .thenAnswer((_) async => VpnStatus.initial);
    when(() => mockGetSplitTunnelConfig())
        .thenAnswer((_) async => const SplitTunnelConfig());
    when(() => mockEphemeralProxy.stop()).thenAnswer((_) async {});
    when(() => mockRepo.getSubscriptionGroupOrder())
        .thenAnswer((_) async => []);
    when(() => mockRepo.saveSubscriptionGroupOrder(any()))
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
        disconnectVpn: mockDisconnectVpn,
        connectVpn: mockConnectVpn,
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
  });
}
