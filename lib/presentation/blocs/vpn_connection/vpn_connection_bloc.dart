import 'dart:async';
import 'dart:developer' as dev;
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/entities/split_tunnel_rule.dart';
import 'package:vless_vpn_app/domain/entities/vpn_status.dart';
import 'package:vless_vpn_app/domain/repositories/server_repository.dart';
import 'package:vless_vpn_app/domain/usecases/connect_vpn.dart';
import 'package:vless_vpn_app/domain/usecases/disconnect_vpn.dart';
import 'package:vless_vpn_app/domain/usecases/get_vpn_status_stream.dart';

part 'vpn_connection_event.dart';
part 'vpn_connection_state.dart';

class VpnConnectionBloc extends Bloc<VpnConnectionEvent, VpnConnectionState> {
  static const _tag = 'VpnConnectionBloc';

  final ConnectVpn connectVpn;
  final DisconnectVpn disconnectVpn;
  final GetVpnStatusStream getVpnStatusStream;
  final ServerRepository serverRepository;

  StreamSubscription<VpnStatus>? _statusSubscription;
  Timer? _durationTimer;
  Duration _elapsed = Duration.zero;

  VpnConnectionBloc({
    required this.connectVpn,
    required this.disconnectVpn,
    required this.getVpnStatusStream,
    required this.serverRepository,
  }) : super(VpnConnectionState.initial()) {
    on<VpnConnectRequested>(_onConnectRequested);
    on<VpnDisconnectRequested>(_onDisconnectRequested);
    on<VpnStatusUpdated>(_onStatusUpdated);
    on<VpnTrafficUpdated>(_onTrafficUpdated);
    on<VpnTimerTicked>(_onTimerTicked);

    _log('VpnConnectionBloc created — subscribing to status stream');
    _subscribeToStatus();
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

  Future<void> _onConnectRequested(
    VpnConnectRequested event,
    Emitter<VpnConnectionState> emit,
  ) async {
    _log('>>> VpnConnectRequested | server=${event.server.name} (${event.server.address}:${event.server.port})');

    emit(state.copyWith(
      vpnStatus: const VpnStatus(status: VpnConnectionStatus.connecting),
      currentServer: event.server,
      clearError: true,
    ));

    try {
      _log('Saving selected server ID: ${event.server.id}');
      await serverRepository.setSelectedServerId(event.server.id);

      _log('Calling connectVpn use case...');
      await connectVpn(event.server, event.splitTunnelConfig);
      _log('connectVpn use case returned — waiting for status stream event');
    } catch (e, st) {
      _logError('VpnConnectRequested ERROR: $e\n$st');
      emit(state.copyWith(
        vpnStatus: VpnStatus(
          status: VpnConnectionStatus.error,
          errorMessage: e.toString(),
        ),
        errorMessage: e.toString(),
      ));
    }
  }

  Future<void> _onDisconnectRequested(
    VpnDisconnectRequested event,
    Emitter<VpnConnectionState> emit,
  ) async {
    _log('>>> VpnDisconnectRequested');
    emit(state.copyWith(
      vpnStatus: const VpnStatus(status: VpnConnectionStatus.disconnecting),
    ));
    _stopTimer();

    try {
      await disconnectVpn();
      _log('disconnectVpn returned OK');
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
    }

    if (event.vpnStatus.status == VpnConnectionStatus.error) {
      _logError('VPN error state: ${event.vpnStatus.errorMessage}');
    }

    emit(state.copyWith(
      vpnStatus: event.vpnStatus,
      clearError: event.vpnStatus.isConnected,
      connectedDuration: event.vpnStatus.isDisconnected ? Duration.zero : null,
    ));
  }

  void _onTrafficUpdated(
    VpnTrafficUpdated event,
    Emitter<VpnConnectionState> emit,
  ) {
    emit(state.copyWith(
      uploadBytesPerSec: event.upload,
      downloadBytesPerSec: event.download,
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
    _durationTimer?.cancel();
    return super.close();
  }

  static void _log(String msg) =>
      dev.log(msg, name: _tag, level: 800);

  static void _logError(String msg) =>
      dev.log(msg, name: _tag, level: 1000);
}
