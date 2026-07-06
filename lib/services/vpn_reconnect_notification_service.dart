import 'dart:io';

import 'package:flutter/services.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';

enum VpnReconnectReason {
  sessionExpired,
  connectivityLost,
  noTraffic,
  lowSpeed,
}

/// Android system notification suggesting VPN reconnect.
class VpnReconnectNotificationService {
  VpnReconnectNotificationService._();

  static const _channel = MethodChannel(AppConstants.methodChannelName);

  static String _reasonKey(VpnReconnectReason reason) => switch (reason) {
        VpnReconnectReason.sessionExpired => 'session_expired',
        VpnReconnectReason.connectivityLost => 'connectivity_lost',
        VpnReconnectReason.noTraffic => 'no_traffic',
        VpnReconnectReason.lowSpeed => 'low_speed',
      };

  static Future<void> show(VpnReconnectReason reason) async {
    if (!Platform.isAndroid || !AppConstants.vpnReconnectNotificationsEnabled) {
      return;
    }
    try {
      await _channel.invokeMethod<void>(
        'showReconnectNotification',
        {'reason': _reasonKey(reason)},
      );
    } on PlatformException {
      // Non-fatal — user can reconnect manually.
    }
  }

  static Future<void> dismiss() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('dismissReconnectNotification');
    } on PlatformException {
      // ignore
    }
  }
}
