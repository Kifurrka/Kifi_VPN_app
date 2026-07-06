import 'dart:async';
import 'dart:math';

import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/utils/ping_delay_normalizer.dart';
import 'package:vless_vpn_app/core/utils/proxy_head_pinger.dart';
import 'package:vless_vpn_app/core/utils/server_pinger.dart';
import 'package:vless_vpn_app/core/utils/singbox_config_builder.dart';
import 'package:vless_vpn_app/domain/entities/dev_settings.dart';
import 'package:vless_vpn_app/domain/entities/ping_target.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/repositories/ephemeral_proxy_repository.dart';

/// Runs TCP node pings (non-QUIC), batch sing-box urltest, and HTTP probes.
/// XHTTP: batch urltest pilot first, then HEAD; interleaved with non-XHTTP batches.
class ServerLatencyTester {
  final ServerPinger _pinger;
  final EphemeralProxyRepository _ephemeralProxy;
  final SingBoxConfigBuilder _configBuilder;
  final ProxyHeadPinger _headPinger;

  const ServerLatencyTester(
    this._pinger,
    this._ephemeralProxy,
    this._configBuilder, [
    ProxyHeadPinger? headPinger,
  ]) : _headPinger = headPinger ?? const ProxyHeadPinger();

  static const int _quicUrlTestTimeoutFloorSec = 12;

  /// Scales batch urltest deadline down for small chunks; early exit when all done.
  static Duration batchUrlTestTimeout(
    int serverCount,
    Duration configured, {
    bool hasQuic = false,
  }) {
    if (serverCount <= 0) return configured;
    final cap = configured.inSeconds;
    final floor = hasQuic ? _quicUrlTestTimeoutFloorSec : 8;
    final adaptive = (4 + serverCount * 0.2).ceil().clamp(floor, cap);
    return Duration(seconds: adaptive);
  }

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

    final eligible =
        servers.where((s) => !s.isVkTurnTunnel).toList(growable: false);
    if (eligible.isEmpty) {
      return (nodePings: nodePings, targetPings: targetPings);
    }

    final tcpServers =
        eligible.where((s) => !s.isQuicProtocol).toList(growable: false);
    final quicServers =
        eligible.where((s) => s.isQuicProtocol).toList(growable: false);

    for (final server in quicServers) {
      nodePings[server.id] = null;
      onNodeResult?.call(server.id, null);
    }

    Future<Map<String, int?>> runTcpPings() async {
      if (!devSettings.pingNodeEnabled || tcpServers.isEmpty) return {};
      return _pinger.pingAll(
        tcpServers,
        isCancelled: isCancelled,
        onResult: (id, latency) {
          nodePings[id] = latency;
          onNodeResult?.call(id, latency);
        },
      );
    }

    Future<void> runTargetPings(List<Server> urlTestServers) async {
      if (urlTestServers.isEmpty) return;
      if (isCancelled?.call() == true) return;

      final testUrl = devSettings.effectiveTestUrl(pingTarget);
      final configuredTimeout = devSettings.urlTestTimeout;
      final batchServers =
          urlTestServers.where((s) => !s.needsHeadProbeLatency).toList();
      final headServers =
          urlTestServers.where((s) => s.needsHeadProbeLatency).toList();

      final headTimeout = Duration(
        seconds: configuredTimeout.inSeconds
            .clamp(3, AppConstants.pingHeadProbeMaxSec)
            .toInt(),
      );
      final testUri = Uri.parse(testUrl);

      final pendingXhttpHead = List<Server>.from(headServers);

      Future<void> runHeadProbe(Server server) async {
        final config = _configBuilder.buildSingleOutboundProbeConfig(server);
        try {
          await _ephemeralProxy.applyConfig(configJson: config);
          if (isCancelled?.call() == true) return;

          final rawDelay = await _headPinger.probeDelayMs(
            testUrl: testUri,
            timeout: headTimeout,
          );
          final delay = normalizeUrlTestDelay(rawDelay);
          targetPings[server.id] = delay;
          onTargetResult?.call(server.id, delay);
        } catch (_) {
          targetPings[server.id] = null;
          onTargetResult?.call(server.id, null);
        }
      }

      void recordUrlTestResult(Map<String, String> tagToServerId, String tag, int? delay) {
        final serverId = tagToServerId[tag];
        if (serverId == null) return;
        final normalized = normalizeUrlTestDelay(delay);
        targetPings[serverId] = normalized;
        onTargetResult?.call(serverId, normalized);
        if (normalized != null) {
          pendingXhttpHead.removeWhere((s) => s.id == serverId);
        }
      }

      Future<void> runBatchUrlTestChunk(
        List<Server> chunk, {
        required bool allowXhttp,
      }) async {
        if (chunk.isEmpty) return;

        final tagToServerId = {
          for (final server in chunk)
            SingBoxConfigBuilder.proxyOutboundTag(server): server.id,
        };
        final outboundTags = tagToServerId.keys.toList(growable: false);
        final chunkHasQuic = chunk.any((s) => s.isQuicProtocol);
        final chunkTimeout = batchUrlTestTimeout(
          chunk.length,
          configuredTimeout,
          hasQuic: chunkHasQuic,
        );

        final config = _configBuilder.buildBatchUrlTestProbeConfig(
          chunk,
          testUrl: testUrl,
          allowXhttp: allowXhttp,
        );

        try {
          await _ephemeralProxy.applyConfig(configJson: config);
          if (isCancelled?.call() == true) return;

          await _ephemeralProxy.measureAllUrlTestDelays(
            groupTag: SingBoxConfigBuilder.urlTestGroupTag,
            outboundTags: outboundTags,
            timeout: chunkTimeout,
            isCancelled: isCancelled,
            onTagResult: (tag, delay) =>
                recordUrlTestResult(tagToServerId, tag, delay),
          );
        } catch (_) {
          for (final entry in tagToServerId.entries) {
            targetPings[entry.value] = null;
            onTargetResult?.call(entry.value, null);
          }
        }
      }

      Future<void> interleaveXhttpHeadProbes() async {
        var budget = AppConstants.pingXhttpInterleavePerChunk;
        while (budget > 0 && pendingXhttpHead.isNotEmpty) {
          if (isCancelled?.call() == true) return;
          final server = pendingXhttpHead.removeAt(0);
          await runHeadProbe(server);
          if (targetPings[server.id] == null) {
            pendingXhttpHead.add(server);
          }
          budget--;
        }
      }

      try {
        final chunkSize = AppConstants.pingBatchChunkSize;

        for (var i = 0; i < batchServers.length; i += chunkSize) {
          if (isCancelled?.call() == true) break;

          final chunkEnd = min(i + chunkSize, batchServers.length);
          final chunk = batchServers.sublist(i, chunkEnd);
          await runBatchUrlTestChunk(chunk, allowXhttp: false);
          await interleaveXhttpHeadProbes();
        }

        final xhttpStillPending = pendingXhttpHead.toList(growable: false);
        for (var i = 0; i < xhttpStillPending.length; i += chunkSize) {
          if (isCancelled?.call() == true) break;

          final chunkEnd = min(i + chunkSize, xhttpStillPending.length);
          final chunk = xhttpStillPending.sublist(i, chunkEnd);
          await runBatchUrlTestChunk(chunk, allowXhttp: true);
        }

        for (final server in List<Server>.from(pendingXhttpHead)) {
          if (isCancelled?.call() == true) break;
          if (targetPings[server.id] != null) continue;
          await runHeadProbe(server);
          pendingXhttpHead.removeWhere((s) => s.id == server.id);
        }

        for (final server in batchServers) {
          if (isCancelled?.call() == true) break;
          if (targetPings[server.id] != null) continue;
          await runHeadProbe(server);
        }
      } finally {
        await _ephemeralProxy.stop();
      }
    }

    await Future.wait([
      runTcpPings(),
      runTargetPings(eligible),
    ]);

    return (
      nodePings: Map<String, int?>.from(nodePings),
      targetPings: Map<String, int?>.from(targetPings),
    );
  }
}
