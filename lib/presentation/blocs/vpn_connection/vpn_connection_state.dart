part of 'vpn_connection_bloc.dart';

class VpnConnectionState extends Equatable {
  final VpnStatus vpnStatus;
  final Server? currentServer;
  final String? errorMessage;
  final Duration connectedDuration;
  final int uploadBytesPerSec;
  final int downloadBytesPerSec;

  const VpnConnectionState({
    required this.vpnStatus,
    this.currentServer,
    this.errorMessage,
    this.connectedDuration = Duration.zero,
    this.uploadBytesPerSec = 0,
    this.downloadBytesPerSec = 0,
  });

  factory VpnConnectionState.initial() => const VpnConnectionState(
        vpnStatus: VpnStatus.initial,
      );

  bool get isConnected => vpnStatus.isConnected;
  bool get isConnecting => vpnStatus.isConnecting;

  VpnConnectionState copyWith({
    VpnStatus? vpnStatus,
    Server? currentServer,
    String? errorMessage,
    Duration? connectedDuration,
    int? uploadBytesPerSec,
    int? downloadBytesPerSec,
    bool clearError = false,
    bool clearServer = false,
  }) {
    return VpnConnectionState(
      vpnStatus: vpnStatus ?? this.vpnStatus,
      currentServer: clearServer ? null : (currentServer ?? this.currentServer),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      connectedDuration: connectedDuration ?? this.connectedDuration,
      uploadBytesPerSec: uploadBytesPerSec ?? this.uploadBytesPerSec,
      downloadBytesPerSec: downloadBytesPerSec ?? this.downloadBytesPerSec,
    );
  }

  @override
  List<Object?> get props => [
        vpnStatus.status,
        currentServer,
        errorMessage,
        connectedDuration,
        uploadBytesPerSec,
        downloadBytesPerSec,
      ];
}
