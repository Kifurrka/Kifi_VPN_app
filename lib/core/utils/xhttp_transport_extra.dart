import 'dart:convert';

/// Maps Xray-style xhttp `extra` JSON (share-link `extra=` param) to sing-box fields.
class XhttpTransportExtra {
  const XhttpTransportExtra._();

  static Map<String, dynamic> apply(
    Map<String, dynamic> transport,
    String? rawExtra,
  ) {
    if (rawExtra == null || rawExtra.trim().isEmpty) return transport;

    final Map<String, dynamic> extra;
    try {
      final decoded = jsonDecode(rawExtra);
      if (decoded is! Map) return transport;
      extra = Map<String, dynamic>.from(decoded);
    } catch (_) {
      return transport;
    }

    _putFirst(transport, extra, 'scMaxEachPostBytes', const [
      'scMaxEachPostBytes',
      'sc_max_each_post_bytes',
    ]);
    _putFirst(transport, extra, 'scMinPostsIntervalMs', const [
      'scMinPostsIntervalMs',
      'sc_min_posts_interval_ms',
    ]);
    _putFirst(transport, extra, 'scMaxBufferedPosts', const [
      'scMaxConcurrentPosts',
      'scMaxBufferedPosts',
      'sc_max_buffered_posts',
    ]);
    _putFirst(transport, extra, 'scStreamUpServerSecs', const [
      'scStreamUpServerSecs',
      'sc_stream_up_server_secs',
    ]);
    _putFirst(transport, extra, 'xPaddingBytes', const [
      'xPaddingBytes',
      'x_padding_bytes',
    ]);
    _putBool(transport, extra, 'noGRPCHeader', const [
      'noGRPCHeader',
      'no_grpc_header',
    ]);
    _putBool(transport, extra, 'noSSEHeader', const [
      'noSSEHeader',
      'no_sse_header',
    ]);

    _applyDownloadSettings(transport, extra);

    final xmux = extra['xmux'];
    if (xmux is Map) {
      transport['xmux'] = _mapXmux(Map<String, dynamic>.from(xmux));
    }

    return transport;
  }

  static void _putFirst(
    Map<String, dynamic> transport,
    Map<String, dynamic> extra,
    String snakeKey,
    List<String> keys,
  ) {
    for (final key in keys) {
      final value = extra[key];
      if (value == null) continue;
      if (value is String && value.trim().isEmpty) continue;
      transport[snakeKey] = _normalizeScalar(value);
      return;
    }
  }

  static dynamic _normalizeScalar(dynamic value) => value;

  static void _applyDownloadSettings(
    Map<String, dynamic> transport,
    Map<String, dynamic> extra,
  ) {
    final dlRaw = extra['downloadSettings'];
    if (dlRaw is! Map) return;
    final dl = Map<String, dynamic>.from(dlRaw);
    final download = <String, dynamic>{};
    _copyFirst(download, dl, 'server', const ['address', 'host', 'server']);
    _copyFirst(download, dl, 'server_port', const ['port', 'server_port']);
    _copyFirst(download, dl, 'path', const ['path']);
    if (download.isNotEmpty) {
      transport['download'] = download;
    }
  }

  static void _copyFirst(
    Map<String, dynamic> target,
    Map<String, dynamic> source,
    String destKey,
    List<String> sourceKeys,
  ) {
    for (final key in sourceKeys) {
      final value = source[key];
      if (value == null) continue;
      if (value is String && value.trim().isEmpty) continue;
      if (destKey == 'server_port') {
        target[destKey] = value is num ? value : int.tryParse(value.toString()) ?? value;
      } else {
        target[destKey] = value.toString();
      }
      return;
    }
  }

  static void _putBool(
    Map<String, dynamic> transport,
    Map<String, dynamic> extra,
    String snakeKey,
    List<String> keys,
  ) {
    for (final key in keys) {
      if (!extra.containsKey(key)) continue;
      transport[snakeKey] = extra[key] == true;
      return;
    }
  }

  /// The core's xhttp `xmux` keeps Xray's camelCase JSON tags (maxConcurrency,
  /// maxConnections, cMaxReuseTimes, hMaxRequestTimes, hMaxReusableSecs,
  /// hKeepAlivePeriod). Earlier code converted these to snake_case, which the
  /// core silently ignored — so xmux (and thus upload concurrency) was lost.
  /// Pass the camelCase keys through, accepting snake_case aliases on input.
  static Map<String, dynamic> _mapXmux(Map<String, dynamic> xmux) {
    final mapped = <String, dynamic>{};
    const pairs = {
      'maxConcurrency': ['maxConcurrency', 'max_concurrency'],
      'maxConnections': ['maxConnections', 'max_connections'],
      'cMaxReuseTimes': ['cMaxReuseTimes', 'c_max_reuse_times', 'max_reuse_times'],
      'cMaxLifetimeMs': ['cMaxLifetimeMs', 'c_max_lifetime_ms', 'max_lifetime'],
      'hMaxRequestTimes': ['hMaxRequestTimes', 'h_max_request_times', 'max_requests'],
      'hMaxReusableSecs': ['hMaxReusableSecs', 'h_max_reusable_secs'],
      'hKeepAlivePeriod': ['hKeepAlivePeriod', 'h_keep_alive_period', 'keep_alive_interval'],
    };

    for (final entry in pairs.entries) {
      for (final key in entry.value) {
        final value = xmux[key];
        if (value == null) continue;
        mapped[entry.key] = value;
        break;
      }
    }

    return mapped;
  }
}
