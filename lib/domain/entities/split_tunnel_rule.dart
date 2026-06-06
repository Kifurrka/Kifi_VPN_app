import 'dart:typed_data';

import 'package:equatable/equatable.dart';

enum SplitTunnelMode {
  /// All traffic goes through VPN except specified apps
  excludeApps,

  /// Only specified apps go through VPN
  includeApps,
}

class AppRule extends Equatable {
  final String packageName;
  final String appName;
  final bool isEnabled;

  /// Raw PNG bytes of the app icon (Android). Null on desktop / when missing.
  final Uint8List? iconBytes;

  const AppRule({
    required this.packageName,
    required this.appName,
    this.isEnabled = false,
    this.iconBytes,
  });

  AppRule copyWith({
    String? packageName,
    String? appName,
    bool? isEnabled,
    Uint8List? iconBytes,
  }) {
    return AppRule(
      packageName: packageName ?? this.packageName,
      appName: appName ?? this.appName,
      isEnabled: isEnabled ?? this.isEnabled,
      iconBytes: iconBytes ?? this.iconBytes,
    );
  }

  // iconBytes is display-only data and intentionally excluded from equality.
  @override
  List<Object?> get props => [packageName, appName, isEnabled];
}

class SplitTunnelConfig extends Equatable {
  final SplitTunnelMode mode;
  final List<AppRule> rules;

  const SplitTunnelConfig({
    this.mode = SplitTunnelMode.excludeApps,
    this.rules = const [],
  });

  List<String> get enabledPackages =>
      rules.where((r) => r.isEnabled).map((r) => r.packageName).toList();

  SplitTunnelConfig copyWith({
    SplitTunnelMode? mode,
    List<AppRule>? rules,
  }) {
    return SplitTunnelConfig(
      mode: mode ?? this.mode,
      rules: rules ?? this.rules,
    );
  }

  @override
  List<Object?> get props => [mode, rules];
}
