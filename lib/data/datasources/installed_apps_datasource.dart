import 'package:flutter/services.dart';
import 'package:installed_apps_macos/installed_apps_macos.dart';
import 'package:installed_apps_windows/installed_apps_windows.dart';
import 'package:vless_vpn_app/domain/entities/split_tunnel_rule.dart';

abstract class InstalledAppsDatasource {
  Future<List<AppRule>> getInstalledApps();
}

class InstalledAppsDatasourceAndroid implements InstalledAppsDatasource {
  static const _channel = MethodChannel('com.vpnapp/installed_apps');

  @override
  Future<List<AppRule>> getInstalledApps() async {
    final raw = await _channel.invokeMethod<List<dynamic>>('getInstalledApps');
    return _parse(raw);
  }

  List<AppRule> _parse(List<dynamic>? raw) {
    return (raw ?? [])
        .map((e) => Map<dynamic, dynamic>.from(e as Map))
        .map(
          (map) => AppRule(
            packageName: (map['packageName'] as String?) ?? '',
            appName: (map['appName'] as String?) ?? '',
            iconBytes: map['icon'] is Uint8List
                ? map['icon'] as Uint8List
                : (map['icon'] is List
                    ? Uint8List.fromList(List<int>.from(map['icon'] as List))
                    : null),
          ),
        )
        .where((r) => r.packageName.isNotEmpty)
        .toList();
  }
}

class InstalledAppsDatasourceWindows implements InstalledAppsDatasource {
  @override
  Future<List<AppRule>> getInstalledApps() async {
    final raw = await InstalledAppsWindowsPlatform.instance.getInstalledApps();
    return raw
        .map(
          (map) => AppRule(
            packageName: map['packageName'] ?? '',
            appName: map['appName'] ?? '',
          ),
        )
        .where((r) => r.packageName.isNotEmpty)
        .toList();
  }
}

class InstalledAppsDatasourceMacOS implements InstalledAppsDatasource {
  @override
  Future<List<AppRule>> getInstalledApps() async {
    final raw = await InstalledAppsMacosPlatform.instance.getInstalledApps();
    return raw
        .map(
          (map) => AppRule(
            packageName: map['packageName'] ?? '',
            appName: map['appName'] ?? '',
          ),
        )
        .where((r) => r.packageName.isNotEmpty)
        .toList();
  }
}
