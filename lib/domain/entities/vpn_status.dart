enum VpnConnectionStatus {
  disconnected,
  connecting,
  connected,
  disconnecting,
  error,
}

class VpnStatus {
  final VpnConnectionStatus status;
  final String? errorMessage;
  final Duration? connectedDuration;
  final int uploadBytes;
  final int downloadBytes;

  const VpnStatus({
    required this.status,
    this.errorMessage,
    this.connectedDuration,
    this.uploadBytes = 0,
    this.downloadBytes = 0,
  });

  static const VpnStatus initial = VpnStatus(status: VpnConnectionStatus.disconnected);

  bool get isConnected => status == VpnConnectionStatus.connected;
  bool get isConnecting => status == VpnConnectionStatus.connecting;
  bool get isDisconnected =>
      status == VpnConnectionStatus.disconnected ||
      status == VpnConnectionStatus.error;

  VpnStatus copyWith({
    VpnConnectionStatus? status,
    String? errorMessage,
    Duration? connectedDuration,
    int? uploadBytes,
    int? downloadBytes,
  }) {
    return VpnStatus(
      status: status ?? this.status,
      errorMessage: errorMessage,
      connectedDuration: connectedDuration ?? this.connectedDuration,
      uploadBytes: uploadBytes ?? this.uploadBytes,
      downloadBytes: downloadBytes ?? this.downloadBytes,
    );
  }

  @override
  String toString() => 'VpnStatus($status)';
}
