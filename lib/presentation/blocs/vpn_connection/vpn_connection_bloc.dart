import 'dart:async';
import 'dart:developer' as dev;
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vless_vpn_app/services/vk_turn_proxy_service.dart';
import 'package:vless_vpn_app/services/vpn_reconnect_notification_service.dart';
import 'package:vless_vpn_app/core/errors/exceptions.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/entities/split_tunnel_rule.dart';
import 'package:vless_vpn_app/domain/entities/vpn_status.dart';
import 'package:vless_vpn_app/domain/repositories/server_repository.dart';
import 'package:vless_vpn_app/domain/usecases/connect_vpn.dart';
import 'package:vless_vpn_app/domain/usecases/disconnect_vpn.dart';
import 'package:vless_vpn_app/domain/usecases/get_vpn_status.dart';
import 'package:vless_vpn_app/domain/usecases/get_vpn_status_stream.dart';
import 'package:vless_vpn_app/domain/usecases/get_vpn_traffic_stream.dart';
import 'package:vless_vpn_app/domain/usecases/reload_vpn.dart';

part 'vpn_connection_event.dart';
part 'vpn_connection_state.dart';

class VpnConnectionBloc extends Bloc<VpnConnectionEvent, VpnConnectionState> {
  static const _tag = 'VpnConnectionBloc';

  final ConnectVpn connectVpn;
  final DisconnectVpn disconnectVpn;
  final ReloadVpn reloadVpn;
  final GetVpnStatus getVpnStatus;
  final GetVpnStatusStream getVpnStatusStream;
  final GetVpnTrafficStream getVpnTrafficStream;
  final ServerRepository serverRepository;

  StreamSubscription<VpnStatus>? _statusSubscription;
  StreamSubscription<({int upload, int download})>? _trafficSubscription;
  Timer? _durationTimer;
  Duration _elapsed = Duration.zero;
  int _switchGeneration = 0;

  VpnConnectionBloc({
    required this.connectVpn,
    required this.disconnectVpn,
    required this.reloadVpn,
    required this.getVpnStatus,
    required this.getVpnStatusStream,
    required this.getVpnTrafficStream,
    required this.serverRepository,
  }) : super(VpnConnectionState.initial()) {
    on<VpnConnectRequested>(_onConnectRequested);
    on<VpnDisconnectRequested>(_onDisconnectRequested);
    on<VpnSwitchServerRequested>(_onSwitchServerRequested);
    on<VpnStatusUpdated>(_onStatusUpdated);
    on<VpnTrafficUpdated>(_onTrafficUpdated);
    on<VpnTimerTicked>(_onTimerTicked);

    _log('VpnConnectionBloc created — subscribing to status & traffic streams');
    _subscribeToStatus();
    _subscribeToTraffic();
  }

  void _subscribeToStatus() {
    _statusSubscription?.cancel();
    _statusSubscription = getVpnStatusStream().listen(
      (status) {
        _log('Status stream event → ${status.status}${status.errorMessage != null ? " | error: ${status.errorMessage}" : ""}');
        add(VpnStatusUpdated(status));
      },
      onError: (Object e, StackTrace st) {
        _logError('Status stream ERROR: $e\n$st');
      },
      onDone: () => _log('Status stream closed (onDone)'),
    );
    _log('Status stream subscription active');
  }

  void _subscribeToTraffic() {
    _trafficSubscription?.cancel();
    _trafficSubscription = getVpnTrafficStream().listen(
      (stats) {
        add(VpnTrafficUpdated(upload: stats.upload, download: stats.download));
      },
      onError: (Object e, StackTrace st) {
        _logError('Traffic stream ERROR: $e\n$st');
      },
      onDone: () => _log('Traffic stream closed (onDone)'),
    );
    _log('Traffic stream subscription active');
  }

  Future<void> _onConnectRequested(
    VpnConnectRequested event,
    Emitter<VpnConnectionState> emit,
  ) async {
    _log('>>> VpnConnectRequested | server=${event.server.name} (${event.server.address}:${event.server.port})');

    if (state.vpnStatus.isConnecting) {
      _log('Ignoring duplicate connect — already connecting');
      return;
    }

    if (!event.server.isVkTurnTunnel && !event.vkTurnBootstrap) {
      if (VkTurnProxyService.instance.isUserConnectInProgress ||
          VkTurnProxyService.instance.isBridgeActive) {
        _log('Aborting in-flight VK TURN before regular connect');
        await VkTurnProxyService.instance.abortConnectFlow();
      }
    }

    // Optimistically mark connecting so the UI (e.g. the olcRTC tile pulse)
    // reacts immediately — for olcRTC the native VPN service only starts after
    // the engine handshake, so waiting for the native "connecting" status would
    // leave the tap without feedback for seconds.
    emit(state.copyWith(
      currentServer: event.server,
      vpnStatus: const VpnStatus(status: VpnConnectionStatus.connecting),
      clearError: true,
    ));

    try {
      _log('Saving selected server ID: ${event.server.id}');
      await serverRepository.setSelectedServerId(event.server.id);

      _log('Calling connectVpn use case...');
      await connectVpn(
        event.server,
        event.splitTunnelConfig,
        vkTurnBootstrap: event.vkTurnBootstrap,
      );
      _log('connectVpn use case returned — syncing status from native');
      await _waitForNativeStatus(VpnConnectionStatus.connected);
    } catch (e, st) {
      _logError('VpnConnectRequested ERROR: $e\n$st');
      final msg = _friendlyConnectError(e);
      emit(state.copyWith(
        vpnStatus: VpnStatus(
          status: VpnConnectionStatus.error,
          errorMessage: msg,
        ),
        errorMessage: msg,
      ));
    }
  }

  /// Maps known exceptions to user-facing text; falls back to the raw string.
  static String _friendlyConnectError(Object e) {
    if (e is OlcrtcRoomGoneException) {
      return 'Комната olcRTC закрылась — нажмите ещё раз, чтобы создать новую';
    }
    return e.toString();
  }

  Future<void> _onDisconnectRequested(
    VpnDisconnectRequested event,
    Emitter<VpnConnectionState> emit,
  ) async {
    _log('>>> VpnDisconnectRequested');

    if (state.vpnStatus.status == VpnConnectionStatus.disconnecting) {
      _log('Disconnect already in progress — ensuring VK bridge stops');
      if (VkTurnProxyService.instance.isBridgeActive) {
        await VkTurnProxyService.instance.stop();
      }
      await _waitForNativeStatus(
        VpnConnectionStatus.disconnected,
        timeout: const Duration(seconds: 8),
      );
      return;
    }

    _stopTimer();
    unawaited(VpnReconnectNotificationService.dismiss());

    try {
      VkTurnProxyService.instance.cancelConnectSession();

      final needsVkStop = state.currentServer?.isVkTurnTunnel == true ||
          VkTurnProxyService.instance.isBridgeActive;

      if (event.nativeTunnelAlreadyStopped) {
        if (needsVkStop) {
          await VkTurnProxyService.instance.stop();
        }
      } else {
        await Future.wait<void>([
          disconnectVpn(),
          if (needsVkStop) VkTurnProxyService.instance.stop(),
        ]);
      }
      _log('disconnectVpn returned OK');
      await _waitForNativeStatus(
        VpnConnectionStatus.disconnected,
        timeout: const Duration(seconds: 8),
      );
    } catch (e, st) {
      _logError('VpnDisconnectRequested ERROR: $e\n$st');
      emit(state.copyWith(
        vpnStatus: VpnStatus(
          status: VpnConnectionStatus.error,
          errorMessage: e.toString(),
        ),
        errorMessage: e.toString(),
      ));
    }
  }

  Future<void> _onSwitchServerRequested(
    VpnSwitchServerRequested event,
    Emitter<VpnConnectionState> emit,
  ) async {
    if (event.server.id == state.currentServer?.id) return;

    final generation = ++_switchGeneration;
    _log('>>> VpnSwitchServerRequested | server=${event.server.name}');

    final priorServer = state.currentServer;
    final wasConnected = state.isConnected;
    final leavingVk = priorServer?.isVkTurnTunnel == true ||
        VkTurnProxyService.instance.isBridgeActive;

    if (!event.server.isVkTurnTunnel && leavingVk) {
      _log('Stopping VK TURN bridge before switching to regular server');
      await VkTurnProxyService.instance.abortConnectFlow();
    }

    emit(state.copyWith(
      currentServer: event.server,
      clearError: true,
    ));

    await serverRepository.setSelectedServerId(event.server.id);

    if (!wasConnected) return;

    // Full disconnect+connect is more reliable than hot reload when switching nodes.
    await _reconnectToServer(event, emit, generation: generation);
  }

  Future<void> _reconnectToServer(
    VpnSwitchServerRequested event,
    Emitter<VpnConnectionState> emit, {
    required int generation,
  }) async {
    _stopTimer();
    try {
      if (!event.server.isVkTurnTunnel) {
        await VkTurnProxyService.instance.abortConnectFlow();
      }

      final needsVkStop = VkTurnProxyService.instance.isBridgeActive;
      await Future.wait<void>([
        disconnectVpn(),
        if (needsVkStop) VkTurnProxyService.instance.stop(),
      ]);
      await _waitForNativeStatus(
        VpnConnectionStatus.disconnected,
        timeout: const Duration(seconds: 10),
      );
      if (generation != _switchGeneration) return;

      await connectVpn(event.server, event.splitTunnelConfig);
      if (generation != _switchGeneration) return;

      await _waitForNativeStatus(VpnConnectionStatus.connected);
    } catch (e, st) {
      if (generation != _switchGeneration) return;
      _logError('Reconnect after switch ERROR: $e\n$st');
      emit(state.copyWith(
        vpnStatus: VpnStatus(
          status: VpnConnectionStatus.error,
          errorMessage: e.toString(),
        ),
        errorMessage: e.toString(),
      ));
    }
  }

  /// Polls native status until [target] or timeout. Falls back to a one-shot
  /// sync so the UI never stays stuck in a transitional state.
  Future<void> _waitForNativeStatus(
    VpnConnectionStatus target, {
    Duration timeout = const Duration(seconds: 20),
    Duration pollInterval = const Duration(milliseconds: 250),
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      try {
        final status = await getVpnStatus();
        if (status.status == target) {
          add(VpnStatusUpdated(status));
          return;
        }
      } catch (e) {
        _logError('_waitForNativeStatus poll error: $e');
      }
      await Future.delayed(pollInterval);
    }
    await _syncNativeStatus();
  }

  Future<void> _syncNativeStatus() async {
    try {
      final status = await getVpnStatus();
      add(VpnStatusUpdated(status));
    } catch (e) {
      _logError('_syncNativeStatus error: $e');
    }
  }

  void _onStatusUpdated(
    VpnStatusUpdated event,
    Emitter<VpnConnectionState> emit,
  ) {
    _log('_onStatusUpdated → ${event.vpnStatus.status}'
        ' (was: ${state.vpnStatus.status})');

    if (event.vpnStatus.isConnected && !state.isConnected) {
      _log('Transition to CONNECTED — starting duration timer');
      _startTimer();
    } else if (event.vpnStatus.isDisconnected && !event.vpnStatus.isConnecting) {
      _log('Transition to DISCONNECTED — stopping timer');
      _stopTimer();
      _elapsed = Duration.zero;
      unawaited(VpnReconnectNotificationService.dismiss());
    }

    if (event.vpnStatus.status == VpnConnectionStatus.error) {
      _logError('VPN error state: ${event.vpnStatus.errorMessage}');
    }

    final disconnected =
        event.vpnStatus.isDisconnected && !event.vpnStatus.isConnecting;

    emit(state.copyWith(
      vpnStatus: event.vpnStatus,
      clearError: event.vpnStatus.isConnected,
      connectedDuration: disconnected ? Duration.zero : null,
      uploadBytesPerSec: disconnected ? 0 : null,
      downloadBytesPerSec: disconnected ? 0 : null,
      totalUploadBytes: disconnected ? 0 : null,
      totalDownloadBytes: disconnected ? 0 : null,
    ));
  }

  void _onTrafficUpdated(
    VpnTrafficUpdated event,
    Emitter<VpnConnectionState> emit,
  ) {
    if (!state.isConnected) return;

    emit(state.copyWith(
      uploadBytesPerSec: event.upload,
      downloadBytesPerSec: event.download,
      totalUploadBytes: state.totalUploadBytes + event.upload,
      totalDownloadBytes: state.totalDownloadBytes + event.download,
    ));
  }

  void _onTimerTicked(
    VpnTimerTicked event,
    Emitter<VpnConnectionState> emit,
  ) {
    emit(state.copyWith(connectedDuration: event.duration));
  }

  void _startTimer() {
    _durationTimer?.cancel();
    _elapsed = Duration.zero;
    _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _elapsed += const Duration(seconds: 1);
      add(VpnTimerTicked(_elapsed));
    });
  }

  void _stopTimer() {
    _durationTimer?.cancel();
    _durationTimer = null;
  }

  @override
  Future<void> close() {
    _log('VpnConnectionBloc closing');
    _statusSubscription?.cancel();
    _trafficSubscription?.cancel();
    _durationTimer?.cancel();
    return super.close();
  }

  static void _log(String msg) =>
      dev.log(msg, name: _tag, level: 800);

  static void _logError(String msg) =>
      dev.log(msg, name: _tag, level: 1000);
}
