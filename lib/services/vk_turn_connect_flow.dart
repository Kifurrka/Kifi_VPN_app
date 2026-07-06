import 'dart:async';
import 'dart:io';

import 'package:vless_vpn_app/core/di/injection.dart';
import 'package:vless_vpn_app/core/utils/app_log.dart';
import 'package:vless_vpn_app/core/utils/vpn_connection_waits.dart';
import 'package:vless_vpn_app/domain/usecases/get_split_tunnel_config.dart';
import 'package:vless_vpn_app/domain/usecases/reload_vpn.dart';
import 'package:vless_vpn_app/domain/entities/vpn_status.dart';
import 'package:vless_vpn_app/models/tunnel_config.dart';
import 'package:vless_vpn_app/presentation/blocs/vpn_connection/vpn_connection_bloc.dart';
import 'package:vless_vpn_app/services/vk_turn_proxy_service.dart';

/// Shared VK TURN 5-step connect pipeline for Nodes UI and notification entry.
class VkTurnConnectFlow {
  VkTurnConnectFlow._();

  static void _diag(String msg) => appLog('VkTurnDiag', msg);

  static void _ensureConnectActive(int session) {
    if (!VkTurnProxyService.instance.isConnectSessionActive(session)) {
      throw const VkTurnConnectAborted();
    }
  }

  static bool isVkVpnActive(VpnConnectionState vpnState) {
    return VkTurnProxyService.instance.isVkTurnVpnLive(
      vpnStatus: vpnState.vpnStatus.status,
      currentServer: vpnState.currentServer,
    );
  }

  static Future<void> run({
    required TunnelConfig config,
    required VpnConnectionBloc vpnBloc,
    required bool Function() isActive,
    required void Function(String title, String detail) onPhase,
    required void Function(VkTurnProxyStatus status, int peakRank) onStatus,
    void Function(String message, {required bool isError})? onMessage,
    int initialPeakRank = 0,
    bool calibrationMode = false,
  }) async {
    if (!Platform.isAndroid) {
      onMessage?.call(
        'VK TURN proxy доступен только на Android',
        isError: true,
      );
      return;
    }

    if (!config.isWgProfile) {
      onMessage?.call(
        'Импортируйте vk-turn:// через кнопку Add',
        isError: true,
      );
      return;
    }

    if (VkTurnProxyService.instance.isUserConnectInProgress) {
      await VkTurnProxyService.instance.abortConnectFlow();
    }
    if (vpnBloc.state.isConnected ||
        vpnBloc.state.vpnStatus.isConnecting ||
        vpnBloc.state.vpnStatus.status == VpnConnectionStatus.error) {
      vpnBloc.add(VpnDisconnectRequested());
      await waitForVpnBlocDisconnected(vpnBloc);
      await VkTurnProxyService.instance.stop();
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }

    final session = VkTurnProxyService.instance.beginConnectSession();
    var peakRank = initialPeakRank;

    void applyStatus(VkTurnProxyStatus status) {
      final rank = VkTurnProxyService.phaseRank(status.phase);
      if (rank > peakRank) peakRank = rank;
      onStatus(status, peakRank);
    }

    onPhase('Этап 1/5', 'Запуск VK TURN proxy (без VPN)…');

    try {
      _ensureConnectActive(session);
      final splitTunnel = await sl<GetSplitTunnelConfig>()();
      final server = VkTurnProxyService.instance.buildSyntheticServer(config);

      if (!isActive()) return;
      _ensureConnectActive(session);

      _diag('STEP 0 ensure bridge stopped');
      await VkTurnProxyService.instance.stop();
      _ensureConnectActive(session);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      _ensureConnectActive(session);

      _diag('STEP 1 start bridge (pre-VPN)');
      await VkTurnProxyService.instance.start(config);
      _ensureConnectActive(session);

      onPhase('Этап 1/5 · Relay', 'Ожидание UDP relay (127.0.0.1)…');

      await VkTurnProxyService.instance.waitUntilUdpListen(
        timeout: const Duration(seconds: 30),
        onProgress: applyStatus,
        shouldAbort: () =>
            !VkTurnProxyService.instance.isConnectSessionActive(session),
      );
      _ensureConnectActive(session);
      _diag(
        'STEP 1 udp_listen OK listen=${VkTurnProxyService.instance.bridgeListenAddr}',
      );

      onPhase('Этап 2/5', 'VK auth + TURN relay (прямой доступ в сеть)…');

      await VkTurnProxyService.instance.waitUntilStream0Ready(
        timeout: const Duration(seconds: 150),
        onProgress: applyStatus,
        shouldAbort: () =>
            !VkTurnProxyService.instance.isConnectSessionActive(session),
      );
      _ensureConnectActive(session);

      var status = await VkTurnProxyService.instance.getStatus();
      _diag(
        'STEP 2 TURN ready state=${status.state} turn_ips=${status.turnIps} '
        'phase=${status.phase}',
      );
      applyStatus(status);

      if (!isActive()) return;

      onPhase('Этап 3/5', 'VPN (TUN, без WG) — protect для TURN…');

      _diag('STEP 3 bootstrap VPN (TUN only, no WG)');
      vpnBloc.add(
        VpnConnectRequested(
          server: server,
          splitTunnelConfig: splitTunnel,
          vkTurnBootstrap: true,
        ),
      );

      await vpnBloc.stream
          .firstWhere(
            (s) =>
                s.isConnected ||
                s.vpnStatus.status == VpnConnectionStatus.error ||
                !VkTurnProxyService.instance.isConnectSessionActive(session),
          )
          .timeout(const Duration(seconds: 30));

      _ensureConnectActive(session);
      if (!isActive()) return;
      var vpnState = vpnBloc.state;
      if (!vpnState.isConnected) {
        _diag('STEP 3 VPN failed: ${vpnState.vpnStatus.errorMessage}');
        onPhase(
          'Ошибка VPN',
          vpnState.vpnStatus.errorMessage ?? 'Неизвестная ошибка',
        );
        await VkTurnProxyService.instance.stop();
        return;
      }

      onPhase('Этап 4/5', 'Protect TURN сокетов (VPN)…');

      final turnBypassSnapshot = List<String>.from(status.turnIps);
      VkTurnProxyService.instance.setTurnBypassOverride(turnBypassSnapshot);

      _diag('STEP 4 reattachVpnProtect (keep TURN relay alive)');
      var needsBridgeRestart = false;
      try {
        await VkTurnProxyService.instance.reattachVpnProtect();
        await Future<void>.delayed(const Duration(milliseconds: 500));
        status = await VkTurnProxyService.instance.getStatus();
        if (status.readyStreams < 1 || status.listenAddr.isEmpty) {
          needsBridgeRestart = true;
        }
      } catch (e) {
        _diag('STEP 4 reattachVpnProtect failed: $e');
        needsBridgeRestart = true;
      }

      if (needsBridgeRestart) {
        onPhase('Этап 4/5', 'Перезапуск TURN с protect…');
        _diag('STEP 4 full bridge restart');
        await VkTurnProxyService.instance.restartAfterVpnUp(config);
        _ensureConnectActive(session);

        await VkTurnProxyService.instance.waitUntilUdpListen(
          timeout: const Duration(seconds: 30),
          onProgress: applyStatus,
          shouldAbort: () =>
              !VkTurnProxyService.instance.isConnectSessionActive(session),
        );
        _ensureConnectActive(session);

        onPhase('Этап 4/5', 'TURN stream 0 (остальные — в фоне)…');

        await VkTurnProxyService.instance.waitUntilStream0Ready(
          timeout: const Duration(seconds: 150),
          onProgress: applyStatus,
          shouldAbort: () =>
              !VkTurnProxyService.instance.isConnectSessionActive(session),
        );
        _ensureConnectActive(session);

        status = await VkTurnProxyService.instance.getStatus();
        VkTurnProxyService.instance.setTurnBypassOverride(
          List<String>.from(status.turnIps),
        );
      }

      _diag(
        'STEP 4 ready streams=${status.readyStreams} listen=${status.listenAddr} '
        'turn_ips=${status.turnIps}',
      );
      applyStatus(status);

      if (status.readyStreams < 1 || status.listenAddr.isEmpty) {
        throw StateError(
          'TURN relay не готов для WireGuard (stream0=${status.readyStreams})',
        );
      }

      onPhase('Этап 5/5', 'Активация WireGuard (sing-box → relay)…');

      _diag(
        'STEP 5 reloadVpn (WG → ${VkTurnProxyService.instance.bridgeListenAddr})',
      );
      await sl<ReloadVpn>()(server);
      _ensureConnectActive(session);

      await Future<void>.delayed(const Duration(milliseconds: 1200));
      _ensureConnectActive(session);

      status = await VkTurnProxyService.instance.getStatus();
      if (status.readyStreams < 1) {
        throw StateError('TURN stream 0 lost after WireGuard activation');
      }

      if (!isActive()) return;
      vpnState = vpnBloc.state;
      final turnIps = status.turnIps.join(', ');

      if (vpnState.isConnected) {
        _diag('DONE connected turn=$turnIps relay=${status.listenAddr}');
        status = await VkTurnProxyService.instance.getStatus();
        applyStatus(status);
        if (!calibrationMode) {
          final warmupSec = ((config.streamCount - 1) * 0.2 + 25).ceil();
          if (status.readyStreams < config.streamCount) {
            onMessage?.call(
              'Туннель полностью поднимется в течение ~$warmupSec с',
              isError: false,
            );
          }
          await VkTurnProxyService.instance.enableNetworkMonitoring();
        }
      } else if (vpnState.vpnStatus.status == VpnConnectionStatus.error) {
        onPhase(
          'Ошибка VPN',
          vpnState.vpnStatus.errorMessage ?? 'Неизвестная ошибка',
        );
      }
    } on VkTurnConnectAborted {
      _diag('connect aborted (session $session)');
    } catch (e) {
      if (!VkTurnProxyService.instance.isConnectSessionActive(session)) return;
      _diag('ERROR: $e');
      if (!isActive()) return;
      final msg = '$e';
      if (msg.toLowerCase().contains('captcha')) {
        final status = await VkTurnProxyService.instance.getStatus();
        applyStatus(status);
        return;
      }
      onPhase('Ошибка', VkTurnProxyService.formatUserError(msg));
      onMessage?.call(VkTurnProxyService.formatUserError('$e'), isError: true);
      await VkTurnProxyService.instance.stop();
      if (isVkVpnActive(vpnBloc.state)) {
        vpnBloc.add(VpnDisconnectRequested());
      }
    } finally {
      VkTurnProxyService.instance.clearTurnBypassOverride();
      if (VkTurnProxyService.instance.isConnectSessionActive(session)) {
        final vkConnected = isVkVpnActive(vpnBloc.state);
        final bridgeStatus = await VkTurnProxyService.instance.getStatus();
        VkTurnProxyService.instance.finishConnectSession(
          keepCaptchaPresentation: vkConnected ||
              bridgeStatus.captchaRequired ||
              calibrationMode,
        );
      }
    }
  }
}
