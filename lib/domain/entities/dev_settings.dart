import 'package:equatable/equatable.dart';
import 'package:vless_vpn_app/core/utils/ping_delay_normalizer.dart';
import 'package:vless_vpn_app/domain/entities/ping_target.dart';
import 'package:vless_vpn_app/domain/entities/ping_thresholds.dart';
import 'package:vless_vpn_app/domain/entities/server_sort_mode.dart';

/// Developer / ping settings (stored in Hive).
class DevSettings extends Equatable {
  final PingTarget pingTarget;
  final String? customPingUrl;
  final int urlTestTimeoutSec;
  final PingThresholds pingThresholds;
  final ServerSortMode serverSortMode;
  /// Minutes before cached ping is stale. 0 = manual refresh only (no auto re-measure).
  final int pingCacheTtlMin;
  /// Enables 5-second hold on server tiles to open config inspector.
  final bool configEditingEnabled;
  /// When false, skips TCP node-ping and measures target latency only.
  final bool pingNodeEnabled;
  /// When false, VK TURN block is hidden on Nodes and in dev tunnel settings.
  final bool vkTurnProxySectionVisible;
  /// Unlocked via bot deep link; required for full VK TURN panel.
  final bool vkTurnProxyUnlocked;
  /// Subscription group ids whose VLESS-XHTTP nodes are hidden from the list.
  final List<String> xhttpHiddenGroupIds;

  const DevSettings({
    this.pingTarget = PingTarget.defaultTarget,
    this.customPingUrl,
    this.urlTestTimeoutSec = 15,
    this.pingThresholds = PingThresholds.defaults,
    this.serverSortMode = ServerSortMode.subscriptionOrder,
    this.pingCacheTtlMin = 0,
    this.configEditingEnabled = false,
    this.pingNodeEnabled = false,
    this.vkTurnProxySectionVisible = true,
    this.vkTurnProxyUnlocked = false,
    this.xhttpHiddenGroupIds = const [],
  });

  static const DevSettings defaults = DevSettings();

  /// Legacy field kept for migration from older builds.
  bool get autoPingOnStartup => pingCacheTtlMin > 0;

  static const List<int> pingCacheTtlOptions = [
    0, 15, 30, 60, 180, 360, 1440,
  ];

  String effectiveTestUrl(PingTarget target) {
    final custom = customPingUrl?.trim();
    if (custom != null && custom.isNotEmpty) return custom;
    return target.testUrl;
  }

  Duration get urlTestTimeout =>
      Duration(seconds: urlTestTimeoutSec.clamp(5, 30));

  DevSettings copyWith({
    PingTarget? pingTarget,
    String? customPingUrl,
    bool clearCustomPingUrl = false,
    int? urlTestTimeoutSec,
    PingThresholds? pingThresholds,
    ServerSortMode? serverSortMode,
    int? pingCacheTtlMin,
    bool? configEditingEnabled,
    bool? pingNodeEnabled,
    bool? vkTurnProxySectionVisible,
    bool? vkTurnProxyUnlocked,
    List<String>? xhttpHiddenGroupIds,
  }) {
    return DevSettings(
      pingTarget: pingTarget ?? this.pingTarget,
      customPingUrl:
          clearCustomPingUrl ? null : (customPingUrl ?? this.customPingUrl),
      urlTestTimeoutSec: urlTestTimeoutSec ?? this.urlTestTimeoutSec,
      pingThresholds: pingThresholds ?? this.pingThresholds,
      serverSortMode: serverSortMode ?? this.serverSortMode,
      pingCacheTtlMin: pingCacheTtlMin ?? this.pingCacheTtlMin,
      configEditingEnabled:
          configEditingEnabled ?? this.configEditingEnabled,
      pingNodeEnabled: pingNodeEnabled ?? this.pingNodeEnabled,
      vkTurnProxySectionVisible:
          vkTurnProxySectionVisible ?? this.vkTurnProxySectionVisible,
      vkTurnProxyUnlocked:
          vkTurnProxyUnlocked ?? this.vkTurnProxyUnlocked,
      xhttpHiddenGroupIds: xhttpHiddenGroupIds ?? this.xhttpHiddenGroupIds,
    );
  }

  @override
  List<Object?> get props => [
        pingTarget,
        customPingUrl,
        urlTestTimeoutSec,
        pingThresholds,
        serverSortMode,
        pingCacheTtlMin,
        configEditingEnabled,
        pingNodeEnabled,
        vkTurnProxySectionVisible,
        vkTurnProxyUnlocked,
        xhttpHiddenGroupIds,
      ];
}

/// Cached ping snapshot persisted between app launches.
class PingCacheSnapshot extends Equatable {
  final DateTime measuredAt;
  final Map<String, int?> nodePings;
  final Map<String, int?> targetPings;
  final PingTarget pingTarget;

  const PingCacheSnapshot({
    required this.measuredAt,
    required this.nodePings,
    required this.targetPings,
    required this.pingTarget,
  });

  bool isFreshFor(DevSettings settings, DateTime now) {
    if (pingTarget != settings.pingTarget) return false;
    if (settings.pingCacheTtlMin <= 0) return true;
    return now.difference(measuredAt).inMinutes < settings.pingCacheTtlMin;
  }

  bool shouldAutoRemeasure(DevSettings settings, DateTime now) {
    if (settings.pingCacheTtlMin <= 0) return false;
    if (pingTarget != settings.pingTarget) return true;
    return now.difference(measuredAt).inMinutes >= settings.pingCacheTtlMin;
  }

  /// True when [serverId] has a valid target-ping under the current cache TTL.
  bool hasFreshTargetPingFor(
    String serverId,
    DevSettings settings,
    DateTime now,
  ) {
    if (pingTarget != settings.pingTarget) return false;
    if (settings.pingCacheTtlMin <= 0) return false;
    if (now.difference(measuredAt).inMinutes >= settings.pingCacheTtlMin) {
      return false;
    }
    final ms = normalizeUrlTestDelay(targetPings[serverId]);
    return ms != null && ms > 0;
  }

  @override
  List<Object?> get props =>
      [measuredAt, nodePings, targetPings, pingTarget];
}
