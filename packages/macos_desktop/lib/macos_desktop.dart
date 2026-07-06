import 'package:flutter/services.dart';

class MacosDesktop {
  static const _channel = MethodChannel('com.vpnapp/macos_desktop');

  /// Launches [HiddifyCoreHelper] as a privileged (root) background process
  /// via osascript.  The helper starts the embedded gRPC server on port 17078
  /// and writes its PID to `/tmp/kifi_helper.pid`.
  ///
  /// Shows the macOS admin-password dialog if the app is not already running
  /// as root.  Throws a [PlatformException] if the user cancels or the helper
  /// binary is not found.
  static Future<void> launchCoreHelper({
    required String baseDir,
    required String workingDir,
    required String tempDir,
    required bool debug,
  }) async {
    await _channel.invokeMethod<void>('launchCoreHelper', {
      'baseDir': baseDir,
      'workingDir': workingDir,
      'tempDir': tempDir,
      'debug': debug,
    });
  }

  /// Sends SIGTERM (default) or SIGKILL ([force]=true) to the helper process
  /// identified by [pid] via osascript (required because the helper runs as
  /// root).
  ///
  /// Use [force]=true when cleaning up a stale/crashed process to guarantee
  /// the port is freed.  Does nothing if the process is already dead.
  static Future<void> stopCoreHelper({required int pid, bool force = false}) async {
    await _channel.invokeMethod<void>('stopCoreHelper', {
      'pid': pid,
      'force': force,
    });
  }
}
