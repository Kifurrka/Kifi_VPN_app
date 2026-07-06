import 'dart:async';
import 'dart:io';

import 'package:vless_vpn_app/domain/entities/ping_target.dart';
import 'package:vless_vpn_app/presentation/blocs/vpn_connection/vpn_connection_bloc.dart';
import 'package:vless_vpn_app/services/vpn_reconnect_notification_service.dart';

/// Watches an active VPN session and triggers reconnect reminders.
class VpnHealthMonitor {
  VpnHealthMonitor({required void Function(VpnReconnectReason reason) onNotify})
      : _onNotify = onNotify;

  final void Function(VpnReconnectReason reason) _onNotify;

  static const sessionLimit = Duration(hours: 3);
  static const probeInterval = Duration(minutes: 2);
  static const stallWindow = Duration(minutes: 3);
  static const graceAfterConnect = Duration(minutes: 2);
  static const lowSpeedBytesPerSec = 12 * 1024;
  static const lowSpeedSampleWindow = Duration(minutes: 4);
  static const lowSpeedMinDownloadBytes = 256 * 1024;
  static const activityThresholdBytesPerSec = 2048;

  bool _active = false;
  bool _sessionReminderSent = false;
  bool _healthReminderSent = false;
  DateTime? _connectedSince;
  DateTime? _lastTrafficAt;
  int _consecutiveProbeFails = 0;
  int _lowSpeedSamples = 0;
  int _windowDownloadBytes = 0;
  DateTime? _lowSpeedWindowStarted;

  Timer? _probeTimer;
  Timer? _checkTimer;

  void handleState(VpnConnectionState state) {
    if (!state.isConnected) {
      _stop();
      return;
    }

    if (!_active) {
      _start();
    }

    // Only count bidirectional traffic as healthy — a broken server still produces
    // upload bytes (apps retrying), so upload-only traffic must not mask probe failures.
    final download = state.downloadBytesPerSec;
    final throughput = state.uploadBytesPerSec + download;
    if (throughput >= activityThresholdBytesPerSec) {
      _lastTrafficAt = DateTime.now();
    }
    if (download >= activityThresholdBytesPerSec) {
      _consecutiveProbeFails = 0;
    }

    if (state.downloadBytesPerSec > 0) {
      _windowDownloadBytes += state.downloadBytesPerSec;
      if (state.downloadBytesPerSec < lowSpeedBytesPerSec) {
        _lowSpeedSamples++;
      } else {
        _lowSpeedSamples = 0;
        _windowDownloadBytes = 0;
        _lowSpeedWindowStarted = DateTime.now();
      }
    }

    if (state.connectedDuration >= sessionLimit && !_sessionReminderSent) {
      _sessionReminderSent = true;
      _onNotify(VpnReconnectReason.sessionExpired);
    }
  }

  void _start() {
    _active = true;
    _sessionReminderSent = false;
    _healthReminderSent = false;
    _connectedSince = DateTime.now();
    _lastTrafficAt = DateTime.now();
    _lowSpeedWindowStarted = DateTime.now();
    _consecutiveProbeFails = 0;
    _lowSpeedSamples = 0;
    _windowDownloadBytes = 0;

    _probeTimer?.cancel();
    _probeTimer = Timer.periodic(probeInterval, (_) => unawaited(_probe()));

    _checkTimer?.cancel();
    _checkTimer = Timer.periodic(const Duration(seconds: 30), (_) => _periodicCheck());
  }

  void _stop() {
    _active = false;
    _probeTimer?.cancel();
    _probeTimer = null;
    _checkTimer?.cancel();
    _checkTimer = null;
    _connectedSince = null;
    _lastTrafficAt = null;
    _lowSpeedWindowStarted = null;
    _sessionReminderSent = false;
    _healthReminderSent = false;
    _consecutiveProbeFails = 0;
    _lowSpeedSamples = 0;
    _windowDownloadBytes = 0;
  }

  void dispose() => _stop();

  void _periodicCheck() {
    if (!_active || _healthReminderSent) return;

    final since = _connectedSince;
    if (since == null) return;
    if (DateTime.now().difference(since) < graceAfterConnect) return;

    final lastTraffic = _lastTrafficAt;
    if (lastTraffic != null &&
        DateTime.now().difference(lastTraffic) >= stallWindow) {
      _notifyHealth(VpnReconnectReason.noTraffic);
      return;
    }

    final windowStart = _lowSpeedWindowStarted;
    if (windowStart != null &&
        DateTime.now().difference(windowStart) >= lowSpeedSampleWindow &&
        _windowDownloadBytes >= lowSpeedMinDownloadBytes &&
        _lowSpeedSamples >= 6) {
      _notifyHealth(VpnReconnectReason.lowSpeed);
    }
  }

  Future<void> _probe() async {
    if (!_active || _healthReminderSent) return;

    final since = _connectedSince;
    if (since == null ||
        DateTime.now().difference(since) < graceAfterConnect) {
      return;
    }

    final ok = await _connectivityProbe();
    if (ok) {
      _consecutiveProbeFails = 0;
      return;
    }

    _consecutiveProbeFails++;
    if (_consecutiveProbeFails >= 3) {
      _notifyHealth(VpnReconnectReason.connectivityLost);
    }
  }

  Future<bool> _connectivityProbe() async {
    final client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 8);
    try {
      final uri = Uri.parse(PingTarget.google.testUrl);
      final request = await client.getUrl(uri).timeout(const Duration(seconds: 8));
      final response = await request.close().timeout(const Duration(seconds: 8));
      await response.drain<void>().timeout(const Duration(seconds: 8));
      return response.statusCode >= 200 && response.statusCode < 400;
    } on Object {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  void _notifyHealth(VpnReconnectReason reason) {
    if (_healthReminderSent) return;
    _healthReminderSent = true;
    _onNotify(reason);
  }
}
