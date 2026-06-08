import 'package:equatable/equatable.dart';

/// Proxy server configuration (VLESS Reality or VMess).
class Server extends Equatable {
  static const String protocolVless = 'vless';
  static const String protocolVmess = 'vmess';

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

  /// `vless` or `vmess`.
  final String protocol;
  /// WebSocket path (VMess).
  final String wsPath;
  /// WebSocket Host header (VMess).
  final String wsHost;
  /// VMess alterId (`aid`).
  final int alterId;
  /// VMess encryption method (`scy` / sing-box `security`).
  final String encryption;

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
    this.alterId = 0,
    this.encryption = 'auto',
    DateTime? addedAt,
  }) : addedAt = addedAt ?? DateTime.now();

  bool get isVless => protocol == protocolVless;
  bool get isVmess => protocol == protocolVmess;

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
    int? alterId,
    String? encryption,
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
      alterId: alterId ?? this.alterId,
      encryption: encryption ?? this.encryption,
      addedAt: addedAt,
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
        alterId,
        encryption,
      ];

  @override
  String toString() => 'Server($protocol $name @ $address:$port)';
}
