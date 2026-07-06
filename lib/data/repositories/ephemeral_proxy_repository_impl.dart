import 'dart:async';
import 'dart:io';

import 'package:vless_vpn_app/data/datasources/singbox_platform_datasource.dart';
import 'package:vless_vpn_app/domain/repositories/ephemeral_proxy_repository.dart';

class EphemeralProxyRepositoryImpl implements EphemeralProxyRepository {
  final SingBoxPlatformDatasource _datasource;

  const EphemeralProxyRepositoryImpl(this._datasource);

  static const Duration _pollInterval = Duration(milliseconds: 300);

  @override
  Future<bool> get isVpnActive => _datasource.isVpnActiveForProbe();

  @override
  Future<void> applyConfig({required String configJson}) =>
      _datasource.applyEphemeralProxy(configJson: configJson);

  @override
  Future<void> stop() => _datasource.stopEphemeralProxy();

  @override
  Future<Map<String, int?>> measureAllUrlTestDelays({
    required String groupTag,
    required List<String> outboundTags,
    Duration timeout = const Duration(seconds: 30),
    void Function(String outboundTag, int? delayMs)? onTagResult,
    bool Function()? isCancelled,
  }) async {
    if (outboundTags.isEmpty) return {};

    // Android: one native group client for the whole urltest session.
    if (Platform.isAndroid) {
      if (isCancelled?.call() == true) {
        return {for (final tag in outboundTags) tag: null};
      }
      final results = await _datasource.urlTestAllDelays(
        groupTag: groupTag,
        outboundTags: outboundTags,
        timeout: timeout,
      );
      for (final tag in outboundTags) {
        onTagResult?.call(tag, results[tag]);
      }
      return results;
    }

    await _datasource.triggerUrlTest(groupTag: groupTag);

    final pending = outboundTags.toSet();
    final results = <String, int?>{for (final tag in outboundTags) tag: null};
    final stopwatch = Stopwatch()..start();

    while (pending.isNotEmpty && stopwatch.elapsed < timeout) {
      if (isCancelled?.call() == true) break;

      final snapshot = await _datasource.pollUrlTestDelays(
        outboundTags: outboundTags,
      );

      for (final tag in outboundTags) {
        if (!pending.contains(tag)) continue;
        final delay = snapshot[tag];
        if (delay == null || delay <= 0) continue;
        results[tag] = delay;
        pending.remove(tag);
        onTagResult?.call(tag, delay);
      }

      if (pending.isEmpty || stopwatch.elapsed >= timeout) break;

      final remaining = timeout - stopwatch.elapsed;
      if (remaining <= Duration.zero) break;

      final pause = remaining < _pollInterval ? remaining : _pollInterval;
      await Future<void>.delayed(pause);
    }

    for (final tag in pending) {
      onTagResult?.call(tag, null);
    }

    return results;
  }
}
