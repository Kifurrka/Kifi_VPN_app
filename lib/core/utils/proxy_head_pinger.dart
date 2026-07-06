import 'dart:io';

import 'package:vless_vpn_app/core/utils/singbox_config_builder.dart';

/// Measures RTT via HTTP through a local sing-box mixed inbound.
class ProxyHeadPinger {
  static final Uri defaultTestUri = Uri.parse(
    'http://cp.cloudflare.com/generate_204',
  );

  const ProxyHeadPinger();

  /// Tries HEAD first, then GET if HEAD fails or returns an error status.
  Future<int?> probeDelayMs({
    Uri? testUrl,
    Duration timeout = const Duration(seconds: 15),
    int proxyPort = SingBoxConfigBuilder.probeCommandInboundPort,
  }) async {
    final uri = testUrl ?? defaultTestUri;
    final head = await _requestDelayMs(
      uri: uri,
      useHead: true,
      timeout: timeout,
      proxyPort: proxyPort,
    );
    if (head != null) return head;

    return _requestDelayMs(
      uri: uri,
      useHead: false,
      timeout: timeout,
      proxyPort: proxyPort,
    );
  }

  Future<int?> headDelayMs({
    Uri? testUrl,
    Duration timeout = const Duration(seconds: 15),
    int proxyPort = SingBoxConfigBuilder.probeCommandInboundPort,
  }) =>
      probeDelayMs(testUrl: testUrl, timeout: timeout, proxyPort: proxyPort);

  Future<int?> _requestDelayMs({
    required Uri uri,
    required bool useHead,
    required Duration timeout,
    required int proxyPort,
  }) async {
    final client = HttpClient();
    client.connectionTimeout = timeout;
    client.findProxy = (_) => 'PROXY 127.0.0.1:$proxyPort';

    HttpClientRequest? request;
    try {
      final stopwatch = Stopwatch()..start();
      request = useHead
          ? await client.headUrl(uri).timeout(timeout)
          : await client.getUrl(uri).timeout(timeout);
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
}
