import 'package:equatable/equatable.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';

/// User-tunable connection / Anti-DPI settings.
///
/// These take priority over any default values when generating the sing-box
/// config and when initialising the TUN interface, so the user can adjust VPN
/// behaviour on the fly to match their carrier / DPI environment.
class ConnectionSettings extends Equatable {
  /// MTU applied to the TUN interface (and the sing-box `tun` inbound).
  final int mtu;

  /// When true, TLS fragmentation (Anti-DPI) is injected into the outbound.
  final bool fragmentEnabled;

  /// Fragment packet size range, e.g. "10-20".
  final String fragmentLength;

  /// Fragment send interval range, e.g. "10-20".
  final String fragmentInterval;

  const ConnectionSettings({
    this.mtu = AppConstants.defaultMtu,
    this.fragmentEnabled = false,
    this.fragmentLength = AppConstants.defaultFragmentLength,
    this.fragmentInterval = AppConstants.defaultFragmentInterval,
  });

  ConnectionSettings copyWith({
    int? mtu,
    bool? fragmentEnabled,
    String? fragmentLength,
    String? fragmentInterval,
  }) {
    return ConnectionSettings(
      mtu: mtu ?? this.mtu,
      fragmentEnabled: fragmentEnabled ?? this.fragmentEnabled,
      fragmentLength: fragmentLength ?? this.fragmentLength,
      fragmentInterval: fragmentInterval ?? this.fragmentInterval,
    );
  }

  @override
  List<Object?> get props =>
      [mtu, fragmentEnabled, fragmentLength, fragmentInterval];
}
