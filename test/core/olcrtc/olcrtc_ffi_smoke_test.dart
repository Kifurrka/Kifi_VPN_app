@Tags(['ffi'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/core/olcrtc/olcrtc_bindings.dart';

/// Smoke test exercising the real libolcrtc c-shared library over FFI.
///
/// Requires the native library to be built (native/macos/bin/libolcrtc.dylib).
/// It performs no network I/O: it only verifies symbol resolution, string
/// marshaling, and the validation/error path.
///
/// Run with: flutter test --tags ffi test/core/olcrtc/olcrtc_ffi_smoke_test.dart
void main() {
  final libExists =
      Platform.isMacOS && File('native/macos/bin/libolcrtc.dylib').existsSync();

  test('loads library, resolves symbols, reports validation errors', () {
    final b = OlcrtcBindings.instance();

    // Configuration setters must not crash.
    b
      ..setProviders()
      ..setDebug(false)
      ..setTransport('datachannel')
      ..setDns('8.8.8.8:53')
      ..setSocksListenHost('127.0.0.1')
      ..setWbToken('');

    expect(b.isRunning(), isFalse);

    // Start with an empty keyHex → engine rejects it and sets lastError.
    final started = b.start('wbstream', 'room-1', 'client-1', '', 10999);
    expect(started, isFalse);
    expect(b.lastError(), isNotEmpty);
    expect(b.isRunning(), isFalse);
  }, skip: libExists ? false : 'libolcrtc.dylib not built for this platform');
}
