import 'package:vless_vpn_app/core/utils/app_log.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/models/tunnel_config.dart';

/// Logs WireGuard keys for comparing with server `wg show wg-vk`.
class VkTurnWgKeyLog {
  VkTurnWgKeyLog._();

  static const _tag = 'VkTurnWgKeys';

  static void logFromServer(
    Server server, {
    String? vkTurnListenAddr,
  }) {
    if (!server.isVkTurnTunnel) return;
    final listen = (vkTurnListenAddr?.trim().isNotEmpty ?? false)
        ? vkTurnListenAddr!.trim()
        : AppConstants.vkTurnProxyListenAddr;
    _emit(
      privateKey: server.password,
      peerPublicKey: server.publicKey,
      localAddress: server.wsHost,
      wgPeerEndpoint: listen,
    );
  }

  static void logFromConfig(
    TunnelConfig config, {
    String? vkTurnListenAddr,
  }) {
    final listen = (vkTurnListenAddr?.trim().isNotEmpty ?? false)
        ? vkTurnListenAddr!.trim()
        : AppConstants.vkTurnProxyListenAddr;
    _emit(
      privateKey: config.wgPrivateKey,
      peerPublicKey: config.wgPeerPublicKey,
      localAddress: config.wgLocalAddress,
      wgPeerEndpoint: listen,
    );
  }

  static void _emit({
    required String privateKey,
    required String peerPublicKey,
    required String localAddress,
    required String wgPeerEndpoint,
  }) {
    appLog(
      _tag,
      'VK-TURN WireGuard keys (compare with server `wg show wg-vk`):\n'
      '  private_key (sing-box client): $privateKey\n'
      '    → must match server peer PrivateKey for this client\n'
      '  peer_public_key (sing-box peer): $peerPublicKey\n'
      '    → must equal wg-vk interface PublicKey (:51821)\n'
      '  local_address: $localAddress\n'
      '  wg_peer_endpoint (vk-turn-proxy): $wgPeerEndpoint',
    );
  }
}
