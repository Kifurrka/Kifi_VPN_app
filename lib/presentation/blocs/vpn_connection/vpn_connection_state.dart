part of 'vpn_connection_bloc.dart';

class VpnConnectionState extends Equatable {
  final VpnStatus vpnStatus;
  final Server? currentServer;
  final String? errorMessage;
  final Duration connectedDuration;
  final int uploadBytesPerSec;
  final int downloadBytesPerSec;
  final int totalUploadBytes;
  final int totalDownloadBytes;

  const VpnConnectionState({
    required this.vpnStatus,
    this.currentServer,
    this.errorMessage,
    this.connectedDuration = Duration.zero,
    this.uploadBytesPerSec = 0,
    this.downloadBytesPerSec = 0,
    this.totalUploadBytes = 0,
    this.totalDownloadBytes = 0,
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
    int? totalUploadBytes,
    int? totalDownloadBytes,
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
      totalUploadBytes: totalUploadBytes ?? this.totalUploadBytes,
      totalDownloadBytes: totalDownloadBytes ?? this.totalDownloadBytes,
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
        totalUploadBytes,
        totalDownloadBytes,
      ];
}
