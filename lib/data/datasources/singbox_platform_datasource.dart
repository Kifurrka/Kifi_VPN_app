import 'dart:async';
import 'dart:developer' as dev;
import 'package:flutter/services.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/errors/exceptions.dart';
import 'package:vless_vpn_app/domain/entities/vpn_status.dart';

abstract class SingBoxPlatformDatasource {
  Future<void> startVpn({
    required String config,
    List<String> allowedApps,
    List<String> disallowedApps,
    String splitMode,
  });
  Future<void> stopVpn();
  Future<String> getStatus();
  Stream<VpnStatus> get statusStream;
  Stream<({int upload, int download})> get trafficStream;

  /// Hot-reloads the VPN configuration without tearing down the TUN interface.
  Future<void> reloadVpn({required String config});
}

class SingBoxPlatformDatasourceImpl implements SingBoxPlatformDatasource {
  static const _tag = 'SingBoxDatasource';

  static const _methodChannel =
      MethodChannel(AppConstants.methodChannelName);
  static const _statusEventChannel =
      EventChannel(AppConstants.eventChannelName);
  static const _trafficEventChannel =
      EventChannel(AppConstants.trafficChannelName);

  // ── startVpn ────────────────────────────────────────────────────────

  @override
  Future<void> startVpn({
    required String config,
    List<String> allowedApps = const [],
    List<String> disallowedApps = const [],
    String splitMode = 'none',
  }) async {
    _log('>>> startVpn | splitMode=$splitMode'
        ' | allowed=${allowedApps.length}'
        ' | disallowed=${disallowedApps.length}'
        ' | configLen=${config.length}');
    _log('Config JSON (first 600):\n${config.substring(0, config.length.clamp(0, 600))}');

    try {
      await _methodChannel.invokeMethod('startVpn', {
        'config': config,
        'allowedApps': allowedApps,
        'disallowedApps': disallowedApps,
        'splitMode': splitMode,
      });
      _log('startVpn MethodChannel call returned OK');
    } on PlatformException catch (e) {
      _logError('startVpn PlatformException: code=${e.code} msg=${e.message} details=${e.details}');
      throw VpnException(e.message ?? 'Failed to start VPN');
    } catch (e, st) {
      _logError('startVpn unexpected error: $e\n$st');
      rethrow;
    }
  }

  // ── stopVpn ─────────────────────────────────────────────────────────

  @override
  Future<void> stopVpn() async {
    _log('>>> stopVpn');
    try {
      await _methodChannel.invokeMethod('stopVpn');
      _log('stopVpn returned OK');
    } on PlatformException catch (e) {
      _logError('stopVpn PlatformException: ${e.code} ${e.message}');
      throw VpnException(e.message ?? 'Failed to stop VPN');
    }
  }

  // ── getStatus ────────────────────────────────────────────────────────

  @override
  Future<String> getStatus() async {
    try {
      final status = await _methodChannel.invokeMethod<String>('getStatus');
      _log('getStatus → $status');
      return status ?? 'disconnected';
    } on PlatformException catch (e) {
      _logError('getStatus PlatformException: ${e.code} ${e.message}');
      throw VpnException(e.message ?? 'Failed to get VPN status');
    }
  }

  // ── statusStream ─────────────────────────────────────────────────────

  @override
  Stream<VpnStatus> get statusStream {
    _log('statusStream: subscribing to EventChannel ${AppConstants.eventChannelName}');
    return _statusEventChannel.receiveBroadcastStream().map<VpnStatus>((event) {
      final raw = event as String;
      _log('statusStream event raw: "$raw"');
      final parsed = _parseStatus(raw);
      _log('statusStream parsed: ${parsed.status}${parsed.errorMessage != null ? " | error=${parsed.errorMessage}" : ""}');
      return parsed;
    }).handleError((Object e, StackTrace st) {
      _logError('statusStream error: $e\n$st');
    });
  }

  // ── reloadVpn ────────────────────────────────────────────────────────

  @override
  Future<void> reloadVpn({required String config}) async {
    _log('>>> reloadVpn | configLen=${config.length}');
    try {
      await _methodChannel.invokeMethod('reloadVpn', {'config': config});
      _log('reloadVpn MethodChannel call returned OK');
    } on PlatformException catch (e) {
      _logError('reloadVpn PlatformException: ${e.code} ${e.message}');
      throw VpnException(e.message ?? 'Failed to reload VPN config');
    }
  }

  // ── trafficStream ────────────────────────────────────────────────────

  @override
  Stream<({int upload, int download})> get trafficStream {
    _log('trafficStream: subscribing to EventChannel ${AppConstants.trafficChannelName}');
    int trafficLogCounter = 0;
    return _trafficEventChannel
        .receiveBroadcastStream()
        .map<({int upload, int download})>((event) {
      final map = event as Map<dynamic, dynamic>;
      final upload   = (map['upload']   as num).toInt();
      final download = (map['download'] as num).toInt();
      trafficLogCounter++;
      // Log every 10 ticks to avoid flooding
      if (trafficLogCounter % 10 == 0) {
        _log('trafficStream tick #$trafficLogCounter | ↑$upload B/s ↓$download B/s');
      }
      return (upload: upload, download: download);
    }).handleError((Object e, StackTrace st) {
      _logError('trafficStream error: $e\n$st');
    });
  }

  // ── Helpers ──────────────────────────────────────────────────────────

  VpnStatus _parseStatus(String raw) {
    if (raw.startsWith('error:')) {
      return VpnStatus(
        status: VpnConnectionStatus.error,
        errorMessage: raw.substring(6),
      );
    }
    return switch (raw) {
      'connecting'    => const VpnStatus(status: VpnConnectionStatus.connecting),
      'connected'     => const VpnStatus(status: VpnConnectionStatus.connected),
      'disconnecting' => const VpnStatus(status: VpnConnectionStatus.disconnecting),
      _               => const VpnStatus(status: VpnConnectionStatus.disconnected),
    };
  }

  static void _log(String msg) =>
      dev.log(msg, name: _tag, level: 800 /* INFO */);

  static void _logError(String msg) =>
      dev.log(msg, name: _tag, level: 1000 /* SEVERE */);
}
