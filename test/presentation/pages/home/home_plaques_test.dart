import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/presentation/pages/home/home_page.dart';
import 'package:vless_vpn_app/presentation/pages/servers/servers_page_helpers.dart';
import 'package:vless_vpn_app/presentation/blocs/server_list/server_list_cubit.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';

void main() {
  group('manualPlaqueOpacity', () {
    test('returns full opacity when not merging and not hidden', () {
      expect(
        manualPlaqueOpacity(
          isMerging: false,
          mergeValue: 1.0,
          manualHiddenAfterMerge: false,
        ),
        1.0,
      );
    });

    test('fades manual plaque fully while merging', () {
      expect(
        manualPlaqueOpacity(
          isMerging: true,
          mergeValue: 0.0,
          manualHiddenAfterMerge: false,
        ),
        1.0,
      );
      expect(
        manualPlaqueOpacity(
          isMerging: true,
          mergeValue: 1.0,
          manualHiddenAfterMerge: false,
        ),
        0.0,
      );
    });

    test('stays hidden after merge until single recommended layout', () {
      expect(
        manualPlaqueOpacity(
          isMerging: false,
          mergeValue: 1.0,
          manualHiddenAfterMerge: true,
        ),
        0.0,
      );
    });
  });

  group('recommendedTargetPingIsPinging', () {
    test('false during TCP node phase before node result', () {
      expect(
        recommendedTargetPingIsPinging(
          isPinging: true,
          hasNodeResult: false,
          hasTargetResult: false,
        ),
        isFalse,
      );
    });

    test('true after node result until target result', () {
      expect(
        recommendedTargetPingIsPinging(
          isPinging: true,
          hasNodeResult: true,
          hasTargetResult: false,
        ),
        isTrue,
      );
    });

    test('false when target result is present', () {
      expect(
        recommendedTargetPingIsPinging(
          isPinging: true,
          hasNodeResult: true,
          hasTargetResult: true,
        ),
        isFalse,
      );
    });
  });

  group('shouldShowVkTurnHomePlaque', () {
    ServerListLoaded loaded({String? selectedServerId}) => ServerListLoaded(
          servers: const [],
          selectedServerId: selectedServerId,
          vkTurnProxyUnlocked: true,
        );

    test('hidden when regular server is selected', () {
      expect(
        shouldShowVkTurnHomePlaque(
          serverState: loaded(selectedServerId: 'node-1'),
          hasVkProfile: true,
          vpnCurrentServerId: AppConstants.vkTurnProxyServerId,
          vpnIsConnected: true,
        ),
        isFalse,
      );
    });

    test('shown when VK TURN is selected', () {
      expect(
        shouldShowVkTurnHomePlaque(
          serverState: loaded(
            selectedServerId: AppConstants.vkTurnProxyServerId,
          ),
          hasVkProfile: true,
          vpnCurrentServerId: null,
          vpnIsConnected: false,
        ),
        isTrue,
      );
    });

    test('shown when connected via VK without explicit selection', () {
      expect(
        shouldShowVkTurnHomePlaque(
          serverState: loaded(),
          hasVkProfile: true,
          vpnCurrentServerId: AppConstants.vkTurnProxyServerId,
          vpnIsConnected: true,
        ),
        isTrue,
      );
    });

    test('shown while VK VPN session is connecting without explicit selection', () {
      expect(
        shouldShowVkTurnHomePlaque(
          serverState: loaded(),
          hasVkProfile: true,
          vpnCurrentServerId: AppConstants.vkTurnProxyServerId,
          vpnIsConnected: false,
          vpnIsConnecting: true,
        ),
        isTrue,
      );
    });

    test('hidden when VK profile missing', () {
      expect(
        shouldShowVkTurnHomePlaque(
          serverState: loaded(
            selectedServerId: AppConstants.vkTurnProxyServerId,
          ),
          hasVkProfile: false,
          vpnCurrentServerId: null,
          vpnIsConnected: false,
        ),
        isFalse,
      );
    });
  });

  group('resolveHomePingServerId', () {
    final serverA = Server(
      id: 'a',
      name: 'A',
      address: '1.1.1.1',
      port: 443,
      uuid: 'u-a',
    );
    final serverB = Server(
      id: 'b',
      name: 'B',
      address: '2.2.2.2',
      port: 443,
      uuid: 'u-b',
    );

    ServerListLoaded loaded({
      String? selectedServerId,
      Map<String, int?> pings = const {},
      Map<String, int?> targetSitePings = const {},
    }) =>
        ServerListLoaded(
          servers: [serverA, serverB],
          selectedServerId: selectedServerId,
          pings: pings,
          targetSitePings: targetSitePings,
        );

    test('prefers selected server over vpn current when connected', () {
      final state = loaded(selectedServerId: 'a');
      expect(
        resolveHomePingServerId(
          serverList: state,
          vpnCurrentServerId: 'b',
          vpnIsConnected: true,
        ),
        'a',
      );
    });

    test('uses recommended id when RS selected while vpn still on old server',
        () {
      final state = loaded(
        selectedServerId: 'b',
        targetSitePings: const {'b': 42},
      );
      expect(
        resolveHomePingServerId(
          serverList: state,
          vpnCurrentServerId: 'a',
          vpnIsConnected: true,
        ),
        'b',
      );
    });

    test('falls back to vpn current server when connected without selection', () {
      final state = loaded();
      expect(
        resolveHomePingServerId(
          serverList: state,
          vpnCurrentServerId: 'b',
          vpnIsConnected: true,
        ),
        'b',
      );
    });

    test('uses selected server when disconnected', () {
      final state = loaded(selectedServerId: 'a');
      expect(
        resolveHomePingServerId(
          serverList: state,
          vpnCurrentServerId: 'b',
          vpnIsConnected: false,
        ),
        'a',
      );
    });

    test('falls back to display recommended when disconnected without selection',
        () {
      final state = loaded(
        targetSitePings: const {'b': 42},
      );
      expect(
        resolveHomePingServerId(
          serverList: state,
          vpnCurrentServerId: null,
          vpnIsConnected: false,
        ),
        'b',
      );
    });
  });

  group('resolveHomeTrafficPingData', () {
    final server = Server(
      id: 'rec',
      name: 'Rec',
      address: '1.1.1.1',
      port: 443,
      uuid: 'u',
    );

    test('target ping matches recommended card for same server', () {
      final state = ServerListLoaded(
        servers: [server],
        isPinging: false,
        pings: const {'rec': 15},
        targetSitePings: const {'rec': 88},
      );

      final traffic = resolveHomeTrafficPingData(
        serverList: state,
        serverId: 'rec',
      );

      expect(traffic.targetLatencyMs, 88);
      expect(traffic.hasTargetResult, isTrue);
      expect(
        recommendedTargetPingIsPinging(
          isPinging: state.isPinging,
          hasNodeResult: traffic.hasNodeResult,
          hasTargetResult: traffic.hasTargetResult,
        ),
        traffic.isTargetPinging,
      );
    });

    test('shows target spinner only after node result during ping-all', () {
      final state = ServerListLoaded(
        servers: [server],
        isPinging: true,
        pings: const {'rec': 12},
        targetSitePings: const {},
      );

      final traffic = resolveHomeTrafficPingData(
        serverList: state,
        serverId: 'rec',
      );

      expect(traffic.isNodePinging, isFalse);
      expect(traffic.isTargetPinging, isTrue);
    });
  });

  group('serversBodyBuildWhen', () {
    final server = Server(
      id: 'a',
      name: 'A',
      address: '1.1.1.1',
      port: 443,
      uuid: 'u',
    );

    test('skips rebuild when only ping maps change', () {
      final prev = ServerListLoaded(
        servers: [server],
        pings: const {},
      );
      final next = prev.copyWith(pings: const {'a': 10});
      expect(serversBodyBuildWhen(prev, next), isFalse);
    });

    test('rebuilds when selected server changes', () {
      final prev = ServerListLoaded(servers: [server]);
      final next = prev.copyWith(selectedServerId: 'a');
      expect(serversBodyBuildWhen(prev, next), isTrue);
    });
  });
}
