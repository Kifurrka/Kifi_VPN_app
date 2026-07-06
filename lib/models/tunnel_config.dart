import 'package:vless_vpn_app/core/constants/app_constants.dart';

class TunnelConfig {
  final String serverAddress;
  final String sessionUuid;
  final String vkCallLink;
  final String wgPrivateKey;
  final String wgPeerPublicKey;
  final String wgLocalAddress;
  final bool useWb;
  final int streamCount;
  final bool turnUdp;
  final String turnHostOverride;
  final String turnPortOverride;
  final bool manualCaptcha;
  final bool debug;
  final bool noDtls;
  final int mtu;
  final int turnPort;
  final String turnMode;
  final String turnPeerType;
  final String profileName;
  final String dnsServer;

  const TunnelConfig({
    required this.serverAddress,
    required this.sessionUuid,
    required this.vkCallLink,
    this.wgPrivateKey = '',
    this.wgPeerPublicKey = '',
    this.wgLocalAddress = '10.0.0.2/32',
    this.useWb = false,
    this.streamCount = AppConstants.vkTurnProxyDefaultStreams,
    this.turnUdp = false,
    this.turnHostOverride = '',
    this.turnPortOverride = '',
    this.manualCaptcha = false,
    this.debug = false,
    this.noDtls = false,
    this.mtu = AppConstants.vkTurnProxyMtu,
    this.turnPort = 56000,
    this.turnMode = 'vk_link',
    this.turnPeerType = 'proxy_v2',
    this.profileName = '',
    this.dnsServer = AppConstants.vkTurnProxyDefaultDns,
  });

  bool get isWgProfile =>
      wgPrivateKey.isNotEmpty &&
      wgPeerPublicKey.isNotEmpty &&
      serverAddress.isNotEmpty &&
      (turnMode == 'wb' || vkCallLink.isNotEmpty);

  /// Maps turn_peer_type to Go bridge flags (wireguard-turn-android compatible).
  bool get bridgeV1 => turnPeerType == 'proxy_v1';

  bool get bridgeNoDtls => noDtls || turnPeerType == 'wireguard';

  /// VPS vk-turn-proxy server (`-peer` in upstream CLI), NOT the VK TURN port.
  String get peerAddr {
    final host = serverAddress.trim();
    if (host.contains(':')) return host;
    final port = turnPort > 0 ? turnPort : AppConstants.vkTurnProxyServerPort;
    return '$host:$port';
  }

  String get displayName =>
      profileName.isNotEmpty ? profileName : 'VK TURN';

  TunnelConfig forConnect() {
    final clamped = streamCount.clamp(1, AppConstants.vkTurnProxyMaxStreams);
    if (clamped == streamCount) return this;
    return copyWith(streamCount: clamped);
  }

  TunnelConfig copyWith({
    String? serverAddress,
    String? sessionUuid,
    String? vkCallLink,
    String? wgPrivateKey,
    String? wgPeerPublicKey,
    String? wgLocalAddress,
    bool? useWb,
    int? streamCount,
    bool? turnUdp,
    String? turnHostOverride,
    String? turnPortOverride,
    bool? manualCaptcha,
    bool? debug,
    bool? noDtls,
    int? mtu,
    int? turnPort,
    String? turnMode,
    String? turnPeerType,
    String? profileName,
    String? dnsServer,
  }) {
    return TunnelConfig(
      serverAddress: serverAddress ?? this.serverAddress,
      sessionUuid: sessionUuid ?? this.sessionUuid,
      vkCallLink: vkCallLink ?? this.vkCallLink,
      wgPrivateKey: wgPrivateKey ?? this.wgPrivateKey,
      wgPeerPublicKey: wgPeerPublicKey ?? this.wgPeerPublicKey,
      wgLocalAddress: wgLocalAddress ?? this.wgLocalAddress,
      useWb: useWb ?? this.useWb,
      streamCount: streamCount ?? this.streamCount,
      turnUdp: turnUdp ?? this.turnUdp,
      turnHostOverride: turnHostOverride ?? this.turnHostOverride,
      turnPortOverride: turnPortOverride ?? this.turnPortOverride,
      manualCaptcha: manualCaptcha ?? this.manualCaptcha,
      debug: debug ?? this.debug,
      noDtls: noDtls ?? this.noDtls,
      mtu: mtu ?? this.mtu,
      turnPort: turnPort ?? this.turnPort,
      turnMode: turnMode ?? this.turnMode,
      turnPeerType: turnPeerType ?? this.turnPeerType,
      profileName: profileName ?? this.profileName,
      dnsServer: dnsServer ?? this.dnsServer,
    );
  }
}

class VkTurnProxyStatus {
  final String state;
  final String phase;
  final String detail;
  final String sessionId;
  final String listenAddr;
  final List<String> turnIps;
  final String lastError;
  final bool ready;
  final int readyStreams;
  final String redirectUri;

  const VkTurnProxyStatus({
    required this.state,
    this.phase = '',
    this.detail = '',
    required this.sessionId,
    this.listenAddr = '',
    required this.turnIps,
    required this.lastError,
    required this.ready,
    this.readyStreams = 0,
    this.redirectUri = '',
  });

  factory VkTurnProxyStatus.fromJson(Map<String, dynamic> json) {
    final ipsRaw = json['turn_ips'];
    return VkTurnProxyStatus(
      state: json['state'] as String? ?? 'idle',
      phase: json['phase'] as String? ?? '',
      detail: json['detail'] as String? ?? '',
      sessionId: json['session_id'] as String? ?? '',
      listenAddr: json['listen_addr'] as String? ?? '',
      turnIps: ipsRaw is List
          ? ipsRaw.map((e) => e.toString()).toList()
          : const [],
      lastError: json['last_error'] as String? ?? '',
      ready: json['ready'] as bool? ?? false,
      readyStreams: json['ready_streams'] as int? ?? 0,
      redirectUri: json['redirect_uri'] as String? ?? '',
    );
  }

  bool get captchaRequired => state == 'captcha_required';

  static const idle = VkTurnProxyStatus(
    state: 'idle',
    sessionId: '',
    turnIps: [],
    lastError: '',
    ready: false,
    readyStreams: 0,
  );
}
