import 'package:equatable/equatable.dart';

/// Proxy server configuration (VLESS, VMess, Trojan, Hysteria2, TUIC).
class Server extends Equatable {
  static const String protocolVless = 'vless';
  static const String protocolVmess = 'vmess';
  static const String protocolHysteria2 = 'hysteria2';
  static const String protocolTrojan = 'trojan';
  static const String protocolTuic = 'tuic';

  /// VK TURN proxy tunnel (legacy WireGuard path).
  static const String protocolVkTurnProxy = 'vk_turn_proxy';

  /// olcRTC transport (WebRTC vp8channel/datachannel over SOCKS).
  static const String protocolOlcrtc = 'olcrtc';

  final String id;
  final String name;
  final String address;
  final int port;
  final String uuid;
  final String flow;
  final String security;
  final String publicKey;
  final String shortId;
  final String fingerprint;
  final String serverName;
  final String spiderX;
  final String network;
  /// gRPC service name (only relevant when network == 'grpc').
  final String serviceName;
  /// Group key for UI: `direct` for manual links, host/sub id for subscription imports.
  final String sourceGroup;
  final DateTime addedAt;

  final String protocol;
  /// WebSocket path (VMess / Trojan+WS) or XHTTP path.
  final String wsPath;
  /// WebSocket Host header (VMess / Trojan+WS) or XHTTP host.
  final String wsHost;
  /// XHTTP mode: stream-one, stream-up, packet-up, auto.
  final String xhttpMode;
  /// Raw JSON from share-link `extra=` (XHTTP tuning: scMaxEachPostBytes, xmux, …).
  final String xhttpExtra;
  /// VMess alterId (`aid`).
  final int alterId;
  /// VMess encryption method (`scy` / sing-box `security`).
  final String encryption;

  /// Trojan / Hysteria2 / TUIC password.
  final String password;
  /// TLS `insecure` / `allowInsecure`.
  final bool tlsInsecure;
  /// Hysteria2 obfs type (e.g. salamander).
  final String obfsType;
  /// Hysteria2 obfs password.
  final String obfsPassword;
  /// TUIC congestion control (bbr, cubic, new_reno).
  final String congestionControl;
  /// TLS ALPN csv (TUIC default h3).
  final String alpn;
  /// TUIC udp_over_stream.
  final bool udpOverStream;
  /// TUIC zero_rtt_handshake.
  final bool zeroRttHandshake;
  /// Hysteria2 multi-port range (`mport` query, csv).
  final String serverPorts;
  /// Hysteria2 upload cap in Mbps.
  final int upMbps;
  /// Hysteria2 download cap in Mbps.
  final int downMbps;
  /// TLS certificate pin SHA256 (Hysteria2).
  final String pinSha256;
  /// True when user edited config in the inspector — skip subscription overwrite.
  final bool userEdited;

  Server({
    required this.id,
    required this.name,
    required this.address,
    required this.port,
    required this.uuid,
    this.flow = '',
    this.security = 'reality',
    this.publicKey = '',
    this.shortId = '',
    this.fingerprint = 'chrome',
    this.serverName = '',
    this.spiderX = '',
    this.network = 'tcp',
    this.serviceName = '',
    this.sourceGroup = 'direct',
    this.protocol = protocolVless,
    this.wsPath = '',
    this.wsHost = '',
    this.xhttpMode = '',
    this.xhttpExtra = '',
    this.alterId = 0,
    this.encryption = 'auto',
    this.password = '',
    this.tlsInsecure = false,
    this.obfsType = '',
    this.obfsPassword = '',
    this.congestionControl = 'bbr',
    this.alpn = '',
    this.udpOverStream = false,
    this.zeroRttHandshake = false,
    this.serverPorts = '',
    this.upMbps = 0,
    this.downMbps = 0,
    this.pinSha256 = '',
    this.userEdited = false,
    DateTime? addedAt,
  }) : addedAt = addedAt ?? DateTime.now();

  bool get isVless => protocol == protocolVless;
  bool get isVmess => protocol == protocolVmess;
  bool get isHysteria2 => protocol == protocolHysteria2;
  bool get isTrojan => protocol == protocolTrojan;
  bool get isTuic => protocol == protocolTuic;
  bool get isVkTurnProxy => protocol == protocolVkTurnProxy;
  bool get isVkTurnTunnel => isVkTurnProxy;
  bool get isOlcrtc => protocol == protocolOlcrtc;

  /// UDP/QUIC protocols — TCP socket ping is invalid.
  bool get isQuicProtocol => isHysteria2 || isTuic;

  /// XHTTP needs HTTP HEAD through mixed inbound — sing-box batch urltest is unreliable.
  bool get needsHeadProbeLatency => isVless && network == 'xhttp';

  String get displayProtocolLabel => switch (protocol) {
        protocolVmess => 'VMESS',
        protocolHysteria2 || 'hy2' => 'HYSTERIA2',
        protocolTrojan => 'TROJAN',
        protocolTuic => 'TUIC',
        _ => 'VLESS',
      };

  String get displayTransportLabel => switch (protocol) {
        protocolHysteria2 || 'hy2' || protocolTuic => 'QUIC',
        _ => switch (network) {
            '' => 'TCP',
            'xhttp' => 'XHTTP',
            _ => network.toUpperCase(),
          },
      };

  List<String> get displayProtocolTags {
    final tags = <String>[displayProtocolLabel];
    if (security.isNotEmpty) tags.add(security.toUpperCase());
    tags.add(displayTransportLabel);
    if ((protocol == protocolHysteria2 || protocol == 'hy2') &&
        obfsType.isNotEmpty) {
      tags.add('OBFS');
    }
    return tags;
  }

  Server copyWith({
    String? id,
    String? name,
    String? address,
    int? port,
    String? uuid,
    String? flow,
    String? security,
    String? publicKey,
    String? shortId,
    String? fingerprint,
    String? serverName,
    String? spiderX,
    String? network,
    String? serviceName,
    String? sourceGroup,
    String? protocol,
    String? wsPath,
    String? wsHost,
    String? xhttpMode,
    String? xhttpExtra,
    int? alterId,
    String? encryption,
    String? password,
    bool? tlsInsecure,
    String? obfsType,
    String? obfsPassword,
    String? congestionControl,
    String? alpn,
    bool? udpOverStream,
    bool? zeroRttHandshake,
    String? serverPorts,
    int? upMbps,
    int? downMbps,
    String? pinSha256,
    bool? userEdited,
    DateTime? addedAt,
  }) {
    return Server(
      id: id ?? this.id,
      name: name ?? this.name,
      address: address ?? this.address,
      port: port ?? this.port,
      uuid: uuid ?? this.uuid,
      flow: flow ?? this.flow,
      security: security ?? this.security,
      publicKey: publicKey ?? this.publicKey,
      shortId: shortId ?? this.shortId,
      fingerprint: fingerprint ?? this.fingerprint,
      serverName: serverName ?? this.serverName,
      spiderX: spiderX ?? this.spiderX,
      network: network ?? this.network,
      serviceName: serviceName ?? this.serviceName,
      sourceGroup: sourceGroup ?? this.sourceGroup,
      protocol: protocol ?? this.protocol,
      wsPath: wsPath ?? this.wsPath,
      wsHost: wsHost ?? this.wsHost,
      xhttpMode: xhttpMode ?? this.xhttpMode,
      xhttpExtra: xhttpExtra ?? this.xhttpExtra,
      alterId: alterId ?? this.alterId,
      encryption: encryption ?? this.encryption,
      password: password ?? this.password,
      tlsInsecure: tlsInsecure ?? this.tlsInsecure,
      obfsType: obfsType ?? this.obfsType,
      obfsPassword: obfsPassword ?? this.obfsPassword,
      congestionControl: congestionControl ?? this.congestionControl,
      alpn: alpn ?? this.alpn,
      udpOverStream: udpOverStream ?? this.udpOverStream,
      zeroRttHandshake: zeroRttHandshake ?? this.zeroRttHandshake,
      serverPorts: serverPorts ?? this.serverPorts,
      upMbps: upMbps ?? this.upMbps,
      downMbps: downMbps ?? this.downMbps,
      pinSha256: pinSha256 ?? this.pinSha256,
      userEdited: userEdited ?? this.userEdited,
      addedAt: addedAt ?? this.addedAt,
    );
  }

  @override
  List<Object?> get props => [
        id,
        name,
        address,
        port,
        uuid,
        flow,
        security,
        publicKey,
        shortId,
        fingerprint,
        serverName,
        spiderX,
        network,
        serviceName,
        sourceGroup,
        protocol,
        wsPath,
        wsHost,
        xhttpMode,
        xhttpExtra,
        alterId,
        encryption,
        password,
        tlsInsecure,
        obfsType,
        obfsPassword,
        congestionControl,
        alpn,
        udpOverStream,
        zeroRttHandshake,
        serverPorts,
        upMbps,
        downMbps,
        pinSha256,
        userEdited,
        addedAt,
      ];

  @override
  String toString() => 'Server($protocol $name @ $address:$port)';
}
