import 'package:equatable/equatable.dart';
import 'package:vless_vpn_app/domain/entities/ping_target.dart';

/// Developer-only settings for urltest probes (stored in Hive).
class DevSettings extends Equatable {
  final PingTarget pingTarget;
  final String? customPingUrl;
  final int urlTestTimeoutSec;

  const DevSettings({
    this.pingTarget = PingTarget.defaultTarget,
    this.customPingUrl,
    this.urlTestTimeoutSec = 30,
  });

  static const DevSettings defaults = DevSettings();

  String effectiveTestUrl(PingTarget target) {
    final custom = customPingUrl?.trim();
    if (custom != null && custom.isNotEmpty) return custom;
    return target.testUrl;
  }

  Duration get urlTestTimeout =>
      Duration(seconds: urlTestTimeoutSec.clamp(5, 120));

  DevSettings copyWith({
    PingTarget? pingTarget,
    String? customPingUrl,
    bool clearCustomPingUrl = false,
    int? urlTestTimeoutSec,
  }) {
    return DevSettings(
      pingTarget: pingTarget ?? this.pingTarget,
      customPingUrl:
          clearCustomPingUrl ? null : (customPingUrl ?? this.customPingUrl),
      urlTestTimeoutSec: urlTestTimeoutSec ?? this.urlTestTimeoutSec,
    );
  }

  @override
  List<Object?> get props => [pingTarget, customPingUrl, urlTestTimeoutSec];
}
