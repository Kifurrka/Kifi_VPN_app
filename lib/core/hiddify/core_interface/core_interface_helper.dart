import 'dart:async';
import 'dart:developer' as dev;
import 'dart:io';

import 'package:grpc/grpc.dart';
import 'package:macos_desktop/macos_desktop.dart';
import 'package:vless_vpn_app/core/hiddify/core_interface/core_interface.dart';
import 'package:vless_vpn_app/core/hiddify/generated/v2/hcore/hcore_service.pbgrpc.dart';

/// macOS-only [CoreInterface] that delegates sing-box to a privileged
/// out-of-process helper ([HiddifyCoreHelper]) instead of loading the dylib
/// inside the Flutter process.
///
/// Flow:
///   1. [setup] launches HiddifyCoreHelper via osascript (admin dialog).
///   2. Polls TCP 127.0.0.1:17078 until the helper's gRPC server is ready.
///   3. Creates a [CoreClient] connected to the helper.
///   4. [stop] sends a SIGTERM to the helper PID stored in [_pidFile].
class CoreInterfaceHelper extends CoreInterface {
  static const _tag = 'CoreInterfaceHelper';
  static const _port = 17078;
  static const _pidFile = '/tmp/kifi_helper.pid';
  static const _pollInterval = Duration(milliseconds: 100);
  static const _pollMaxAttempts = 80; // 8 seconds total

  @override
  Future<String> setup(
    String baseDir,
    String workingDir,
    String tempDir,
    bool debug,
  ) async {
    try {
      // Kill any stale helper from a previous session before launching a new one.
      await _killStaleHelper();

      await MacosDesktop.launchCoreHelper(
        baseDir: baseDir,
        workingDir: workingDir,
        tempDir: tempDir,
        debug: debug,
      );
    } on Exception catch (e) {
      return 'Failed to launch Hiddify core helper: $e';
    }

    dev.log('Helper launched, waiting for gRPC port $_port...', name: _tag);

    final ready = await _waitForPort();
    if (!ready) {
      return 'Hiddify core helper did not start within '
          '${_pollMaxAttempts * _pollInterval.inMilliseconds ~/ 1000} seconds '
          '(port $_port unreachable). Check /tmp/kifi_core_helper.log';
    }

    dev.log('Helper gRPC server is ready on port $_port', name: _tag);

    bgClient = fgClient = CoreClient(
      ClientChannel(
        '127.0.0.1',
        port: _port,
        options: const ChannelOptions(
          credentials: ChannelCredentials.insecure(),
        ),
      ),
    );

    return '';
  }

  @override
  Future<bool> stop() async {
    try {
      final pidStr = await File(_pidFile).readAsString();
      final pid = int.tryParse(pidStr.trim());
      if (pid == null) {
        dev.log('Invalid PID in $_pidFile', name: _tag, level: 900);
        return false;
      }
      await MacosDesktop.stopCoreHelper(pid: pid);
      dev.log('Sent SIGTERM to helper PID $pid', name: _tag);
      return true;
    } catch (e) {
      dev.log('stop: $_pidFile not found or kill failed: $e',
          name: _tag, level: 900);
      return false;
    }
  }

  /// Polls TCP 127.0.0.1:[_port] until it accepts a connection or the
  /// attempt limit is reached.
  Future<bool> _waitForPort() async {
    for (var i = 0; i < _pollMaxAttempts; i++) {
      try {
        final socket = await Socket.connect(
          '127.0.0.1',
          _port,
          timeout: _pollInterval,
        );
        await socket.close();
        return true;
      } catch (_) {
        await Future<void>.delayed(_pollInterval);
      }
    }
    return false;
  }

  /// Clears a stale [_pidFile] left by a crashed/previous helper.
  ///
  /// We deliberately do NOT kill the old process here: doing so needs admin
  /// privileges (the helper runs as root) and would pop a second password
  /// dialog.  Instead, the privileged launch command itself starts with
  /// `killall -9 HiddifyCoreHelper`, which frees port 17078 under the *same*
  /// single admin prompt.  Leftover root helpers also self-exit once their
  /// parent app is gone (they watch its PID), so this is just bookkeeping.
  Future<void> _killStaleHelper() async {
    try {
      await File(_pidFile).delete();
    } catch (_) {
      // No PID file — nothing to do.
    }
  }
}
