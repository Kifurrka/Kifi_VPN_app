import 'dart:async';

import 'package:flutter/material.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/services/vk_turn_proxy_service.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// VK captcha WebView — loads id.vk.ru/not_robot_captcha and forwards success_token.
class VkCaptchaWebViewSheet extends StatefulWidget {
  const VkCaptchaWebViewSheet({
    super.key,
    required this.redirectUri,
  });

  final String redirectUri;

  static Future<void> show(
    BuildContext context, {
    required String redirectUri,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (_) => VkCaptchaWebViewSheet(redirectUri: redirectUri),
    );
  }

  @override
  State<VkCaptchaWebViewSheet> createState() => _VkCaptchaWebViewSheetState();
}

class _VkCaptchaWebViewSheetState extends State<VkCaptchaWebViewSheet> {
  late final WebViewController _controller;
  bool _submitting = false;

  static const _jsChannelName = 'FlutterCaptchaChannel';

  /// Port of WireGuard CaptchaActivity intercept — VK wraps token in response.success_token.
  static const _interceptScript = r'''
(function() {
  function postToken(token) {
    if (!token) return;
    try { FlutterCaptchaChannel.postMessage(String(token)); } catch (e) {}
  }
  function extractToken(data) {
    if (!data) return null;
    if (data.response && data.response.success_token) return data.response.success_token;
    if (data.success_token) return data.success_token;
    return null;
  }

  if (!XMLHttpRequest.prototype.__vkCaptchaPatched) {
    XMLHttpRequest.prototype.__vkCaptchaPatched = true;
    var origOpen = XMLHttpRequest.prototype.open;
    var origSend = XMLHttpRequest.prototype.send;
    XMLHttpRequest.prototype.open = function() {
      this._vkCaptchaUrl = arguments[1];
      return origOpen.apply(this, arguments);
    };
    XMLHttpRequest.prototype.send = function() {
      var xhr = this;
      var url = xhr._vkCaptchaUrl;
      if (url && String(url).indexOf('captchaNotRobot.check') !== -1) {
        xhr.addEventListener('load', function() {
          try {
            var token = extractToken(JSON.parse(xhr.responseText));
            if (token) postToken(token);
          } catch (e) {}
        });
      }
      return origSend.apply(this, arguments);
    };
  }

  if (window.fetch && !window.fetch.__vkCaptchaPatched) {
    var origFetch = window.fetch;
    window.fetch = function() {
      var url = arguments[0];
      if (typeof url === 'object' && url && url.url) url = url.url;
      var p = origFetch.apply(this, arguments);
      if (typeof url === 'string' && url.indexOf('captchaNotRobot.check') !== -1) {
        p.then(function(response) { return response.clone().json(); })
         .then(function(data) {
           var token = extractToken(data);
           if (token) postToken(token);
         }).catch(function() {});
      }
      return p;
    };
    window.fetch.__vkCaptchaPatched = true;
  }

  if (!window.__vkCaptchaMessageHooked) {
    window.__vkCaptchaMessageHooked = true;
    window.addEventListener('message', function(e) {
      try {
        var data = typeof e.data === 'string' ? JSON.parse(e.data) : e.data;
        var token = extractToken(data);
        if (token) postToken(token);
      } catch (ex) {}
    });
  }
})();
''';

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..addJavaScriptChannel(
        _jsChannelName,
        onMessageReceived: (message) {
          unawaited(_onToken(message.message));
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) => _injectInterceptor(),
          onUrlChange: (_) => _injectInterceptor(),
        ),
      )
      ..loadRequest(Uri.parse(widget.redirectUri));
  }

  Future<void> _injectInterceptor() async {
    try {
      await _controller.runJavaScript(_interceptScript);
    } catch (_) {}
  }

  Future<void> _onToken(String token) async {
    if (_submitting || token.trim().isEmpty) return;
    setState(() => _submitting = true);
    final ok = await VkTurnProxyService.instance.submitCaptchaToken(token.trim());
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
    } else {
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Не удалось отправить токен капчи')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final height = MediaQuery.sizeOf(context).height * 0.85;

    return PopScope(
      canPop: !_submitting,
      onPopInvokedWithResult: (didPop, result) {
        // Neutral dismiss — bridge keeps waiting for captcha token.
      },
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
          border: Border.all(color: colors.border),
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'VK Captcha',
                          style: AppTypography.heading('', color: colors.textPrimary, size: 14),
                        ),
                        Text(
                          _submitting
                              ? 'Отправка токена…'
                              : 'Подтвердите, что вы не робот. Можно закрыть и вернуться позже.',
                          style: AppTypography.mono('', color: colors.textSecondary, size: 10),
                        ),
                      ],
                    ),
                  ),
                  if (!_submitting)
                    IconButton(
                      onPressed: () {
                        VkTurnProxyService.instance.notifyCaptchaSheetDismissed();
                        Navigator.of(context).pop();
                      },
                      icon: const Icon(Icons.close),
                    ),
                ],
              ),
            ),
            if (_submitting)
              const LinearProgressIndicator(minHeight: 2),
            Expanded(child: WebViewWidget(controller: _controller)),
          ],
        ),
      ),
    );
  }
}
