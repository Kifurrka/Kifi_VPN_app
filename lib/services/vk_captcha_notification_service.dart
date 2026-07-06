import 'dart:io';

import 'package:flutter/services.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';

/// Shows a system notification when VK captcha is required while app is backgrounded.
class VkCaptchaNotificationService {
  VkCaptchaNotificationService._();

  static const _channel = MethodChannel(AppConstants.vkTurnProxyChannelName);

  static Future<void> show() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('showCaptchaNotification');
    } on PlatformException {
      // Non-fatal — captcha still solvable in-app after resume.
    }
  }

  static Future<void> dismiss() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('dismissCaptchaNotification');
    } on PlatformException {
      // ignore
    }
  }
}
