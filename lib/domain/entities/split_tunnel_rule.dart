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

  const AppRule({
    required this.packageName,
    required this.appName,
    this.isEnabled = false,
  });

  AppRule copyWith({
    String? packageName,
    String? appName,
    bool? isEnabled,
  }) {
    return AppRule(
      packageName: packageName ?? this.packageName,
      appName: appName ?? this.appName,
      isEnabled: isEnabled ?? this.isEnabled,
    );
  }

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
