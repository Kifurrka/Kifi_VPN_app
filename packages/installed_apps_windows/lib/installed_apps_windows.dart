import 'package:flutter/services.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

abstract class InstalledAppsWindowsPlatform extends PlatformInterface {
  InstalledAppsWindowsPlatform() : super(token: _token);

  static final Object _token = Object();
  static InstalledAppsWindowsPlatform _instance = MethodChannelInstalledAppsWindows();

  static InstalledAppsWindowsPlatform get instance => _instance;

  static set instance(InstalledAppsWindowsPlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  Future<List<Map<String, String>>> getInstalledApps();
}

class MethodChannelInstalledAppsWindows extends InstalledAppsWindowsPlatform {
  static const _channel = MethodChannel('com.vpnapp/installed_apps');

  @override
  Future<List<Map<String, String>>> getInstalledApps() async {
    final raw = await _channel.invokeMethod<List<dynamic>>('getInstalledApps');
    return (raw ?? [])
        .map((item) => Map<String, String>.from(item as Map))
        .toList();
  }
}
