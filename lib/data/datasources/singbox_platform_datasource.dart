import 'dart:async';
import 'dart:developer' as dev;
import 'package:flutter/services.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/utils/ping_delay_normalizer.dart';
import 'package:vless_vpn_app/core/errors/exceptions.dart';
import 'package:vless_vpn_app/domain/entities/vpn_status.dart';

abstract class SingBoxPlatformDatasource {
  Future<void> startVpn({
    required String config,
    List<String> allowedApps,
    List<String> disallowedApps,
    String splitMode,
    String serverName,
  });
  Future<void> stopVpn();
  Future<String> getStatus();
  Stream<VpnStatus> get statusStream;
  Stream<({int upload, int download})> get trafficStream;

  /// Hot-reloads the VPN configuration without tearing down the TUN interface.
  Future<void> reloadVpn({required String config, String serverName});

  /// Returns the tail of the sing-box core log (Android: box.log).
  Future<String> getCoreLog();

  /// True when the main VPN tunnel is up (ephemeral proxy cannot run).
  Future<bool> isVpnActiveForProbe();

  /// Starts or hot-reloads a proxy-only sing-box instance with mixed inbound.
  Future<void> applyEphemeralProxy({required String configJson});

  Future<void> stopEphemeralProxy();

  /// Batch urltest: one call tests all [outboundTags] in [groupTag].
  Future<Map<String, int?>> urlTestAllDelays({
    required String groupTag,
    required List<String> outboundTags,
    Duration timeout = const Duration(seconds: 30),
  });

  /// Fires sing-box urltest on [groupTag] (ephemeral proxy must be active).
  Future<void> triggerUrlTest({required String groupTag});

  /// Returns current urltest delay ms per [outboundTag], or null when pending.
  Future<Map<String, int?>> pollUrlTestDelays({
    required List<String> outboundTags,
  });

  /// Android notification actions bridged to Flutter (e.g. "connect").
  Stream<String> get notificationActionStream;
}

class SingBoxPlatformDatasourceImpl implements SingBoxPlatformDatasource {
  static const _tag = 'SingBoxDatasource';

  static const _methodChannel =
      MethodChannel(AppConstants.methodChannelName);
  static const _statusEventChannel =
      EventChannel(AppConstants.eventChannelName);
  static const _trafficEventChannel =
      EventChannel(AppConstants.trafficChannelName);
  static const _notificationActionEventChannel =
      EventChannel(AppConstants.notificationActionChannelName);

  // ── startVpn ────────────────────────────────────────────────────────

  @override
  Future<void> startVpn({
    required String config,
    List<String> allowedApps = const [],
    List<String> disallowedApps = const [],
    String splitMode = 'none',
    String serverName = '',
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
        'serverName': serverName,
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
      if (parsed.status == VpnConnectionStatus.error) {
        unawaited(_dumpCoreLog('statusStream'));
      }
      return parsed;
    }).handleError((Object e, StackTrace st) {
      _logError('statusStream error: $e\n$st');
    });
  }

  // ── reloadVpn ────────────────────────────────────────────────────────

  @override
  Future<void> reloadVpn({required String config, String serverName = ''}) async {
    _log('>>> reloadVpn | configLen=${config.length}');
    try {
      await _methodChannel.invokeMethod('reloadVpn', {
        'config': config,
        'serverName': serverName,
      });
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

  @override
  Stream<String> get notificationActionStream {
    return _notificationActionEventChannel
        .receiveBroadcastStream()
        .map((event) => event as String)
        .handleError((Object e, StackTrace st) {
      _logError('notificationActionStream error: $e\n$st');
    });
  }

  // ── getCoreLog ───────────────────────────────────────────────────────

  @override
  Future<String> getCoreLog() async {
    try {
      final log = await _methodChannel.invokeMethod<String>('getCoreLog');
      return log ?? '';
    } on PlatformException catch (e) {
      _logError('getCoreLog PlatformException: ${e.code} ${e.message}');
      throw VpnException(e.message ?? 'Failed to read core log');
    }
  }

  @override
  Future<bool> isVpnActiveForProbe() async {
    final status = await getStatus();
    return status == 'connected' || status == 'connecting';
  }

  @override
  Future<void> applyEphemeralProxy({required String configJson}) async {
    _log('>>> applyEphemeralProxy | configLen=${configJson.length}');
    try {
      final ok = await _methodChannel.invokeMethod<bool>('applyEphemeralProxy', {
        'config': configJson,
      });
      if (ok != true) {
        throw VpnException('Ephemeral proxy apply failed');
      }
      _log('applyEphemeralProxy OK');
    } on PlatformException catch (e) {
      _logError('applyEphemeralProxy PlatformException: ${e.code} ${e.message}');
      throw VpnException(e.message ?? 'Failed to apply ephemeral proxy');
    }
  }

  @override
  Future<void> stopEphemeralProxy() async {
    _log('>>> stopEphemeralProxy');
    try {
      await _methodChannel.invokeMethod('stopEphemeralProxy');
    } on PlatformException catch (e) {
      _logError('stopEphemeralProxy PlatformException: ${e.code} ${e.message}');
    }
  }

  @override
  Future<Map<String, int?>> urlTestAllDelays({
    required String groupTag,
    required List<String> outboundTags,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    _log('>>> urlTestAllDelays group=$groupTag tags=${outboundTags.length}');
    try {
      final raw = await _methodChannel.invokeMethod<Map<dynamic, dynamic>>(
        'urlTestAllDelays',
        {
          'groupTag': groupTag,
          'outboundTags': outboundTags,
          'timeoutMs': timeout.inMilliseconds,
        },
      );
      if (raw == null) return {for (final t in outboundTags) t: null};
      return {
        for (final entry in raw.entries)
          entry.key as String: _parseDelay(entry.value),
      };
    } on PlatformException catch (e) {
      _logError('urlTestAllDelays PlatformException: ${e.code} ${e.message}');
      throw VpnException(e.message ?? 'Urltest failed');
    }
  }

  int? _parseDelay(dynamic value) {
    if (value == null) return null;
    return normalizeUrlTestDelay((value as num).toInt());
  }

  @override
  Future<void> triggerUrlTest({required String groupTag}) async {
    _log('>>> triggerUrlTest group=$groupTag');
    try {
      await _methodChannel.invokeMethod('triggerUrlTest', {
        'groupTag': groupTag,
      });
    } on PlatformException catch (e) {
      _logError('triggerUrlTest PlatformException: ${e.code} ${e.message}');
      throw VpnException(e.message ?? 'Urltest trigger failed');
    }
  }

  @override
  Future<Map<String, int?>> pollUrlTestDelays({
    required List<String> outboundTags,
  }) async {
    try {
      final raw = await _methodChannel.invokeMethod<Map<dynamic, dynamic>>(
        'pollUrlTestDelays',
        {'outboundTags': outboundTags},
      );
      if (raw == null) return {for (final t in outboundTags) t: null};
      return {
        for (final entry in raw.entries)
          entry.key as String: _parseDelay(entry.value),
      };
    } on PlatformException catch (e) {
      _logError('pollUrlTestDelays PlatformException: ${e.code} ${e.message}');
      return {for (final t in outboundTags) t: null};
    }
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

  Future<void> _dumpCoreLog(String context) async {
    try {
      final log = await getCoreLog();
      if (log.isNotEmpty) {
        _logError('sing-box core log ($context):\n$log');
      }
    } catch (e) {
      _logError('Failed to read core log ($context): $e');
    }
  }

  static void _log(String msg) =>
      dev.log(msg, name: _tag, level: 800 /* INFO */);

  static void _logError(String msg) =>
      dev.log(msg, name: _tag, level: 1000 /* SEVERE */);
}
