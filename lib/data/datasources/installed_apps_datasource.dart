import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:installed_apps_macos/installed_apps_macos.dart';
import 'package:installed_apps_windows/installed_apps_windows.dart';
import 'package:vless_vpn_app/domain/entities/split_tunnel_rule.dart';

abstract class InstalledAppsDatasource {
  List<AppRule>? get cachedApps;

  Future<void> warmCache();

  Future<List<AppRule>> getInstalledApps({bool forceRefresh = false});
}

/// Parses raw platform channel payloads off the main isolate when large.
List<AppRule> parseAppRulesFromRaw(List<dynamic>? raw) {
  return (raw ?? [])
      .map((e) => Map<String, dynamic>.from(e as Map))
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

abstract class InstalledAppsDatasourceBase implements InstalledAppsDatasource {
  List<AppRule>? _cache;
  Future<List<AppRule>>? _inFlight;

  @override
  List<AppRule>? get cachedApps => _cache;

  @override
  Future<void> warmCache() => getInstalledApps();

  @override
  Future<List<AppRule>> getInstalledApps({bool forceRefresh = false}) async {
    if (!forceRefresh && _cache != null) return _cache!;
    if (!forceRefresh && _inFlight != null) return _inFlight!;

    _inFlight = fetchApps().then((apps) {
      _cache = apps;
      _inFlight = null;
      return apps;
    });

    try {
      return await _inFlight!;
    } catch (e) {
      _inFlight = null;
      rethrow;
    }
  }

  Future<List<AppRule>> fetchApps();
}

class InstalledAppsDatasourceAndroid extends InstalledAppsDatasourceBase {
  static const _channel = MethodChannel('com.vpnapp/installed_apps');

  @override
  Future<List<AppRule>> fetchApps() async {
    final raw = await _channel.invokeMethod<List<dynamic>>('getInstalledApps');
    if ((raw?.length ?? 0) > 50) {
      return compute(parseAppRulesFromRaw, raw);
    }
    return parseAppRulesFromRaw(raw);
  }
}

class InstalledAppsDatasourceWindows extends InstalledAppsDatasourceBase {
  @override
  Future<List<AppRule>> fetchApps() async {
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

class InstalledAppsDatasourceMacOS extends InstalledAppsDatasourceBase {
  @override
  Future<List<AppRule>> fetchApps() async {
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
