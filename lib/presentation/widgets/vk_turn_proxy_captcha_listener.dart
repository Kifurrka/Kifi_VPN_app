import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:vless_vpn_app/models/tunnel_config.dart';
import 'package:vless_vpn_app/presentation/widgets/vk_captcha_webview_sheet.dart';
import 'package:vless_vpn_app/services/vk_captcha_notification_service.dart';
import 'package:vless_vpn_app/services/vk_turn_proxy_service.dart';

/// Opens VK captcha WebView in foreground; notifies when app is backgrounded.
class VkTurnProxyCaptchaListener extends StatefulWidget {
  final Widget child;

  const VkTurnProxyCaptchaListener({super.key, required this.child});

  @override
  State<VkTurnProxyCaptchaListener> createState() =>
      _VkTurnProxyCaptchaListenerState();
}

class _VkTurnProxyCaptchaListenerState extends State<VkTurnProxyCaptchaListener>
    with WidgetsBindingObserver {
  StreamSubscription<VkTurnProxyStatus>? _statusSub;
  bool _captchaSheetOpen = false;
  String _redirectUri = '';
  bool _notifiedForCurrentCaptcha = false;
  AppLifecycleState _lifecycle = AppLifecycleState.resumed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (Platform.isAndroid) {
      unawaited(VkTurnProxyService.instance.init());
      _statusSub = VkTurnProxyService.instance.statusStream.listen(_onStatus);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lifecycle = state;
    if (state == AppLifecycleState.resumed) {
      unawaited(VkCaptchaNotificationService.dismiss());
      _maybeOpenCaptchaSheet();
    }
  }

  void _onStatus(VkTurnProxyStatus status) {
    if (!VkTurnProxyService.instance.captchaPresentationEnabled) {
      if (!status.captchaRequired) {
        _notifiedForCurrentCaptcha = false;
        _redirectUri = '';
        unawaited(VkCaptchaNotificationService.dismiss());
      }
      return;
    }

    if (!status.captchaRequired) {
      _notifiedForCurrentCaptcha = false;
      _redirectUri = '';
      unawaited(VkCaptchaNotificationService.dismiss());
      return;
    }

    final uri = status.redirectUri.isNotEmpty
        ? status.redirectUri
        : _redirectUri;
    if (uri.isEmpty) return;
    _redirectUri = uri;

    if (_lifecycle == AppLifecycleState.resumed) {
      _maybeOpenCaptchaSheet();
      return;
    }

    if (!_notifiedForCurrentCaptcha) {
      _notifiedForCurrentCaptcha = true;
      unawaited(VkCaptchaNotificationService.show());
    }
  }

  void _maybeOpenCaptchaSheet() {
    if (_captchaSheetOpen || !mounted || _redirectUri.isEmpty) return;
    _captchaSheetOpen = true;
    unawaited(
      VkCaptchaWebViewSheet.show(context, redirectUri: _redirectUri).whenComplete(
        () {
          _captchaSheetOpen = false;
        },
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _statusSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
