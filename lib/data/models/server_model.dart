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
      addedAt: addedAt,
    );
  }
}
