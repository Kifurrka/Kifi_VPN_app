import 'package:equatable/equatable.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';

/// User-tunable connection / Anti-DPI settings.
///
/// These take priority over any default values when generating the sing-box
/// config and when initialising the TUN interface.
class ConnectionSettings extends Equatable {
  /// MTU applied to the TUN interface (and the sing-box `tun` inbound).
  final int mtu;

  /// When true, sets `tls.fragment: true` and `tls.record_fragment: false`.
  final bool fragmentEnabled;

  const ConnectionSettings({
    this.mtu = AppConstants.defaultMtu,
    this.fragmentEnabled = false,
  });

  ConnectionSettings copyWith({
    int? mtu,
    bool? fragmentEnabled,
  }) {
    return ConnectionSettings(
      mtu: mtu ?? this.mtu,
      fragmentEnabled: fragmentEnabled ?? this.fragmentEnabled,
    );
  }

  @override
  List<Object?> get props => [mtu, fragmentEnabled];
}
