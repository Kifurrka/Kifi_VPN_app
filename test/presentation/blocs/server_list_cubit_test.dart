import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:vless_vpn_app/core/utils/deep_link_service.dart';
import 'package:vless_vpn_app/core/utils/server_latency_tester.dart';
import 'package:vless_vpn_app/domain/entities/connection_settings.dart';
import 'package:vless_vpn_app/domain/entities/dev_settings.dart';
import 'package:vless_vpn_app/domain/entities/ping_target.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/repositories/server_repository.dart';
import 'package:vless_vpn_app/domain/usecases/add_server_from_link.dart';
import 'package:vless_vpn_app/domain/usecases/add_servers_from_subscription.dart';
import 'package:vless_vpn_app/domain/usecases/delete_server.dart';
import 'package:vless_vpn_app/domain/usecases/get_connection_settings.dart';
import 'package:vless_vpn_app/domain/usecases/get_dev_settings.dart';
import 'package:vless_vpn_app/domain/usecases/get_servers.dart';
import 'package:vless_vpn_app/domain/usecases/update_subscription.dart';
import 'package:vless_vpn_app/presentation/blocs/server_list/server_list_cubit.dart';

class MockGetServers extends Mock implements GetServers {}
class MockAddServerFromLink extends Mock implements AddServerFromLink {}
class MockAddServersFromSubscription extends Mock implements AddServersFromSubscription {}
class MockDeleteServer extends Mock implements DeleteServer {}
class MockUpdateSubscription extends Mock implements UpdateSubscription {}
class MockServerRepository extends Mock implements ServerRepository {}
class MockServerLatencyTester extends Mock implements ServerLatencyTester {}
class MockGetConnectionSettings extends Mock implements GetConnectionSettings {}
class MockGetDevSettings extends Mock implements GetDevSettings {}

void main() {
  late MockGetServers mockGetServers;
  late MockAddServerFromLink mockAddServerFromLink;
  late MockAddServersFromSubscription mockAddServersFromSubscription;
  late MockDeleteServer mockDeleteServer;
  late MockUpdateSubscription mockUpdateSubscription;
  late MockServerRepository mockRepo;
  late MockServerLatencyTester mockLatencyTester;
  late MockGetConnectionSettings mockGetConnectionSettings;
  late MockGetDevSettings mockGetDevSettings;

  final testServer = Server(
    id: 'id-1',
    name: 'Test',
    address: 'host.com',
    port: 443,
    uuid: 'uuid-1',
  );

  setUpAll(() {
    registerFallbackValue(PingTarget.telegram);
    registerFallbackValue(<Server>[]);
    registerFallbackValue(const ConnectionSettings());
    registerFallbackValue(DevSettings.defaults);
  });

  setUp(() {
    mockGetServers = MockGetServers();
    mockAddServerFromLink = MockAddServerFromLink();
    mockAddServersFromSubscription = MockAddServersFromSubscription();
    mockDeleteServer = MockDeleteServer();
    mockUpdateSubscription = MockUpdateSubscription();
    mockRepo = MockServerRepository();
    mockLatencyTester = MockServerLatencyTester();
    mockGetConnectionSettings = MockGetConnectionSettings();
    mockGetDevSettings = MockGetDevSettings();

    when(() => mockGetConnectionSettings())
        .thenAnswer((_) async => const ConnectionSettings());
    when(() => mockGetDevSettings())
        .thenAnswer((_) async => DevSettings.defaults);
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
        getConnectionSettings: mockGetConnectionSettings,
        getDevSettings: mockGetDevSettings,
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
            connectionSettings: any(named: 'connectionSettings'),
            devSettings: any(named: 'devSettings'),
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
            targetSkippedDueToVpn: false,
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
