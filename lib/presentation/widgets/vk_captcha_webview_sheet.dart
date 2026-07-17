import 'dart:async';

import 'package:flutter/material.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/core/utils/app_log.dart';
import 'package:vless_vpn_app/models/tunnel_config.dart';
import 'package:vless_vpn_app/services/vk_turn_proxy_service.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// VK captcha WebView — loads id.vk.ru/not_robot_captcha and forwards success_token.
class VkCaptchaWebViewSheet extends StatefulWidget {
  const VkCaptchaWebViewSheet({
    super.key,
    required this.redirectUri,
    this.startRevealed = false,
  });

  final String redirectUri;

  /// Open straight to the visible WebView (no auto-solve cover). Used when the
  /// user explicitly taps "Открыть капчу" — they want to solve it by hand, so
  /// skip the "Проверяем…" stub entirely.
  final bool startRevealed;

  static Future<void> show(
    BuildContext context, {
    required String redirectUri,
    bool startRevealed = false,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (_) => VkCaptchaWebViewSheet(
        redirectUri: redirectUri,
        startRevealed: startRevealed,
      ),
    );
  }

  @override
  State<VkCaptchaWebViewSheet> createState() => _VkCaptchaWebViewSheetState();
}

class _VkCaptchaWebViewSheetState extends State<VkCaptchaWebViewSheet> {
  late final WebViewController _controller;
  bool _submitting = false;

  /// While true the WebView is kept off-screen behind an opaque cover so the
  /// auto-click can run without showing the browser. Flipped to false only if
  /// the auto-solve does not produce a token in time (e.g. VK shows a slider),
  /// revealing the WebView for a manual solve.
  bool _revealed = false;
  Timer? _revealTimer;

  /// The card stays up for the whole connect: after a token is submitted we show
  /// "Подключаем…" and wait for either the next captcha (a new redirect_uri
  /// arrives on the status stream and the WebView reloads) or the tunnel coming
  /// up — the sheet only closes on that terminal state, never between captchas.
  bool _connecting = false;
  bool _closing = false;
  String _currentUri = '';
  StreamSubscription<VkTurnProxyStatus>? _statusSub;

  /// How long to let the auto-click work before falling back to a visible
  /// manual captcha. Auto-solve normally completes in ~2-3s.
  static const _autoSolveGrace = Duration(seconds: 12);

  static const _jsChannelName = 'FlutterCaptchaChannel';

  /// Prefix marking a diagnostic message (DOM dump) vs a real success_token.
  static const _diagPrefix = 'DIAG:';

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

  /// Auto-click the "not a robot" checkbox in this real WebView. The genuine
  /// browser fingerprint is what VK's antibot scores, so clicking it ourselves
  /// usually passes where synthetic Go telemetry does not. On failure the sheet
  /// stays open for a manual solve, and a one-shot DOM dump is sent back so the
  /// selector can be refined without guessing.
  static const _autoSolveScript = r'''
(function() {
  if (window.__vkAutoSolveStarted) return;
  window.__vkAutoSolveStarted = true;

  function diag(msg) {
    try { FlutterCaptchaChannel.postMessage('DIAG:' + msg); } catch (e) {}
  }

  // Fire a realistic pointer/mouse sequence at an element's center. Used for
  // the styled visual box; the native input also gets a real .click().
  function pointerSeq(el) {
    try {
      var r = el.getBoundingClientRect();
      var cx = r.left + r.width / 2, cy = r.top + r.height / 2;
      var base = { bubbles: true, cancelable: true, view: window,
                   clientX: cx, clientY: cy, button: 0 };
      ['pointerdown','mousedown','pointerup','mouseup','click'].forEach(function(type, i) {
        setTimeout(function() {
          var Ctor = type.indexOf('pointer') === 0 ? PointerEvent : MouseEvent;
          try { el.dispatchEvent(new Ctor(type, base)); } catch (e) {
            try { el.dispatchEvent(new MouseEvent(type, base)); } catch (e2) {}
          }
        }, i * (40 + Math.floor(Math.random() * 40)));
      });
    } catch (e) {}
  }

  function solve(input) {
    try { input.focus(); } catch (e) {}
    // React listens to the native click on the accessible input.
    setTimeout(function() { try { input.click(); } catch (e) {} }, 60);
    // Belt-and-suspenders: also drive the visual box the label points at.
    var box = null;
    var label = input.closest('label') ||
                document.querySelector('label[for="' + input.id + '"]');
    if (label) box = label;
    if (box) setTimeout(function() { pointerSeq(box); }, 140);
  }

  var attempts = 0;
  var dumped = false;
  var timer = setInterval(function() {
    attempts++;
    var input = document.getElementById('not-robot-captcha-checkbox') ||
                document.querySelector('input[aria-label*="robot" i]') ||
                document.querySelector('[role="checkbox"]');
    if (input) {
      diag('checkbox found (poll ' + attempts + '): ' + input.outerHTML.slice(0, 120));
      setTimeout(function() { solve(input); }, 300 + Math.floor(Math.random() * 500));
      clearInterval(timer);
      return;
    }
    if (!dumped && attempts === 6) {
      dumped = true;
      var root = document.querySelector('[class*="CheckboxPopupCaptcha" i]') || document.body;
      diag('no checkbox; container=' + (root ? root.outerHTML.slice(0, 500) : 'none'));
      // No checkbox -> this is a slider (or unknown) captcha we can't auto-solve.
      // Signal Dart to reveal the WebView right away for a manual solve instead
      // of making the user wait out the grace and tap a button.
      try { FlutterCaptchaChannel.postMessage('SLIDER'); } catch (e) {}
      clearInterval(timer);
      return;
    }
    if (attempts >= 20) clearInterval(timer);
  }, 400);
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
          unawaited(_onChannelMessage(message.message));
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) => _injectScripts(),
          onUrlChange: (_) => _injectScripts(),
        ),
      )
      ..loadRequest(Uri.parse(widget.redirectUri));

    _currentUri = widget.redirectUri;
    _revealed = widget.startRevealed;
    if (!_revealed) _armRevealTimer();
    _statusSub = VkTurnProxyService.instance.statusStream.listen(_onStatus);
  }

  void _armRevealTimer() {
    _revealTimer?.cancel();
    _revealTimer = Timer(_autoSolveGrace, () {
      if (mounted && !_submitting && !_connecting && !_revealed) {
        appLog('VkCaptcha', 'auto-solve grace elapsed — revealing for manual');
        setState(() => _revealed = true);
      }
    });
  }

  /// Drives the sheet's lifecycle from the bridge status: reload for the next
  /// captcha, or close once the tunnel is up (or the session ended).
  void _onStatus(VkTurnProxyStatus status) {
    if (!mounted || _closing) return;

    final connected =
        status.ready || status.state == 'running' || status.readyStreams >= 1;
    final ended = status.state == 'idle' || status.state == 'error';
    if (connected || ended) {
      _close();
      return;
    }

    // A new captcha in the same connect — reload the hidden WebView and let the
    // auto-click run again, keeping the same card on screen.
    if (status.captchaRequired &&
        status.redirectUri.isNotEmpty &&
        status.redirectUri != _currentUri) {
      _currentUri = status.redirectUri;
      setState(() {
        _submitting = false;
        _connecting = false;
        _revealed = false;
      });
      _armRevealTimer();
      unawaited(_controller.loadRequest(Uri.parse(status.redirectUri)));
    }
  }

  void _close() {
    if (_closing) return;
    _closing = true;
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _revealTimer?.cancel();
    unawaited(_statusSub?.cancel());
    super.dispose();
  }

  Future<void> _injectScripts() async {
    try {
      await _controller.runJavaScript(_interceptScript);
      await _controller.runJavaScript(_autoSolveScript);
    } catch (_) {}
  }

  Future<void> _onChannelMessage(String message) async {
    if (message.startsWith(_diagPrefix)) {
      appLog('VkCaptcha', message.substring(_diagPrefix.length));
      return;
    }
    if (message == 'SLIDER') {
      // Not auto-solvable — reveal the WebView immediately for a manual solve.
      _revealTimer?.cancel();
      if (mounted && !_revealed && !_submitting && !_connecting) {
        setState(() => _revealed = true);
      }
      return;
    }
    await _onToken(message);
  }

  Future<void> _onToken(String token) async {
    if (_submitting || _connecting || token.trim().isEmpty) return;
    _revealTimer?.cancel();
    setState(() => _submitting = true);
    final ok = await VkTurnProxyService.instance.submitCaptchaToken(token.trim());
    if (!mounted) return;
    if (ok) {
      // Keep the card up; the status stream closes it on connect or reloads it
      // for the next captcha.
      setState(() {
        _submitting = false;
        _connecting = true;
      });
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
    // Hidden while the auto-click runs so the browser never flashes; expands to
    // the full sheet only when a manual solve is actually needed.
    final showBrowser = _revealed && !_submitting && !_connecting;
    final height = MediaQuery.sizeOf(context).height * (showBrowser ? 0.85 : 0.28);

    return PopScope(
      canPop: !_submitting && !_connecting,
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
        // The WebView must stay laid out at real size for the auto-click to work,
        // so it always fills the sheet; the auto cover sits on top and hides it.
        child: Stack(
          children: [
            Column(
              children: [
                _header(colors, showBrowser),
                if (_submitting) const LinearProgressIndicator(minHeight: 2),
                Expanded(child: WebViewWidget(controller: _controller)),
              ],
            ),
            if (!showBrowser)
              Positioned.fill(child: _autoCover(colors)),
          ],
        ),
      ),
    );
  }

  Widget _header(AppThemeColors colors, bool showBrowser) {
    return Padding(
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
                  'Подтвердите, что вы не робот. Можно закрыть и вернуться позже.',
                  style: AppTypography.mono('', color: colors.textSecondary, size: 10),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () {
              VkTurnProxyService.instance.notifyCaptchaSheetDismissed();
              Navigator.of(context).pop();
            },
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
  }

  /// Opaque cover shown while the auto-click works — keeps the VK browser out of
  /// sight. Offers a manual escape hatch in case the auto path stalls.
  Widget _autoCover(AppThemeColors colors) {
    return Container(
      color: colors.surface,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(height: 14),
          Text(
            _connecting
                ? 'Подключаем…'
                : _submitting
                    ? 'Отправка токена…'
                    : 'Проверяем, что вы не робот…',
            style: AppTypography.heading('', color: colors.textPrimary, size: 13),
          ),
          const SizedBox(height: 4),
          Text(
            'Не закрывайте до подключения',
            style: AppTypography.mono('', color: colors.textSecondary, size: 10),
          ),
          if (!_submitting && !_connecting) ...[
            const SizedBox(height: 12),
            TextButton(
              onPressed: () {
                _revealTimer?.cancel();
                setState(() => _revealed = true);
              },
              child: const Text('Показать капчу'),
            ),
          ],
        ],
      ),
    );
  }
}
