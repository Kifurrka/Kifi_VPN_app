import 'package:flutter/services.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

abstract class InstalledAppsMacosPlatform extends PlatformInterface {
  InstalledAppsMacosPlatform() : super(token: _token);

  static final Object _token = Object();
  static InstalledAppsMacosPlatform _instance = MethodChannelInstalledAppsMacos();

  static InstalledAppsMacosPlatform get instance => _instance;

  static set instance(InstalledAppsMacosPlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  Future<List<Map<String, String>>> getInstalledApps();
}

class MethodChannelInstalledAppsMacos extends InstalledAppsMacosPlatform {
  static const _channel = MethodChannel('com.vpnapp/installed_apps');

  @override
  Future<List<Map<String, String>>> getInstalledApps() async {
    final raw = await _channel.invokeMethod<List<dynamic>>('getInstalledApps');
    return (raw ?? [])
        .map((item) => Map<String, String>.from(item as Map))
        .toList();
  }
}
