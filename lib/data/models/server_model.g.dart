// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint

part of 'server_model.dart';

class ServerModelAdapter extends TypeAdapter<ServerModel> {
  @override
  final int typeId = 0;

  @override
  ServerModel read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return ServerModel(
      id: fields[0] as String,
      name: fields[1] as String,
      address: fields[2] as String,
      port: fields[3] as int,
      uuid: fields[4] as String,
      flow: fields[5] as String,
      security: fields[6] as String,
      publicKey: fields[7] as String,
      shortId: fields[8] as String,
      fingerprint: fields[9] as String,
      serverName: fields[10] as String,
      spiderX: fields[11] as String,
      network: fields[12] as String,
      addedAt: fields[13] as DateTime,
      sourceGroup: fields[14] as String? ?? 'direct',
      serviceName: fields[15] as String? ?? '',
      protocol: fields[16] as String? ?? Server.protocolVless,
      wsPath: fields[17] as String? ?? '',
      wsHost: fields[18] as String? ?? '',
      alterId: fields[19] as int? ?? 0,
      encryption: fields[20] as String? ?? 'auto',
    );
  }

  @override
  void write(BinaryWriter writer, ServerModel obj) {
    writer
      ..writeByte(21)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.name)
      ..writeByte(2)
      ..write(obj.address)
      ..writeByte(3)
      ..write(obj.port)
      ..writeByte(4)
      ..write(obj.uuid)
      ..writeByte(5)
      ..write(obj.flow)
      ..writeByte(6)
      ..write(obj.security)
      ..writeByte(7)
      ..write(obj.publicKey)
      ..writeByte(8)
      ..write(obj.shortId)
      ..writeByte(9)
      ..write(obj.fingerprint)
      ..writeByte(10)
      ..write(obj.serverName)
      ..writeByte(11)
      ..write(obj.spiderX)
      ..writeByte(12)
      ..write(obj.network)
      ..writeByte(13)
      ..write(obj.addedAt)
      ..writeByte(14)
      ..write(obj.sourceGroup)
      ..writeByte(15)
      ..write(obj.serviceName)
      ..writeByte(16)
      ..write(obj.protocol)
      ..writeByte(17)
      ..write(obj.wsPath)
      ..writeByte(18)
      ..write(obj.wsHost)
      ..writeByte(19)
      ..write(obj.alterId)
      ..writeByte(20)
      ..write(obj.encryption);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ServerModelAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;

  @override
  int get hashCode => typeId.hashCode;
}
