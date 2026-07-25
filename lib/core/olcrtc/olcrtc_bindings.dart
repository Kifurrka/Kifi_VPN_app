import 'dart:developer' as dev;
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

/// Hand-written `dart:ffi` bindings for the olcRTC c-shared library
/// (`go_plugin/olcrtc/cmd/olcrtc-cgo`, exports prefixed `Olc*`).
///
/// Desktop (macOS/Windows/Linux) loads the library directly via FFI. On
/// Android the same `.so` is loaded, but the Android socket protector is wired
/// through JNI (see the VpnService work), not through this Dart layer.
class OlcrtcBindings {
  OlcrtcBindings(DynamicLibrary lib)
      : _setProviders =
            lib.lookupFunction<Void Function(), void Function()>(
                'OlcSetProviders'),
        _setTransport = lib.lookupFunction<Void Function(Pointer<Utf8>),
            void Function(Pointer<Utf8>)>('OlcSetTransport'),
        _setDns = lib.lookupFunction<Void Function(Pointer<Utf8>),
            void Function(Pointer<Utf8>)>('OlcSetDNS'),
        _setWbToken = lib.lookupFunction<Void Function(Pointer<Utf8>),
            void Function(Pointer<Utf8>)>('OlcSetWBToken'),
        _setSocksListenHost = lib.lookupFunction<Void Function(Pointer<Utf8>),
            void Function(Pointer<Utf8>)>('OlcSetSocksListenHost'),
        _setVp8Options = lib.lookupFunction<Void Function(Int64, Int64),
            void Function(int, int)>('OlcSetVP8Options'),
        _setLivenessOptions = lib.lookupFunction<
            Void Function(Int64, Int64, Int64),
            void Function(int, int, int)>('OlcSetLivenessOptions'),
        _setDebug =
            lib.lookupFunction<Void Function(Int32), void Function(int)>(
                'OlcSetDebug'),
        _start = lib.lookupFunction<
            Int64 Function(Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>,
                Pointer<Utf8>, Int64),
            int Function(Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>,
                Pointer<Utf8>, int)>('OlcStart'),
        _waitReady =
            lib.lookupFunction<Int64 Function(Int64), int Function(int)>(
                'OlcWaitReady'),
        _isRunning =
            lib.lookupFunction<Int32 Function(), int Function()>('OlcIsRunning'),
        _stop = lib.lookupFunction<Void Function(), void Function()>('OlcStop'),
        _lastError = lib.lookupFunction<Pointer<Utf8> Function(),
            Pointer<Utf8> Function()>('OlcLastError'),
        _freeString = lib.lookupFunction<Void Function(Pointer<Utf8>),
            void Function(Pointer<Utf8>)>('OlcFreeString');

  final void Function() _setProviders;
  final void Function(Pointer<Utf8>) _setTransport;
  final void Function(Pointer<Utf8>) _setDns;
  final void Function(Pointer<Utf8>) _setWbToken;
  final void Function(Pointer<Utf8>) _setSocksListenHost;
  final void Function(int, int) _setVp8Options;
  final void Function(int, int, int) _setLivenessOptions;
  final void Function(int) _setDebug;
  final int Function(
          Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>, int)
      _start;
  final int Function(int) _waitReady;
  final int Function() _isRunning;
  final void Function() _stop;
  final Pointer<Utf8> Function() _lastError;
  final void Function(Pointer<Utf8>) _freeString;

  void _withCString(String value, void Function(Pointer<Utf8>) body) {
    final ptr = value.toNativeUtf8();
    try {
      body(ptr);
    } finally {
      malloc.free(ptr);
    }
  }

  void setProviders() => _setProviders();

  void setTransport(String transport) =>
      _withCString(transport, _setTransport);

  void setDns(String dns) => _withCString(dns, _setDns);

  void setWbToken(String token) => _withCString(token, _setWbToken);

  void setSocksListenHost(String host) =>
      _withCString(host, _setSocksListenHost);

  void setVp8Options(int fps, int batchSize) => _setVp8Options(fps, batchSize);

  /// interval/timeout in ms; failures = consecutive missed pongs before a
  /// carrier reconnect. Values <= 0 reset to the engine default.
  void setLivenessOptions(int intervalMillis, int timeoutMillis, int failures) =>
      _setLivenessOptions(intervalMillis, timeoutMillis, failures);

  void setDebug(bool enabled) => _setDebug(enabled ? 1 : 0);

  /// Returns true on success. On failure, read [lastError].
  bool start(
    String carrier,
    String roomId,
    String clientId,
    String keyHex,
    int socksPort,
  ) {
    final c = carrier.toNativeUtf8();
    final r = roomId.toNativeUtf8();
    final d = clientId.toNativeUtf8();
    final k = keyHex.toNativeUtf8();
    try {
      return _start(c, r, d, k, socksPort) == 0;
    } finally {
      malloc
        ..free(c)
        ..free(r)
        ..free(d)
        ..free(k);
    }
  }

  /// Returns true when ready before the timeout. On failure, read [lastError].
  bool waitReady(int timeoutMillis) => _waitReady(timeoutMillis) == 0;

  bool isRunning() => _isRunning() != 0;

  void stop() => _stop();

  /// Reads and frees the last engine error message.
  String lastError() {
    final ptr = _lastError();
    if (ptr == nullptr) return '';
    try {
      return ptr.toDartString();
    } finally {
      _freeString(ptr);
    }
  }

  // ── Library loading ────────────────────────────────────────────────

  static const _tag = 'OlcrtcBindings';
  static OlcrtcBindings? _instance;

  /// Loads (once) and returns the bindings for the current platform.
  static OlcrtcBindings instance() => _instance ??= OlcrtcBindings(_open());

  static DynamicLibrary _open() {
    if (Platform.isAndroid) {
      return DynamicLibrary.open('libolcrtc.so');
    }
    if (Platform.isMacOS) {
      return _openFromCandidates(_macOsCandidates(), 'libolcrtc.dylib');
    }
    if (Platform.isWindows) {
      return _openFromCandidates(
          const ['libolcrtc.dll', 'native/windows/bin/libolcrtc.dll'],
          'libolcrtc.dll');
    }
    if (Platform.isLinux) {
      return _openFromCandidates(
          const ['libolcrtc.so', 'native/linux/bin/libolcrtc.so'],
          'libolcrtc.so');
    }
    throw StateError('olcRTC: unsupported platform');
  }

  static List<String> _macOsCandidates() {
    final execDir = File(Platform.resolvedExecutable).parent.path;
    return [
      '$execDir/../Frameworks/libolcrtc.dylib',
      'native/macos/bin/libolcrtc.dylib',
    ];
  }

  static DynamicLibrary _openFromCandidates(
      List<String> candidates, String bareName) {
    Object? lastError;
    for (final raw in candidates) {
      final path = File(raw).isAbsolute ? raw : File(raw).absolute.path;
      if (!File(path).existsSync()) continue;
      try {
        dev.log('Loading olcRTC native lib: $path', name: _tag);
        return DynamicLibrary.open(path);
      } catch (e) {
        lastError = e;
      }
    }
    try {
      return DynamicLibrary.open(bareName);
    } catch (e) {
      throw StateError('Failed to load olcRTC native library '
          '($bareName): ${lastError ?? e}');
    }
  }
}
