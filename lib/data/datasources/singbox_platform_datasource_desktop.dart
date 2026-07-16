import 'dart:async';
import 'dart:developer' as dev;

import 'package:vless_vpn_app/core/errors/exceptions.dart';
import 'package:vless_vpn_app/core/hiddify/hiddify_core_service.dart';
import 'package:vless_vpn_app/data/datasources/singbox_platform_datasource.dart';
import 'package:vless_vpn_app/domain/entities/vpn_status.dart';

class SingBoxPlatformDatasourceDesktop implements SingBoxPlatformDatasource {
  static const _tag = 'SingBoxDesktop';

  final HiddifyCoreService _coreService;
  StreamSubscription<String>? _statusSub;
  StreamSubscription<({int upload, int download})>? _trafficSub;
  final _statusController = StreamController<VpnStatus>.broadcast();
  final _trafficController =
      StreamController<({int upload, int download})>.broadcast();

  SingBoxPlatformDatasourceDesktop(this._coreService);

  @override
  Future<void> startVpn({
    required String config,
    List<String> allowedApps = const [],
    List<String> disallowedApps = const [],
    String splitMode = 'none',
    String serverName = '',
  }) async {
    _log('startVpn splitMode=$splitMode allowed=${allowedApps.length} '
        'disallowed=${disallowedApps.length}');
    try {
      await _ensureListeners();
      await _coreService.startVpn(config);
    } catch (e, st) {
      _logError('startVpn failed: $e\n$st');
      throw VpnException(e.toString());
    }
  }

  @override
  Future<void> stopVpn() async {
    _log('stopVpn');
    try {
      await _coreService.stopVpn();
    } catch (e, st) {
      _logError('stopVpn failed: $e\n$st');
      throw VpnException(e.toString());
    }
  }

  @override
  Future<String> getStatus() => _coreService.getStatus();

  @override
  Stream<VpnStatus> get statusStream {
    _ensureListeners();
    return _statusController.stream;
  }

  @override
  Stream<({int upload, int download})> get trafficStream {
    _ensureListeners();
    return _trafficController.stream;
  }

  @override
  Future<String> getCoreLog() async => '';

  @override
  Future<bool> isVpnActiveForProbe() async {
    final status = await _coreService.getStatus();
    return status == 'connected' || status == 'connecting';
  }

  @override
  Future<void> applyEphemeralProxy({required String configJson}) async {
    try {
      await _coreService.applyEphemeralProxy(configJson);
    } catch (e, st) {
      _logError('applyEphemeralProxy failed: $e\n$st');
      throw VpnException(e.toString());
    }
  }

  @override
  Future<void> stopEphemeralProxy() => _coreService.stopEphemeralProxy();

  @override
  Future<Map<String, int?>> urlTestAllDelays({
    required String groupTag,
    required List<String> outboundTags,
    Duration timeout = const Duration(seconds: 30),
  }) =>
      _coreService.urlTestAllDelays(
        groupTag: groupTag,
        outboundTags: outboundTags,
        timeout: timeout,
      );

  @override
  Future<void> triggerUrlTest({required String groupTag}) =>
      _coreService.triggerUrlTest(groupTag);

  @override
  Future<Map<String, int?>> pollUrlTestDelays({
    required List<String> outboundTags,
  }) =>
      _coreService.pollUrlTestDelays(outboundTags);

  @override
  Future<void> reloadVpn({required String config, String serverName = ''}) async {
    _log('reloadVpn');
    try {
      await _coreService.reloadVpn(config);
    } catch (e, st) {
      _logError('reloadVpn failed: $e\n$st');
      throw VpnException(e.toString());
    }
  }

  Future<void> _ensureListeners() async {
    if (_statusSub != null && _trafficSub != null) return;

    await _coreService.ensureInitialized();

    _statusSub ??= _coreService.watchStatus().listen((raw) {
      _statusController.add(_parseStatus(raw));
    }, onError: (Object e, StackTrace st) {
      _logError('status stream error: $e\n$st');
    });

    _trafficSub ??= _coreService.watchTraffic().listen((stats) {
      if (!_trafficController.isClosed) {
        _trafficController.add(stats);
      }
    }, onError: (Object e, StackTrace st) {
      _logError('traffic stream error: $e\n$st');
    });
  }

  @override
  Stream<String> get notificationActionStream => const Stream.empty();

  VpnStatus _parseStatus(String raw) {
    if (raw.startsWith('error:')) {
      return VpnStatus(
        status: VpnConnectionStatus.error,
        errorMessage: raw.substring(6),
      );
    }

    return switch (raw) {
      'connecting' => const VpnStatus(status: VpnConnectionStatus.connecting),
      'connected' => const VpnStatus(status: VpnConnectionStatus.connected),
      'disconnecting' =>
        const VpnStatus(status: VpnConnectionStatus.disconnecting),
      _ => const VpnStatus(status: VpnConnectionStatus.disconnected),
    };
  }

  static void _log(String msg) =>
      dev.log(msg, name: _tag, level: 800);

  static void _logError(String msg) =>
      dev.log(msg, name: _tag, level: 1000);
}
