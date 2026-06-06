import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:vless_vpn_app/core/utils/deep_link_service.dart';
import 'package:vless_vpn_app/core/utils/server_pinger.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/repositories/server_repository.dart';
import 'package:vless_vpn_app/domain/usecases/add_server_from_link.dart';
import 'package:vless_vpn_app/domain/usecases/add_servers_from_subscription.dart';
import 'package:vless_vpn_app/domain/usecases/delete_server.dart';
import 'package:vless_vpn_app/domain/usecases/get_servers.dart';
import 'package:vless_vpn_app/domain/usecases/update_subscription.dart';
import 'package:vless_vpn_app/presentation/blocs/server_list/server_list_cubit.dart';

class MockGetServers extends Mock implements GetServers {}
class MockAddServerFromLink extends Mock implements AddServerFromLink {}
class MockAddServersFromSubscription extends Mock implements AddServersFromSubscription {}
class MockDeleteServer extends Mock implements DeleteServer {}
class MockUpdateSubscription extends Mock implements UpdateSubscription {}
class MockServerRepository extends Mock implements ServerRepository {}

void main() {
  late MockGetServers mockGetServers;
  late MockAddServerFromLink mockAddServerFromLink;
  late MockAddServersFromSubscription mockAddServersFromSubscription;
  late MockDeleteServer mockDeleteServer;
  late MockUpdateSubscription mockUpdateSubscription;
  late MockServerRepository mockRepo;

  final testServer = Server(
    id: 'id-1',
    name: 'Test',
    address: 'host.com',
    port: 443,
    uuid: 'uuid-1',
  );

  setUp(() {
    mockGetServers = MockGetServers();
    mockAddServerFromLink = MockAddServerFromLink();
    mockAddServersFromSubscription = MockAddServersFromSubscription();
    mockDeleteServer = MockDeleteServer();
    mockUpdateSubscription = MockUpdateSubscription();
    mockRepo = MockServerRepository();
  });

  ServerListCubit buildCubit() => ServerListCubit(
        getServers: mockGetServers,
        addServerFromLink: mockAddServerFromLink,
        addServersFromSubscription: mockAddServersFromSubscription,
        deleteServer: mockDeleteServer,
        updateSubscription: mockUpdateSubscription,
        serverRepository: mockRepo,
        deepLinkService: DeepLinkService(),
        serverPinger: const ServerPinger(),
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
}
