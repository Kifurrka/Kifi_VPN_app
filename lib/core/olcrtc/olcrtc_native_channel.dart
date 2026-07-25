import 'dart:developer' as dev;
import 'dart:io';

import 'package:flutter/services.dart';

/// MethodChannel to the Android olcRTC native protector (OlcrtcPlugin).
///
/// Installing the protector wires the engine's WebRTC/ICE sockets to
/// [VpnService.protect] via JNI. It is a no-op on non-Android platforms, where
/// the engine sockets are not subject to a VpnService tunnel.
class OlcrtcNativeChannel {
  const OlcrtcNativeChannel();

  static const _channel = MethodChannel('olcrtc/native');
  static const _tag = 'OlcrtcNativeChannel';

  /// Installs the socket protector against the running VpnService.
  /// Returns true when installed, false when no VPN service is active yet.
  Future<bool> installProtector() async {
    if (!Platform.isAndroid) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('installProtector');
      return ok ?? false;
    } on PlatformException catch (e) {
      dev.log('installProtector failed: ${e.message}', name: _tag);
      return false;
    }
  }

  Future<void> clearProtector() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod('clearProtector');
    } on PlatformException catch (e) {
      dev.log('clearProtector failed: ${e.message}', name: _tag);
    }
  }
}
