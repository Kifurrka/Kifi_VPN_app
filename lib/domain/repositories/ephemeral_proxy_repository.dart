/// Starts/stops a short-lived sing-box instance for batch urltest probes.
abstract class EphemeralProxyRepository {
  /// Whether the main VPN tunnel is active (ephemeral proxy cannot run).
  Future<bool> get isVpnActive;

  /// Starts or hot-reloads the probe sing-box config (no TUN / mixed inbound).
  Future<void> applyConfig({required String configJson});

  Future<void> stop();

  /// Triggers urltest on [groupTag] and polls until every [outboundTag] resolves.
  Future<Map<String, int?>> measureAllUrlTestDelays({
    required String groupTag,
    required List<String> outboundTags,
    Duration timeout = const Duration(seconds: 30),
    void Function(String outboundTag, int? delayMs)? onTagResult,
    bool Function()? isCancelled,
  });
}
