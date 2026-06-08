import 'dart:developer' as dev;
import 'package:vless_vpn_app/domain/usecases/get_connection_settings.dart';
import 'package:vless_vpn_app/domain/usecases/get_split_tunnel_config.dart';
import 'package:vless_vpn_app/core/utils/singbox_config_builder.dart';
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
  final GetConnectionSettings _getConnectionSettings;

  const VpnRepositoryImpl(
    this._datasource,
    this._configBuilder,
    this._getSplitTunnelConfig,
    this._getConnectionSettings,
  );

  @override
  Future<void> connect(Server server, SplitTunnelConfig splitTunnelConfig) async {
    _log('>>> connect | server=${server.name} (${server.address}:${server.port})');
    _log('  protocol=${server.protocol} security=${server.security} flow=${server.flow}');
    _log('  publicKey=${server.publicKey}');
    _log('  shortId=${server.shortId}');
    _log('  sni=${server.serverName}');
    _log('  fingerprint=${server.fingerprint}');
    _log('  split mode=${splitTunnelConfig.mode} | enabledPkgs=${splitTunnelConfig.enabledPackages.length}');

    final enabledPackages = splitTunnelConfig.enabledPackages;
    final splitMode = switch (splitTunnelConfig.mode) {
      SplitTunnelMode.includeApps when enabledPackages.isNotEmpty => 'include',
      SplitTunnelMode.excludeApps when enabledPackages.isNotEmpty => 'exclude',
      _ => 'none',
    };

    _log('Resolved splitMode=$splitMode');

    final connectionSettings = await _getConnectionSettings();
    _log('Anti-DPI: mtu=${connectionSettings.mtu}'
        ' fragment=${connectionSettings.fragmentEnabled}');

    final config = _configBuilder.build(
      server,
      splitMode: splitMode,
      allowedApps:
          splitTunnelConfig.mode == SplitTunnelMode.includeApps ? enabledPackages : [],
      disallowedApps:
          splitTunnelConfig.mode == SplitTunnelMode.excludeApps ? enabledPackages : [],
      connectionSettings: connectionSettings,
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
    final splitTunnelConfig = await _getSplitTunnelConfig();
    final enabledPackages = splitTunnelConfig.enabledPackages;
    final splitMode = switch (splitTunnelConfig.mode) {
      SplitTunnelMode.includeApps when enabledPackages.isNotEmpty => 'include',
      SplitTunnelMode.excludeApps when enabledPackages.isNotEmpty => 'exclude',
      _ => 'none',
    };
    final connectionSettings = await _getConnectionSettings();
    final config = _configBuilder.build(
      server,
      splitMode: splitMode,
      allowedApps:
          splitTunnelConfig.mode == SplitTunnelMode.includeApps ? enabledPackages : [],
      disallowedApps:
          splitTunnelConfig.mode == SplitTunnelMode.excludeApps ? enabledPackages : [],
      connectionSettings: connectionSettings,
    );
    _log('Built reload config (${config.length} chars)');
    try {
      await _datasource.reloadVpn(config: config);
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

  static void _log(String msg) =>
      dev.log(msg, name: _tag, level: 800);

  static void _logError(String msg) =>
      dev.log(msg, name: _tag, level: 1000);
}
