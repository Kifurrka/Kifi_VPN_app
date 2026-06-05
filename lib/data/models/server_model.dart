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
      serviceName: '',
      sourceGroup: sourceGroup,
      addedAt: addedAt,
    );
  }
}
