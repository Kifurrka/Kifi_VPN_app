import 'dart:async';
import 'dart:developer' as dev;
import 'dart:io';

import 'package:grpc/grpc.dart';
import 'package:vless_vpn_app/core/hiddify/core_directories.dart';
import 'package:vless_vpn_app/core/hiddify/core_interface/core_interface.dart';
import 'package:vless_vpn_app/core/hiddify/core_interface/core_interface_desktop.dart';
import 'package:vless_vpn_app/core/hiddify/core_interface/core_interface_helper.dart';
import 'package:vless_vpn_app/core/hiddify/generated/v2/hcommon/common.pb.dart';
import 'package:vless_vpn_app/core/hiddify/generated/v2/hcore/hcore.pb.dart';
import 'package:vless_vpn_app/core/hiddify/generated/v2/hcore/hcore.pbenum.dart';
import 'package:vless_vpn_app/core/hiddify/generated/v2/hcore/hcore_service.pbgrpc.dart';

class HiddifyCoreService {
  static const _tag = 'HiddifyCoreService';

  // On macOS the dylib must run in a separate privileged process (HiddifyCoreHelper)
  // because creating a utun device requires root.  On Windows the dylib is
  // loaded in-process (the OS handles privilege via UAC manifest).
  final CoreInterface _core =
      Platform.isMacOS ? CoreInterfaceHelper() : CoreInterfaceDesktop();
  CoreDirectories? _directories;
  bool _initialized = false;

  CoreClient get client => _core.bgClient;

  Future<void> ensureInitialized({bool debug = false}) async {
    if (_initialized) return;

    _directories = await CoreDirectories.create();
    final dirs = _directories!;
    final err = await _core.setup(
      dirs.baseDir.path,
      dirs.workingDir.path,
      dirs.tempDir.path,
      debug,
    );
    if (err.isNotEmpty) {
      throw StateError('Hiddify core setup failed: $err');
    }

    _initialized = true;
    dev.log('Hiddify core initialized', name: _tag);
  }

  StartRequest _buildStartRequest(String config, {required bool delayStart}) {
    return StartRequest(
      configContent: config,
      enableRawConfig: true,
      configName: 'kifi-vpn',
      disableMemoryLimit: true,
      delayStart: delayStart,
    );
  }

  Future<void> startVpn(String config) async {
    await ensureInitialized();
    final response = await client.start(_buildStartRequest(config, delayStart: false));
    _ensureOk(response, 'start');
  }

  Future<void> reloadVpn(String config) async {
    await ensureInitialized();
    final response = await client.restart(_buildStartRequest(config, delayStart: true));
    _ensureOk(response, 'restart');
  }

  Future<void> stopVpn() async {
    if (!_initialized) return;
    try {
      await client.stop(Empty());
    } on GrpcError catch (e) {
      if (e.code != StatusCode.unknown) rethrow;
    }
    await _core.stop();
  }

  Stream<String> watchStatus() async* {
    await ensureInitialized();
    yield* client.coreInfoListener(Empty()).map(_mapCoreState);
  }

  Stream<({int upload, int download})> watchTraffic() async* {
    await ensureInitialized();

    await for (final info in client.getSystemInfoStream(Empty())) {
      if (!info.trafficAvailable) continue;
      yield (
        upload: info.uplink.toInt(),
        download: info.downlink.toInt(),
      );
    }
  }

  Future<String> getStatus() async {
    if (!_initialized) return 'disconnected';

    try {
      final response = await client.coreInfoListener(Empty()).first.timeout(
            const Duration(seconds: 2),
          );
      return _mapCoreState(response);
    } catch (_) {
      return 'disconnected';
    }
  }

  String _mapCoreState(CoreInfoResponse response) {
    return switch (response.coreState) {
      CoreStates.STARTING => 'connecting',
      CoreStates.STARTED => 'connected',
      CoreStates.STOPPING => 'disconnecting',
      CoreStates.STOPPED => 'disconnected',
      _ => 'disconnected',
    };
  }

  void _ensureOk(CoreInfoResponse response, String action) {
    if (response.messageType == MessageType.EMPTY ||
        response.messageType == MessageType.ALREADY_STARTED) {
      return;
    }

    final message = response.message.isNotEmpty
        ? response.message
        : response.messageType.name;
    throw StateError('Failed to $action VPN: $message');
  }
}
