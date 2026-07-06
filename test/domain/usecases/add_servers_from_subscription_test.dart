import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:vless_vpn_app/core/utils/subscription_fetcher.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/repositories/server_repository.dart';
import 'package:vless_vpn_app/domain/usecases/add_servers_from_subscription.dart';

class MockServerRepository extends Mock implements ServerRepository {}

class MockSubscriptionFetcher extends Mock implements SubscriptionFetcher {}

void main() {
  late MockServerRepository mockRepo;
  late MockSubscriptionFetcher mockFetcher;
  late AddServersFromSubscription useCase;

  final existing = Server(
    id: 'existing-id',
    name: 'Existing',
    address: 'host.com',
    port: 443,
    uuid: 'uuid-1',
    protocol: Server.protocolVless,
    addedAt: DateTime(2026, 1, 1),
  );

  setUpAll(() {
    registerFallbackValue(
      Server(
        id: 'fallback',
        name: 'Fallback',
        address: 'host.com',
        port: 443,
        uuid: 'uuid-fallback',
      ),
    );
  });

  setUp(() {
    mockRepo = MockServerRepository();
    mockFetcher = MockSubscriptionFetcher();
    useCase = AddServersFromSubscription(mockRepo, mockFetcher);

    when(() => mockRepo.getServers()).thenAnswer((_) async => [existing]);
    when(() => mockRepo.addServer(any())).thenAnswer((_) async {});
    when(() => mockRepo.deleteServer(any())).thenAnswer((_) async {});
  });

  test('does not duplicate when identityKey matches unchanged server', () async {
    final fresh = existing.copyWith(id: 'other-id');
    when(() => mockFetcher.fetchWithStats(any())).thenAnswer(
      (_) async => SubscriptionParseResult(servers: [fresh]),
    );

    final result = await useCase('https://example.com/sub');

    expect(result.importedCount, 0);
    verifyNever(() => mockRepo.addServer(any()));
  });

  test('updates existing server when config changed', () async {
    final changed = existing.copyWith(
      id: 'fresh-id',
      publicKey: 'new-key',
    );
    when(() => mockFetcher.fetchWithStats(any())).thenAnswer(
      (_) async => SubscriptionParseResult(servers: [changed]),
    );

    final result = await useCase('https://example.com/sub');

    expect(result.importedCount, 1);
    final captured = verify(() => mockRepo.addServer(captureAny())).captured.single
        as Server;
    expect(captured.id, existing.id);
    expect(captured.publicKey, 'new-key');
    expect(captured.addedAt, existing.addedAt);
  });

  test('adds new server when identityKey is unknown', () async {
    final newNode = existing.copyWith(id: 'new-id', uuid: 'uuid-new');
    when(() => mockFetcher.fetchWithStats(any())).thenAnswer(
      (_) async => SubscriptionParseResult(servers: [newNode]),
    );

    final result = await useCase('https://example.com/sub');

    expect(result.importedCount, 1);
    verify(() => mockRepo.addServer(any())).called(1);
  });

  test('returns skip stats from fetcher', () async {
    final newNode = existing.copyWith(id: 'new-id', uuid: 'uuid-new');
    when(() => mockFetcher.fetchWithStats(any())).thenAnswer(
      (_) async => SubscriptionParseResult(
        servers: [newNode],
        unknownSkipped: 1,
        parseFailed: 3,
      ),
    );
    when(() => mockRepo.getServers()).thenAnswer((_) async => []);

    final result = await useCase('https://example.com/sub');

    expect(result.unknownSkipped, 1);
    expect(result.parseFailed, 3);
  });
}
