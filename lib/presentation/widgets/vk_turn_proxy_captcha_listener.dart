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

  /// The native headless solver handles captchas silently (foreground and
  /// background). We only fall back to the visible sheet / notification if the
  /// captcha is still unsolved after this grace window.
  Timer? _graceTimer;
  static const _graceDelay = Duration(seconds: 10);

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
      // If a captcha is still pending, let the native solver keep working and
      // only fall back to the sheet after the grace window.
      if (_redirectUri.isNotEmpty) _armGraceFallback();
    }
  }

  void _cancelGrace() {
    _graceTimer?.cancel();
    _graceTimer = null;
  }

  void _onStatus(VkTurnProxyStatus status) {
    if (!VkTurnProxyService.instance.captchaPresentationEnabled) {
      if (!status.captchaRequired) {
        _notifiedForCurrentCaptcha = false;
        _redirectUri = '';
        _cancelGrace();
        unawaited(VkCaptchaNotificationService.dismiss());
      }
      return;
    }

    if (!status.captchaRequired) {
      _notifiedForCurrentCaptcha = false;
      _redirectUri = '';
      _cancelGrace();
      unawaited(VkCaptchaNotificationService.dismiss());
      return;
    }

    final uri = status.redirectUri.isNotEmpty
        ? status.redirectUri
        : _redirectUri;
    if (uri.isEmpty) return;
    _redirectUri = uri;

    // Native headless solver gets first crack; arm the visible fallback only.
    _armGraceFallback();
  }

  /// Opens the sheet (foreground) or shows the notification (background) if the
  /// captcha has not been cleared by the native solver within [_graceDelay].
  void _armGraceFallback() {
    if (_graceTimer != null || _captchaSheetOpen) return;
    _graceTimer = Timer(_graceDelay, () {
      _graceTimer = null;
      if (!mounted || _redirectUri.isEmpty) return;
      if (_lifecycle == AppLifecycleState.resumed) {
        _maybeOpenCaptchaSheet();
      } else if (!_notifiedForCurrentCaptcha) {
        _notifiedForCurrentCaptcha = true;
        unawaited(VkCaptchaNotificationService.show());
      }
    });
  }

  void _maybeOpenCaptchaSheet() {
    if (_captchaSheetOpen || !mounted || _redirectUri.isEmpty) return;
    _captchaSheetOpen = true;
    // We only get here after the grace window, i.e. the headless solver already
    // failed — so it's a hard/slider captcha. Skip the "Проверяем…" cover and
    // show the WebView straight away.
    unawaited(
      VkCaptchaWebViewSheet.show(
        context,
        redirectUri: _redirectUri,
        startRevealed: true,
      ).whenComplete(() {
        _captchaSheetOpen = false;
      }),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _statusSub?.cancel();
    _graceTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
