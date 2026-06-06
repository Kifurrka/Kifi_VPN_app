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

  static const Duration timeout = Duration(seconds: 5);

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

  /// Pings [servers] in parallel and reports each result via [onResult] as it
  /// completes. Resolves with the full id -> latency map.
  Future<Map<String, int?>> pingAll(
    List<Server> servers, {
    void Function(String id, int? latencyMs)? onResult,
  }) async {
    final results = <String, int?>{};
    await Future.wait(servers.map((server) async {
      final latency = await ping(server);
      results[server.id] = latency;
      onResult?.call(server.id, latency);
    }));
    return results;
  }
}
