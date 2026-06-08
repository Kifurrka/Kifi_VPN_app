import 'package:equatable/equatable.dart';
import 'package:vless_vpn_app/domain/entities/ping_target.dart';
import 'package:vless_vpn_app/domain/entities/ping_thresholds.dart';

/// Developer-only settings for urltest probes (stored in Hive).
class DevSettings extends Equatable {
  final PingTarget pingTarget;
  final String? customPingUrl;
  final int urlTestTimeoutSec;
  final bool autoPingOnStartup;
  final PingThresholds pingThresholds;

  const DevSettings({
    this.pingTarget = PingTarget.defaultTarget,
    this.customPingUrl,
    this.urlTestTimeoutSec = 15,
    this.autoPingOnStartup = true,
    this.pingThresholds = PingThresholds.defaults,
  });

  static const DevSettings defaults = DevSettings();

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
    bool? autoPingOnStartup,
    PingThresholds? pingThresholds,
  }) {
    return DevSettings(
      pingTarget: pingTarget ?? this.pingTarget,
      customPingUrl:
          clearCustomPingUrl ? null : (customPingUrl ?? this.customPingUrl),
      urlTestTimeoutSec: urlTestTimeoutSec ?? this.urlTestTimeoutSec,
      autoPingOnStartup: autoPingOnStartup ?? this.autoPingOnStartup,
      pingThresholds: pingThresholds ?? this.pingThresholds,
    );
  }

  @override
  List<Object?> get props => [
        pingTarget,
        customPingUrl,
        urlTestTimeoutSec,
        autoPingOnStartup,
        pingThresholds,
      ];
}
