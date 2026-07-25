import 'package:vless_vpn_app/services/vk_turn_calibration_overrides.dart';
import 'package:vless_vpn_app/services/tunnel_config_storage.dart';
import 'package:vless_vpn_app/services/vk_turn_proxy_service.dart';
import 'package:vless_vpn_app/domain/usecases/get_split_tunnel_config.dart';
import 'package:vless_vpn_app/core/olcrtc/olcrtc_connector.dart';
import 'package:vless_vpn_app/core/olcrtc/olcrtc_native_channel.dart';
import 'package:vless_vpn_app/core/olcrtc/olcrtc_service.dart';
import 'package:vless_vpn_app/core/utils/app_log.dart';
import 'package:vless_vpn_app/core/utils/singbox_config_builder.dart';
import 'package:vless_vpn_app/core/utils/vk_turn_wg_key_log.dart';
import 'package:vless_vpn_app/data/datasources/singbox_platform_datasource.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/entities/split_tunnel_rule.dart';
import 'package:vless_vpn_app/domain/entities/vpn_status.dart';
import 'package:vless_vpn_app/domain/repositories/vpn_repository.dart';

class VpnRepositoryImpl implements VpnRepository {
  static const _tag = 'VpnRepository';

  final SingBoxPlatformDatasource _datasource;
  final SingBoxConfigBuilder _configBuilder;
  final GetSplitTunnelConfig _getSplitTunnelConfig;

  const VpnRepositoryImpl(
    this._datasource,
    this._configBuilder,
    this._getSplitTunnelConfig,
  );

  @override
  Future<void> connect(
    Server server,
    SplitTunnelConfig splitTunnelConfig, {
    bool vkTurnBootstrap = false,
  }) async {
    _log('>>> connect | server=${server.name} (${server.address}:${server.port})');
    if (vkTurnBootstrap) {
      _log('  vkTurnBootstrap=true (TUN only, WG deferred)');
    }
    _log('  protocol=${server.protocol} security=${server.security} flow=${server.flow}');
    _log('  publicKey=${server.publicKey}');
    _log('  shortId=${server.shortId}');
    _log('  sni=${server.serverName}');
    _log('  fingerprint=${server.fingerprint}');
    _log('  split mode=${splitTunnelConfig.mode} | enabledPkgs=${splitTunnelConfig.enabledPackages.length}');

    if (server.isOlcrtc) {
      _log('olcRTC server — delegating to OlcrtcConnector');
      await OlcrtcConnector(
        datasource: _datasource,
        configBuilder: _configBuilder,
      ).connect(server);
      _log('connect: olcRTC tunnel up');
      return;
    }

    final enabledPackages = splitTunnelConfig.enabledPackages;
    final splitMode = switch (splitTunnelConfig.mode) {
      SplitTunnelMode.includeApps when enabledPackages.isNotEmpty => 'include',
      SplitTunnelMode.excludeApps when enabledPackages.isNotEmpty => 'exclude',
      _ => 'none',
    };

    _log('Resolved splitMode=$splitMode');

    if (server.isVkTurnTunnel && !vkTurnBootstrap) {
      VkTurnWgKeyLog.logFromServer(
        server,
        vkTurnListenAddr: VkTurnProxyService.instance.bridgeListenAddr,
      );
    }

    final config = _configBuilder.build(
      server,
      splitMode: splitMode,
      allowedApps:
          splitTunnelConfig.mode == SplitTunnelMode.includeApps ? enabledPackages : [],
      disallowedApps:
          splitTunnelConfig.mode == SplitTunnelMode.excludeApps ? enabledPackages : [],
      turnBypassIps: server.isVkTurnTunnel
          ? VkTurnProxyService.instance.turnBypassIps
          : const [],
      vkTurnProxyMtu: server.isVkTurnTunnel
          ? VkTurnCalibrationOverrides.resolveMtu(
              TunnelConfigStorage.instance.mtu,
            )
          : null,
      vkTurnProxyDns: server.isVkTurnTunnel
          ? TunnelConfigStorage.instance.dnsServer
          : null,
      vkTurnListenAddr: server.isVkTurnTunnel
          ? VkTurnProxyService.instance.bridgeListenAddr
          : null,
      vkTurnBootstrap: vkTurnBootstrap,
    );
    _log('Built sing-box config (${config.length} chars):\n$config');

    try {
      await _datasource.startVpn(
        config: config,
        allowedApps:
            splitTunnelConfig.mode == SplitTunnelMode.includeApps ? enabledPackages : [],
        disallowedApps:
            splitTunnelConfig.mode == SplitTunnelMode.excludeApps ? enabledPackages : [],
        splitMode: splitMode,
        serverName: server.name,
      );
      _log('connect: datasource.startVpn returned OK');
    } catch (e, st) {
      _logError('connect ERROR: $e\n$st');
      await _dumpCoreLog('connect');
      rethrow;
    }
  }

  @override
  Future<void> disconnect() async {
    _log('>>> disconnect');
    try {
      await _datasource.stopVpn();
      _log('disconnect: stopVpn returned OK');
    } catch (e, st) {
      _logError('disconnect ERROR: $e\n$st');
      rethrow;
    } finally {
      // Tear down olcRTC only if it was actually used this session — otherwise
      // this must NOT load libolcrtc.so (a second Go runtime whose GC adds
      // jank). clearProtector is a no-op until a protector was installed.
      try {
        await const OlcrtcNativeChannel().clearProtector();
        await OlcrtcService.teardownIfTouched();
      } catch (e) {
        _logError('disconnect: olcRTC teardown error: $e');
      }
    }
  }

  @override
  Stream<VpnStatus> get statusStream => _datasource.statusStream;

  @override
  Stream<({int upload, int download})> get trafficStream => _datasource.trafficStream;

  @override
  Future<VpnStatus> getStatus() async {
    final raw = await _datasource.getStatus();
    _log('getStatus raw="$raw"');
    return switch (raw) {
      'connected'  => const VpnStatus(status: VpnConnectionStatus.connected),
      'connecting' => const VpnStatus(status: VpnConnectionStatus.connecting),
      _            => const VpnStatus(status: VpnConnectionStatus.disconnected),
    };
  }

  @override
  Future<void> reloadVpn(Server server) async {
    _log('>>> reloadVpn | server=${server.name}');
    if (server.isVkTurnTunnel) {
      VkTurnWgKeyLog.logFromServer(
        server,
        vkTurnListenAddr: VkTurnProxyService.instance.bridgeListenAddr,
      );
    }
    final splitTunnelConfig = await _getSplitTunnelConfig();
    final enabledPackages = splitTunnelConfig.enabledPackages;
    final splitMode = switch (splitTunnelConfig.mode) {
      SplitTunnelMode.includeApps when enabledPackages.isNotEmpty => 'include',
      SplitTunnelMode.excludeApps when enabledPackages.isNotEmpty => 'exclude',
      _ => 'none',
    };
    final config = _configBuilder.build(
      server,
      splitMode: splitMode,
      allowedApps:
          splitTunnelConfig.mode == SplitTunnelMode.includeApps ? enabledPackages : [],
      disallowedApps:
          splitTunnelConfig.mode == SplitTunnelMode.excludeApps ? enabledPackages : [],
      turnBypassIps: server.isVkTurnTunnel
          ? VkTurnProxyService.instance.turnBypassIps
          : const [],
      vkTurnProxyMtu: server.isVkTurnTunnel
          ? VkTurnCalibrationOverrides.resolveMtu(
              TunnelConfigStorage.instance.mtu,
            )
          : null,
      vkTurnProxyDns: server.isVkTurnTunnel
          ? TunnelConfigStorage.instance.dnsServer
          : null,
      vkTurnListenAddr: server.isVkTurnTunnel
          ? VkTurnProxyService.instance.bridgeListenAddr
          : null,
    );
    _log('Built reload config (${config.length} chars)');
    try {
      await _datasource.reloadVpn(config: config, serverName: server.name);
      _log('reloadVpn datasource returned OK');
    } catch (e, st) {
      _logError('reloadVpn ERROR: $e\n$st');
      rethrow;
    }
  }

  Future<void> _dumpCoreLog(String context) async {
    try {
      final log = await _datasource.getCoreLog();
      if (log.isNotEmpty) {
        _logError('sing-box core log ($context):\n$log');
      }
    } catch (e) {
      _logError('Failed to read core log ($context): $e');
    }
  }

  static void _log(String msg) => appLog(_tag, msg);

  static void _logError(String msg) => appLogError(_tag, msg);
}
