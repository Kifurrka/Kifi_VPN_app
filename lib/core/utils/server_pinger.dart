import 'dart:async';
import 'dart:io';

import 'package:vless_vpn_app/domain/entities/server.dart';

/// Measures latency to servers.
///
/// ICMP echo requires elevated privileges on Android, so we approximate the
/// round-trip time with a TCP connect to the server's `address:port`. This is
/// permission-free, works on every platform and reflects real reachability.
class ServerPinger {
  const ServerPinger();

  static const Duration timeout = Duration(seconds: 2);
  static const int maxConcurrent = 30;

  /// Returns the connect latency in milliseconds, or `null` if unreachable.
  Future<int?> ping(Server server, {Duration? timeout}) async {
    final stopwatch = Stopwatch()..start();
    Socket? socket;
    try {
      socket = await Socket.connect(
        server.address,
        server.port,
        timeout: timeout ?? ServerPinger.timeout,
      );
      stopwatch.stop();
      return stopwatch.elapsedMilliseconds;
    } catch (_) {
      return null;
    } finally {
      try {
        await socket?.close();
      } catch (_) {}
      socket?.destroy();
    }
  }

  /// Pings [servers] with a bounded worker pool and reports each result via
  /// [onResult] as it completes. Resolves with the full id -> latency map.
  Future<Map<String, int?>> pingAll(
    List<Server> servers, {
    void Function(String id, int? latencyMs)? onResult,
    bool Function()? isCancelled,
  }) async {
    if (servers.isEmpty) return {};

    final results = <String, int?>{};
    var nextIndex = 0;
    final workerCount = servers.length < maxConcurrent
        ? servers.length
        : maxConcurrent;

    Future<void> worker() async {
      while (true) {
        if (isCancelled?.call() == true) return;
        final index = nextIndex++;
        if (index >= servers.length) return;

        final server = servers[index];
        final latency = await ping(server);
        if (isCancelled?.call() == true) return;

        results[server.id] = latency;
        onResult?.call(server.id, latency);
      }
    }

    await Future.wait(List.generate(workerCount, (_) => worker()));
    return results;
  }
}
