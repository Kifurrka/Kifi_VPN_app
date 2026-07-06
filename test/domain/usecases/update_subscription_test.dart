import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:vless_vpn_app/core/utils/server_deduplicator.dart';
import 'package:vless_vpn_app/core/utils/subscription_fetcher.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/entities/vpn_status.dart';
import 'package:vless_vpn_app/domain/repositories/server_repository.dart';
import 'package:vless_vpn_app/domain/repositories/vpn_repository.dart';
import 'package:vless_vpn_app/domain/usecases/update_subscription.dart';

class MockServerRepository extends Mock implements ServerRepository {}

class MockVpnRepository extends Mock implements VpnRepository {}

class MockSubscriptionFetcher extends Mock implements SubscriptionFetcher {}

void main() {
  late MockServerRepository mockRepo;
  late MockVpnRepository mockVpn;
  late MockSubscriptionFetcher mockFetcher;
  late UpdateSubscription useCase;

  final base = Server(
    id: 'id-1',
    name: 'Node',
    address: 'host.com',
    port: 443,
    uuid: 'uuid-1',
    protocol: Server.protocolVless,
    security: 'reality',
    spiderX: '',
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
    mockVpn = MockVpnRepository();
    mockFetcher = MockSubscriptionFetcher();
    useCase = UpdateSubscription(mockRepo, mockVpn, mockFetcher);

    when(() => mockRepo.getSubscriptionUrl())
        .thenAnswer((_) async => 'https://example.com/sub');
    when(() => mockRepo.getServers()).thenAnswer((_) async => [base]);
    when(() => mockRepo.addServer(any())).thenAnswer((_) async {});
    when(() => mockRepo.deleteServer(any())).thenAnswer((_) async {});
    when(() => mockRepo.saveSubscriptionLastUpdate(any()))
        .thenAnswer((_) async {});
    when(() => mockRepo.getSelectedServerId()).thenAnswer((_) async => null);
    when(() => mockVpn.getStatus()).thenAnswer(
      (_) async => const VpnStatus(status: VpnConnectionStatus.disconnected),
    );
  });

  test('detects security change via configChanged', () {
    final updated = base.copyWith(security: 'tls');
    expect(ServerDeduplicator.configChanged(base, updated), isTrue);
  });

  test('detects spiderX change via configChanged', () {
    final updated = base.copyWith(spiderX: '/path');
    expect(ServerDeduplicator.configChanged(base, updated), isTrue);
  });

  test('updates server when security changes on refresh', () async {
    final fresh = base.copyWith(id: 'fresh', security: 'tls');
    when(() => mockFetcher.fetch(any())).thenAnswer((_) async => [fresh]);

    final changed = await useCase();

    expect(changed, hasLength(1));
    expect(changed.first.security, 'tls');
    expect(changed.first.id, base.id);
    verify(() => mockRepo.addServer(any())).called(1);
  });

  test('skips user-edited servers on refresh', () async {
    final edited = base.copyWith(userEdited: true, security: 'reality');
    final fresh = base.copyWith(id: 'fresh', security: 'tls');
    when(() => mockRepo.getServers()).thenAnswer((_) async => [edited]);
    when(() => mockFetcher.fetch(any())).thenAnswer((_) async => [fresh]);

    final changed = await useCase();

    expect(changed, isEmpty);
    verifyNever(() => mockRepo.addServer(any()));
  });

  test('returns empty when subscription URL missing', () async {
    when(() => mockRepo.getSubscriptionUrl()).thenAnswer((_) async => null);

    final changed = await useCase();

    expect(changed, isEmpty);
    verifyNever(() => mockFetcher.fetch(any()));
  });
}
