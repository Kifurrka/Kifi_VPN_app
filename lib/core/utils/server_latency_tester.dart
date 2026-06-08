import 'dart:async';

import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/utils/server_pinger.dart';
import 'package:vless_vpn_app/core/utils/singbox_config_builder.dart';
import 'package:vless_vpn_app/domain/entities/dev_settings.dart';
import 'package:vless_vpn_app/domain/entities/ping_target.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/repositories/ephemeral_proxy_repository.dart';

/// Runs TCP node pings, then batch native urltest for alive nodes only.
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
      })> pingAll(
    List<Server> servers,
    PingTarget pingTarget, {
    required DevSettings devSettings,
    bool Function()? isCancelled,
    void Function(String serverId, int? latencyMs)? onNodeResult,
    void Function(String serverId, int? latencyMs)? onTargetResult,
  }) async {
    final nodePings = <String, int?>{};
    final targetPings = <String, int?>{};

    if (servers.isEmpty) {
      return (nodePings: nodePings, targetPings: targetPings);
    }

    await _pinger.pingAll(
      servers,
      onResult: (id, latency) {
        nodePings[id] = latency;
        onNodeResult?.call(id, latency);
      },
    );

    if (isCancelled?.call() == true) {
      return (
        nodePings: Map<String, int?>.from(nodePings),
        targetPings: targetPings,
      );
    }

    final aliveServers = servers
        .where((s) {
          final ms = nodePings[s.id];
          return ms != null && ms > 0;
        })
        .toList();

    for (final server in servers) {
      if (aliveServers.any((s) => s.id == server.id)) continue;
      targetPings[server.id] = null;
      onTargetResult?.call(server.id, null);
    }

    if (aliveServers.isEmpty || isCancelled?.call() == true) {
      return (
        nodePings: Map<String, int?>.from(nodePings),
        targetPings: Map<String, int?>.from(targetPings),
      );
    }

    final tags =
        aliveServers.map(SingBoxConfigBuilder.proxyOutboundTag).toList();
    final testUrl = devSettings.effectiveTestUrl(pingTarget);
    final config = _configBuilder.buildBatchUrlTestProbeConfig(
      aliveServers,
      testUrl: testUrl,
    );

    try {
      if (isCancelled?.call() == true) {
        return (
          nodePings: Map<String, int?>.from(nodePings),
          targetPings: Map<String, int?>.from(targetPings),
        );
      }

      await _ephemeralProxy.applyConfig(configJson: config);

      if (isCancelled?.call() == true) {
        return (
          nodePings: Map<String, int?>.from(nodePings),
          targetPings: Map<String, int?>.from(targetPings),
        );
      }

      final delaysByTag = await _ephemeralProxy.measureAllUrlTestDelays(
        groupTag: AppConstants.urlTestGroupTag,
        outboundTags: tags,
        timeout: devSettings.urlTestTimeout,
      );

      for (final server in aliveServers) {
        if (isCancelled?.call() == true) break;
        final tag = SingBoxConfigBuilder.proxyOutboundTag(server);
        final delay = delaysByTag[tag];
        targetPings[server.id] = delay;
        onTargetResult?.call(server.id, delay);
      }
    } finally {
      await _ephemeralProxy.stop();
    }

    return (
      nodePings: Map<String, int?>.from(nodePings),
      targetPings: Map<String, int?>.from(targetPings),
    );
  }
}
