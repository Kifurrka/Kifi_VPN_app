import 'dart:developer' as dev;
import 'dart:ffi';
import 'dart:io';
import 'dart:math';

import 'package:ffi/ffi.dart';
import 'package:grpc/grpc.dart';
import 'package:vless_vpn_app/core/hiddify/core_interface/core_interface.dart';
import 'package:vless_vpn_app/core/hiddify/generated/hiddify_core_generated_bindings.dart';
import 'package:vless_vpn_app/core/hiddify/generated/v2/hcore/hcore.pbenum.dart';
import 'package:vless_vpn_app/core/hiddify/generated/v2/hcore/hcore_service.pbgrpc.dart';

class CoreInterfaceDesktop extends CoreInterface {
  static const _tag = 'CoreInterfaceDesktop';
  static const _port = 17078;

  static HiddifyCoreNativeLibrary? _box;
  static final String _secret = _generateSecret(100);

  static HiddifyCoreNativeLibrary get _nativeLibrary {
    if (_box != null) return _box!;
    if (Platform.isWindows) {
      _box = _loadWindowsLibrary();
    } else if (Platform.isMacOS) {
      _box = _loadMacOSLibrary();
    } else {
      throw StateError('Unsupported platform for native Hiddify library');
    }
    return _box!;
  }

  static HiddifyCoreNativeLibrary _loadWindowsLibrary() {
    Object? lastError;
    for (final name in ['hiddify-core.dll', 'libcore.dll']) {
      try {
        dev.log('Loading native core: $name', name: _tag);
        return HiddifyCoreNativeLibrary(DynamicLibrary.open(name));
      } catch (e) {
        lastError = e;
      }
    }
    throw StateError('Failed to load hiddify core native library: $lastError');
  }

  static HiddifyCoreNativeLibrary _loadMacOSLibrary() {
    // Release: Contents/MacOS/kifi_vpn -> up one -> Contents/Frameworks/hiddify-core.dylib
    final execDir = File(Platform.resolvedExecutable).parent.path;
    final candidates = [
      '$execDir/../Frameworks/hiddify-core.dylib',
      // flutter run (debug): project root relative path
      'native/macos/bin/hiddify-core.dylib',
    ];

    Object? lastError;
    for (final raw in candidates) {
      final normalized = File(raw).absolute.path;
      if (!File(normalized).existsSync()) continue;
      try {
        dev.log('Loading native core: $normalized', name: _tag);
        return HiddifyCoreNativeLibrary(DynamicLibrary.open(normalized));
      } catch (e) {
        lastError = e;
      }
    }
    throw StateError(
      'Failed to load hiddify-core.dylib '
      '(resolvedExecutable=${Platform.resolvedExecutable}): $lastError',
    );
  }

  static String _generateSecret(int length) {
    const chars =
        'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final random = Random.secure();
    return List.generate(length, (_) => chars[random.nextInt(chars.length)])
        .join();
  }

  @override
  Future<String> setup(
    String baseDir,
    String workingDir,
    String tempDir,
    bool debug,
  ) async {
    const channelOption = ChannelCredentials.insecure();

    // Load the native library (Windows: DLL, macOS: dylib in-process via FFI).
    // This starts the gRPC server inside the Flutter process itself.
    final errPtr = _nativeLibrary.setup(
      baseDir.toNativeUtf8().cast(),
      workingDir.toNativeUtf8().cast(),
      tempDir.toNativeUtf8().cast(),
      SetupMode.GRPC_NORMAL_INSECURE.value,
      '127.0.0.1:$_port'.toNativeUtf8().cast(),
      _secret.toNativeUtf8().cast(),
      0,
      debug ? 1 : 0,
    );
    final err = errPtr.cast<Utf8>().toDartString();
    if (err.isNotEmpty) {
      return err;
    }

    bgClient = fgClient = CoreClient(
      ClientChannel(
        '127.0.0.1',
        port: _port,
        options: const ChannelOptions(credentials: channelOption),
      ),
    );

    dev.log('Core gRPC started in-process on 127.0.0.1:$_port', name: _tag);
    return '';
  }

  @override
  Future<bool> stop() async {
    try {
      final errPtr = _nativeLibrary.stop();
      final err = errPtr.cast<Utf8>().toDartString();
      if (err.isNotEmpty) {
        dev.log('Native stop returned: $err', name: _tag, level: 900);
      }
      return err.isEmpty;
    } catch (e) {
      dev.log('Native stop failed: $e', name: _tag, level: 900);
      return false;
    }
  }
}
