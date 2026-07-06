import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/entities/vpn_status.dart';
import 'package:vless_vpn_app/models/tunnel_config.dart';
import 'package:vless_vpn_app/services/vk_turn_proxy_service.dart';

void main() {
  group('VkTurnProxyService phase display', () {
    test('title stays at stage 4 when parallel stream runs DTLS', () {
      const status = VkTurnProxyStatus(
        state: 'connecting',
        phase: 'dtls',
        detail: 'DTLS handshake с 88.218.122.81:56000 (stream 2)',
        sessionId: '',
        turnIps: ['1.2.3.4'],
        lastError: '',
        ready: false,
      );

      expect(
        VkTurnProxyService.phaseTitle(status, peakRank: 45),
        'Этап 4/5 · Подключение TURN',
      );
      expect(
        VkTurnProxyService.phaseDetail(status, peakRank: 45),
        contains('stream 2'),
      );
      expect(
        VkTurnProxyService.phaseDetail(status, peakRank: 45),
        contains('фон: DTLS'),
      );
    });

    test('captcha phase overrides peak rank during connect', () {
      const status = VkTurnProxyStatus(
        state: 'captcha_required',
        phase: 'vk_captcha',
        detail: 'VK запросил капчу (stream 0)',
        sessionId: '',
        turnIps: [],
        lastError: '',
        ready: false,
      );

      expect(
        VkTurnProxyService.phaseTitle(status, peakRank: 45),
        'Этап 3/5 · Капча VK',
      );
    });

    test('connected panel stays at stage 5 when captcha appears', () {
      const status = VkTurnProxyStatus(
        state: 'captcha_required',
        phase: 'vk_captcha',
        detail: 'VK запросил капчу (stream 3)',
        sessionId: '',
        turnIps: ['1.2.3.4'],
        lastError: '',
        readyStreams: 4,
        ready: true,
      );

      final labels = VkTurnProxyService.connectedPanelLabels(
        status,
        streamTarget: 16,
      );

      expect(labels.title, 'VPN подключён · Капча');
      expect(labels.detail, contains('капчу'));
    });

    test('connected panel shows stage 5 when stable', () {
      const status = VkTurnProxyStatus(
        state: 'running',
        phase: 'ready',
        detail: '',
        sessionId: '',
        turnIps: ['1.2.3.4'],
        lastError: '',
        readyStreams: 16,
        ready: true,
      );

      final labels = VkTurnProxyService.connectedPanelLabels(
        status,
        streamTarget: 16,
      );

      expect(labels.title, 'Этап 5/5 · Подключено');
      expect(labels.detail, contains('все потоки активны'));
    });

    test('connected panel shows stream warmup', () {
      const status = VkTurnProxyStatus(
        state: 'running',
        phase: 'turn_relay',
        detail: '',
        sessionId: '',
        turnIps: ['1.2.3.4'],
        lastError: '',
        readyStreams: 3,
        ready: true,
      );

      final labels = VkTurnProxyService.connectedPanelLabels(
        status,
        streamTarget: 16,
      );

      expect(labels.title, 'Этап 5/5 · Подключено');
      expect(labels.detail, 'Потоки: 3/16 · остальные поднимаются в фоне');
    });

    test('connect session invalidates in-flight work', () {
      final service = VkTurnProxyService.instance;
      final s1 = service.beginConnectSession();
      expect(service.isUserConnectInProgress, isTrue);
      expect(service.isConnectSessionActive(s1), isTrue);

      service.cancelConnectSession();
      expect(service.isConnectSessionActive(s1), isFalse);
      expect(service.isUserConnectInProgress, isFalse);

      final s2 = service.beginConnectSession();
      expect(service.isConnectSessionActive(s2), isTrue);
      service.finishConnectSession(keepCaptchaPresentation: true);
      expect(service.isUserConnectInProgress, isFalse);
      expect(service.captchaPresentationEnabled, isTrue);
    });

    test('stop() does not invalidate connect session (STEP 0 restart)', () async {
      final service = VkTurnProxyService.instance;
      final session = service.beginConnectSession();
      expect(service.isConnectSessionActive(session), isTrue);
      expect(service.captchaPresentationEnabled, isTrue);

      await service.stop();

      expect(service.isConnectSessionActive(session), isTrue);
      expect(service.captchaPresentationEnabled, isTrue);
      service.finishConnectSession(keepCaptchaPresentation: false);
    });

    test('isVkTurnVpnLive true for VK synthetic server', () {
      final server = Server(
        id: AppConstants.vkTurnProxyServerId,
        name: 'VK TURN',
        address: '1.2.3.4',
        port: 56000,
        uuid: '',
        protocol: Server.protocolVkTurnProxy,
      );
      expect(
        VkTurnProxyService.instance.isVkTurnVpnLive(
          vpnStatus: VpnConnectionStatus.connected,
          currentServer: server,
        ),
        isTrue,
      );
      expect(
        VkTurnProxyService.instance.isVkTurnVpnLive(
          vpnStatus: VpnConnectionStatus.connecting,
          currentServer: server,
        ),
        isTrue,
      );
    });

    test('isVkTurnVpnLive false for regular VPN server', () {
      final server = Server(
        id: 'node-1',
        name: 'Node',
        address: '1.2.3.4',
        port: 443,
        uuid: 'uuid',
      );
      expect(
        VkTurnProxyService.instance.isVkTurnVpnLive(
          vpnStatus: VpnConnectionStatus.connected,
          currentServer: server,
        ),
        isFalse,
      );
    });

    test('notification connect targets VK TURN only when it was last profile', () {
      expect(
        VkTurnProxyService.shouldConnectVkTurnFromNotification(
          selectedServerId: AppConstants.vkTurnProxyServerId,
          hasVkProfile: true,
          vkTurnUnlocked: true,
        ),
        isTrue,
      );
      expect(
        VkTurnProxyService.shouldConnectVkTurnFromNotification(
          selectedServerId: 'regular-node',
          hasVkProfile: true,
          vkTurnUnlocked: true,
        ),
        isFalse,
      );
      expect(
        VkTurnProxyService.shouldConnectVkTurnFromNotification(
          selectedServerId: AppConstants.vkTurnProxyServerId,
          hasVkProfile: false,
          vkTurnUnlocked: true,
        ),
        isFalse,
      );
    });
  });
}
