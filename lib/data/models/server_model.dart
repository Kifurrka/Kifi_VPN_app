import 'package:hive/hive.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';

part 'server_model.g.dart';

@HiveType(typeId: 0)
class ServerModel extends HiveObject {
  @HiveField(0)
  final String id;

  @HiveField(1)
  final String name;

  @HiveField(2)
  final String address;

  @HiveField(3)
  final int port;

  @HiveField(4)
  final String uuid;

  @HiveField(5)
  final String flow;

  @HiveField(6)
  final String security;

  @HiveField(7)
  final String publicKey;

  @HiveField(8)
  final String shortId;

  @HiveField(9)
  final String fingerprint;

  @HiveField(10)
  final String serverName;

  @HiveField(11)
  final String spiderX;

  @HiveField(12)
  final String network;

  @HiveField(13)
  final DateTime addedAt;

  @HiveField(14)
  final String sourceGroup;

  @HiveField(15, defaultValue: '')
  final String serviceName;

  @HiveField(16, defaultValue: 'vless')
  final String protocol;

  @HiveField(17, defaultValue: '')
  final String wsPath;

  @HiveField(18, defaultValue: '')
  final String wsHost;

  @HiveField(19, defaultValue: 0)
  final int alterId;

  @HiveField(20, defaultValue: 'auto')
  final String encryption;

  @HiveField(21, defaultValue: '')
  final String? password;

  @HiveField(22, defaultValue: false)
  final bool? tlsInsecure;

  @HiveField(23, defaultValue: '')
  final String? obfsType;

  @HiveField(24, defaultValue: '')
  final String? obfsPassword;

  @HiveField(25, defaultValue: 'bbr')
  final String? congestionControl;

  @HiveField(26, defaultValue: '')
  final String? alpn;

  @HiveField(27, defaultValue: false)
  final bool? udpOverStream;

  @HiveField(28, defaultValue: false)
  final bool? zeroRttHandshake;

  @HiveField(29, defaultValue: false)
  final bool userEdited;

  @HiveField(30, defaultValue: '')
  final String serverPorts;

  @HiveField(31, defaultValue: 0)
  final int upMbps;

  @HiveField(32, defaultValue: 0)
  final int downMbps;

  @HiveField(33, defaultValue: '')
  final String pinSha256;

  @HiveField(34, defaultValue: '')
  final String xhttpMode;

  @HiveField(35, defaultValue: '')
  final String xhttpExtra;

  ServerModel({
    required this.id,
    required this.name,
    required this.address,
    required this.port,
    required this.uuid,
    required this.flow,
    required this.security,
    required this.publicKey,
    required this.shortId,
    required this.fingerprint,
    required this.serverName,
    required this.spiderX,
    required this.network,
    required this.addedAt,
    this.sourceGroup = 'direct',
    this.serviceName = '',
    this.protocol = Server.protocolVless,
    this.wsPath = '',
    this.wsHost = '',
    this.alterId = 0,
    this.encryption = 'auto',
    this.password,
    this.tlsInsecure,
    this.obfsType,
    this.obfsPassword,
    this.congestionControl,
    this.alpn,
    this.udpOverStream,
    this.zeroRttHandshake,
    this.userEdited = false,
    this.serverPorts = '',
    this.upMbps = 0,
    this.downMbps = 0,
    this.pinSha256 = '',
    this.xhttpMode = '',
    this.xhttpExtra = '',
  });

  factory ServerModel.fromEntity(Server server) {
    return ServerModel(
      id: server.id,
      name: server.name,
      address: server.address,
      port: server.port,
      uuid: server.uuid,
      flow: server.flow,
      security: server.security,
      publicKey: server.publicKey,
      shortId: server.shortId,
      fingerprint: server.fingerprint,
      serverName: server.serverName,
      spiderX: server.spiderX,
      network: server.network,
      addedAt: server.addedAt,
      sourceGroup: server.sourceGroup,
      serviceName: server.serviceName,
      protocol: server.protocol,
      wsPath: server.wsPath,
      wsHost: server.wsHost,
      alterId: server.alterId,
      encryption: server.encryption,
      password: server.password,
      tlsInsecure: server.tlsInsecure,
      obfsType: server.obfsType,
      obfsPassword: server.obfsPassword,
      congestionControl: server.congestionControl,
      alpn: server.alpn,
      udpOverStream: server.udpOverStream,
      zeroRttHandshake: server.zeroRttHandshake,
      userEdited: server.userEdited,
      serverPorts: server.serverPorts,
      upMbps: server.upMbps,
      downMbps: server.downMbps,
      pinSha256: server.pinSha256,
      xhttpMode: server.xhttpMode,
      xhttpExtra: server.xhttpExtra,
    );
  }

  Server toEntity() {
    return Server(
      id: id,
      name: name,
      address: address,
      port: port,
      uuid: uuid,
      flow: flow,
      security: security,
      publicKey: publicKey,
      shortId: shortId,
      fingerprint: fingerprint,
      serverName: serverName,
      spiderX: spiderX,
      network: network,
      serviceName: serviceName,
      sourceGroup: sourceGroup,
      protocol: protocol.isEmpty ? Server.protocolVless : protocol,
      wsPath: wsPath,
      wsHost: wsHost,
      alterId: alterId,
      encryption: encryption,
      password: password ?? '',
      tlsInsecure: tlsInsecure ?? false,
      obfsType: obfsType ?? '',
      obfsPassword: obfsPassword ?? '',
      congestionControl: congestionControl ?? 'bbr',
      alpn: alpn ?? '',
      udpOverStream: udpOverStream ?? false,
      zeroRttHandshake: zeroRttHandshake ?? false,
      serverPorts: serverPorts,
      upMbps: upMbps,
      downMbps: downMbps,
      pinSha256: pinSha256,
      xhttpMode: xhttpMode,
      xhttpExtra: xhttpExtra,
      userEdited: userEdited,
      addedAt: addedAt,
    );
  }
}
