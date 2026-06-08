import 'dart:async';

import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/utils/server_pinger.dart';
import 'package:vless_vpn_app/core/utils/singbox_config_builder.dart';
import 'package:vless_vpn_app/domain/entities/connection_settings.dart';
import 'package:vless_vpn_app/domain/entities/dev_settings.dart';
import 'package:vless_vpn_app/domain/entities/ping_target.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/repositories/ephemeral_proxy_repository.dart';

/// Runs TCP node pings and a single batch native urltest cycle for target latency.
class ServerLatencyTester {
  final ServerPinger _pinger;
  final EphemeralProxyRepository _ephemeralProxy;
  final SingBoxConfigBuilder _configBuilder;

  const ServerLatencyTester(
    this._pinger,
    this._ephemeralProxy,
    this._configBuilder,
  );

  Future<
      ({
        Map<String, int?> nodePings,
        Map<String, int?> targetPings,
        bool targetSkippedDueToVpn,
      })> pingAll(
    List<Server> servers,
    PingTarget pingTarget, {
    required ConnectionSettings connectionSettings,
    required DevSettings devSettings,
    void Function(String serverId, int? latencyMs)? onNodeResult,
    void Function(String serverId, int? latencyMs)? onTargetResult,
  }) async {
    final nodePings = <String, int?>{};
    final targetPings = <String, int?>{};

    final nodeFuture = _pinger.pingAll(
      servers,
      onResult: (id, latency) {
        nodePings[id] = latency;
        onNodeResult?.call(id, latency);
      },
    );

    final vpnActive = await _ephemeralProxy.isVpnActive;
    if (vpnActive || servers.isEmpty) {
      await nodeFuture;
      return (
        nodePings: Map<String, int?>.from(nodePings),
        targetPings: targetPings,
        targetSkippedDueToVpn: vpnActive,
      );
    }

    final tags = servers.map(SingBoxConfigBuilder.proxyOutboundTag).toList();
    final testUrl = devSettings.effectiveTestUrl(pingTarget);
    final config = _configBuilder.buildBatchUrlTestProbeConfig(
      servers,
      testUrl: testUrl,
      connectionSettings: connectionSettings,
    );

    try {
      await _ephemeralProxy.applyConfig(configJson: config);
      final delaysByTag = await _ephemeralProxy.measureAllUrlTestDelays(
        groupTag: AppConstants.urlTestGroupTag,
        outboundTags: tags,
        timeout: devSettings.urlTestTimeout,
      );

      for (final server in servers) {
        final tag = SingBoxConfigBuilder.proxyOutboundTag(server);
        final delay = delaysByTag[tag];
        targetPings[server.id] = delay;
        onTargetResult?.call(server.id, delay);
      }
    } finally {
      await _ephemeralProxy.stop();
    }

    await nodeFuture;

    return (
      nodePings: Map<String, int?>.from(nodePings),
      targetPings: Map<String, int?>.from(targetPings),
      targetSkippedDueToVpn: false,
    );
  }
}
