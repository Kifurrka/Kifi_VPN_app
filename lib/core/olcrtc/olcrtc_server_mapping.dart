import 'package:vless_vpn_app/models/olcrtc_config.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';

/// Maps between [OlcrtcConfig] and the generic [Server] entity, so olcRTC
/// profiles persist through the existing Hive `ServerModel` adapter without new
/// storage — the same approach the VK TURN tunnel uses.
///
/// Field mapping:
///   protocol → 'olcrtc'
///   name     → profileName
///   address  → carrier      (e.g. 'wbstream')
///   uuid     → roomId
///   password → keyHex
///   network  → transport    ('datachannel' | 'vp8channel')
///   port     → mimo         (0 when absent)
extension OlcrtcConfigServerMapping on OlcrtcConfig {
  Server toServer({required String id, String? sourceGroup}) {
    return Server(
      id: id,
      name: profileName,
      address: carrier,
      port: mimo,
      uuid: roomId,
      password: keyHex,
      network: transport,
      protocol: Server.protocolOlcrtc,
      sourceGroup: sourceGroup ?? 'direct',
      // Stash vp8channel tuning in otherwise-unused numeric fields.
      upMbps: vp8Fps,
      downMbps: vp8Batch,
    );
  }
}

extension OlcrtcServerMapping on Server {
  /// Reconstructs the [OlcrtcConfig] from an olcRTC [Server], or null when this
  /// server is not an olcRTC profile.
  OlcrtcConfig? toOlcrtcConfig() {
    if (!isOlcrtc) return null;
    return OlcrtcConfig(
      carrier: address,
      transport: network,
      roomId: uuid,
      keyHex: password,
      mimo: port,
      vp8Fps: upMbps,
      vp8Batch: downMbps,
      profileName: name,
    );
  }
}
