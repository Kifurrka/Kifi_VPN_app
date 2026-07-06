import 'dart:io';
import 'dart:typed_data';

import 'package:vless_vpn_app/domain/entities/ping_target.dart';

class VkTurnTrafficProbeResult {
  final int successCount;
  final int total;
  final List<int> latenciesMs;
  final bool abortedEarly;
  final int payloadBytes;

  const VkTurnTrafficProbeResult({
    required this.successCount,
    required this.total,
    required this.latenciesMs,
    this.abortedEarly = false,
    this.payloadBytes = 0,
  });

  double get successRate => total == 0 ? 0 : successCount / total;

  bool get passed =>
      successCount >= VkTurnTrafficProbe.minSuccessCount &&
      successCount == total;

  int? get medianLatencyMs {
    if (latenciesMs.isEmpty) return null;
    final sorted = List<int>.from(latenciesMs)..sort();
    return sorted[sorted.length ~/ 2];
  }
}

typedef VkTurnTrafficRequestFn = Future<bool> Function(Uri uri, Duration timeout);

/// End-to-end path probes while system VPN is active.
class VkTurnTrafficProbe {
  static const minSuccessCount = 3;
  static const probeCount = 3;
  static const maxMedianLatencyMs = 12000;
  static const latencyRegressionFactor = 2.5;
  static const _pathProbeUrl = 'https://httpbingo.org/post';

  /// TCP/TLS + WireGuard + DTLS + TURN margin subtracted from WireGuard MTU.
  static const _pathOverheadBytes = 160;

  const VkTurnTrafficProbe();

  /// Payload size that should fit in one tunnel frame at [wgMtu] without GSO split.
  static int mtuProbePayloadBytes(int wgMtu) {
    return (wgMtu - _pathOverheadBytes).clamp(512, 9000);
  }

  /// Sends [payloadBytes] bodies through the live VPN path (operator tower check).
  Future<VkTurnTrafficProbeResult> mtuPathProbe({
    required int wgMtu,
    Duration timeout = const Duration(seconds: 8),
    Duration pause = const Duration(milliseconds: 300),
    Future<bool> Function(int payloadBytes, Duration timeout)? postFn,
  }) async {
    final payloadBytes = mtuProbePayloadBytes(wgMtu);
    final latencies = <int>[];
    var success = 0;
    var abortedEarly = false;

    for (var i = 0; i < probeCount; i++) {
      final stopwatch = Stopwatch()..start();
      final ok = postFn != null
          ? await postFn(payloadBytes, timeout)
          : await _postPayload(payloadBytes, timeout);
      stopwatch.stop();

      if (ok) {
        success++;
        latencies.add(stopwatch.elapsedMilliseconds);
      } else {
        abortedEarly = true;
        break;
      }

      if (i < probeCount - 1) {
        await Future<void>.delayed(pause);
      }
    }

    return VkTurnTrafficProbeResult(
      successCount: success,
      total: probeCount,
      latenciesMs: latencies,
      abortedEarly: abortedEarly,
      payloadBytes: payloadBytes,
    );
  }

  Future<bool> _postPayload(int payloadBytes, Duration timeout) async {
    final client = HttpClient();
    client.connectionTimeout = timeout;
    final body = Uint8List(payloadBytes);
    try {
      final uri = Uri.parse(_pathProbeUrl);
      final request = await client.postUrl(uri).timeout(timeout);
      request.headers.set(HttpHeaders.contentTypeHeader, 'application/octet-stream');
      request.contentLength = payloadBytes;
      request.add(body);
      final response = await request.close().timeout(timeout);
      await response.drain<void>().timeout(timeout);
      return response.statusCode >= 200 && response.statusCode < 400;
    } on Object {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  Future<VkTurnTrafficProbeResult> soakTest({
    Uri? testUrl,
    Duration timeout = const Duration(seconds: 6),
    Duration pause = const Duration(milliseconds: 250),
    VkTurnTrafficRequestFn? requestFn,
    bool failFast = true,
  }) async {
    final uri = testUrl ?? Uri.parse(PingTarget.google.testUrl);
    final latencies = <int>[];
    var success = 0;
    var abortedEarly = false;

    for (var i = 0; i < probeCount; i++) {
      if (requestFn != null) {
        final ok = await requestFn(uri, timeout);
        if (ok) {
          success++;
        } else if (failFast) {
          abortedEarly = true;
          break;
        }
      } else {
        final latency = await _defaultRequestLatency(uri, timeout);
        if (latency != null) {
          success++;
          latencies.add(latency);
        } else if (failFast) {
          abortedEarly = true;
          break;
        }
      }
      if (i < probeCount - 1) {
        await Future<void>.delayed(pause);
      }
    }

    return VkTurnTrafficProbeResult(
      successCount: success,
      total: probeCount,
      latenciesMs: latencies,
      abortedEarly: abortedEarly,
    );
  }

  Future<int?> _defaultRequestLatency(Uri uri, Duration timeout) async {
    final client = HttpClient();
    client.connectionTimeout = timeout;
    try {
      final stopwatch = Stopwatch()..start();
      final request = await client.getUrl(uri).timeout(timeout);
      final response = await request.close().timeout(timeout);
      await response.drain<void>().timeout(timeout);
      stopwatch.stop();
      if (response.statusCode >= 200 && response.statusCode < 400) {
        return stopwatch.elapsedMilliseconds;
      }
      return null;
    } on Object {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  static bool evaluatePass(
    VkTurnTrafficProbeResult result, {
    required int readyStreams,
    int? baselineMedianMs,
  }) {
    if (readyStreams < 1) return false;
    if (!result.passed) return false;

    final median = result.medianLatencyMs;
    if (median == null) return false;
    if (median > maxMedianLatencyMs) return false;

    if (baselineMedianMs != null && baselineMedianMs > 0) {
      final threshold = (baselineMedianMs * latencyRegressionFactor).round();
      if (median > threshold) return false;
    }

    return true;
  }

  static String? failureReason(
    VkTurnTrafficProbeResult result, {
    required int readyStreams,
    int? baselineMedianMs,
  }) {
    if (readyStreams < 1) return 'stream0_lost';
    if (result.abortedEarly || result.successCount < result.total) {
      return result.payloadBytes > 0 ? 'fragmentation' : 'packet_loss';
    }
    final median = result.medianLatencyMs;
    if (median != null && median > maxMedianLatencyMs) return 'slow';
    if (baselineMedianMs != null &&
        baselineMedianMs > 0 &&
        median != null &&
        median > (baselineMedianMs * latencyRegressionFactor).round()) {
      return 'slow';
    }
    return null;
  }
}
