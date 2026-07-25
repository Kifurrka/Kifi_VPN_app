import 'dart:async';

import 'package:flutter/material.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Silently submits a prefilled Yandex Form (the anonymous account channel's
/// transport) in a hidden WebView and reports success/failure.
///
/// The form's fields are already filled via URL query params
/// (`YandexChannelDatasource.prepareRequest`); this widget only needs to
/// load the page and click "Отправить". Success is detected by hooking
/// `window.fetch` for the SPA's internal `postSurvey` call.
class YandexFormSubmitSheet extends StatefulWidget {
  final String formUrl;

  const YandexFormSubmitSheet({super.key, required this.formUrl});

  /// Shows the sheet and resolves true once the form was submitted
  /// successfully, false on error/timeout/dismiss.
  static Future<bool> submit(BuildContext context, String formUrl) async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (_) => YandexFormSubmitSheet(formUrl: formUrl),
    );
    return result ?? false;
  }

  /// Same submission, but with no visible UI at all — no modal, no spinner,
  /// no barrier. For callers whose own UI (e.g. a blinking server tile) is
  /// already the feedback, and where a sheet popping up would itself be the
  /// unwanted "extra window".
  static Future<bool> submitHeadless(BuildContext context, String formUrl) {
    final completer = Completer<bool>();
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _HeadlessYandexFormSubmit(
        formUrl: formUrl,
        onDone: (success) {
          if (!completer.isCompleted) completer.complete(success);
          entry.remove();
        },
      ),
    );
    Overlay.of(context, rootOverlay: true).insert(entry);
    return completer.future;
  }

  @override
  State<YandexFormSubmitSheet> createState() => _YandexFormSubmitSheetState();
}

class _YandexFormSubmitSheetState extends State<YandexFormSubmitSheet> {
  static const _channel = 'FlutterYandexFormChannel';
  static const _script = r'''
(function() {
  function send(kind) { try { FlutterYandexFormChannel.postMessage(kind); } catch (e) {} }
  if (window.fetch && !window.fetch.__yfPatched) {
    var orig = window.fetch;
    window.fetch = function() {
      var url = arguments[0];
      if (typeof url === 'object' && url && url.url) url = url.url;
      var p = orig.apply(this, arguments);
      if (String(url).indexOf('postSurvey') !== -1) {
        p.then(function(r) { send(r.ok ? 'submitted' : 'error'); })
         .catch(function() { send('error'); });
      }
      return p;
    };
    window.fetch.__yfPatched = true;
  }
  // The form's SPA actually submits via XMLHttpRequest, not window.fetch —
  // hook both so we don't miss the postSurvey call.
  if (!XMLHttpRequest.prototype.__yfPatched) {
    XMLHttpRequest.prototype.__yfPatched = true;
    var origOpen = XMLHttpRequest.prototype.open;
    XMLHttpRequest.prototype.open = function(method, url) {
      this.__yfUrl = url;
      return origOpen.apply(this, arguments);
    };
    var origSend = XMLHttpRequest.prototype.send;
    XMLHttpRequest.prototype.send = function() {
      var xhr = this;
      xhr.addEventListener('load', function() {
        if (String(xhr.__yfUrl || '').indexOf('postSurvey') !== -1) {
          send(xhr.status >= 200 && xhr.status < 300 ? 'submitted' : 'error');
        }
      });
      xhr.addEventListener('error', function() {
        if (String(xhr.__yfUrl || '').indexOf('postSurvey') !== -1) {
          send('error');
        }
      });
      return origSend.apply(this, arguments);
    };
  }
  function tryClick() {
    var btn = document.querySelector('button[type="submit"]');
    if (btn) { btn.click(); return true; }
    return false;
  }
  if (!window.__yfClicker) {
    window.__yfClicker = setInterval(function() {
      if (tryClick()) { clearInterval(window.__yfClicker); window.__yfClicker = null; }
    }, 400);
  }
})();
''';

  late final WebViewController _controller;
  Timer? _timeoutTimer;
  bool _done = false;
  // The native platform view can briefly render at its "true" position
  // before Flutter's first frame applies the off-screen transform — most
  // visible on a cold WebView (no prior instance warmed up the surface).
  // Keeping our own opaque background as the only thing on screen for one
  // extra frame before ever attaching the WebViewWidget avoids that flash.
  bool _attachWebView = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel(_channel, onMessageReceived: _onMessage)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) => _inject(),
          onUrlChange: (_) => _inject(),
        ),
      )
      ..loadRequest(Uri.parse(widget.formUrl));

    _timeoutTimer = Timer(const Duration(seconds: 20), () => _finish(false));

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _attachWebView = true);
    });
  }

  Future<void> _inject() async {
    try {
      await _controller.runJavaScript(_script);
    } catch (_) {
      // Page not ready yet; the next navigation callback retries.
    }
  }

  void _onMessage(JavaScriptMessage message) {
    if (message.message == 'submitted') {
      _finish(true);
    } else if (message.message == 'error') {
      _finish(false);
    }
  }

  void _finish(bool success) {
    if (_done || !mounted) return;
    _done = true;
    _timeoutTimer?.cancel();
    Navigator.of(context).pop(success);
  }

  @override
  void dispose() {
    _timeoutTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: 80),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadius.xl),
        ),
        child: Container(
          color: colors.background,
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              // The WebView must be laid out (nonzero size) to actually run
              // its JS, but the form itself must never be visible — parked
              // far outside the composited viewport instead of just made
              // transparent, since an opacity-0 platform view can still
              // flash through for a frame on some devices.
              if (_attachWebView)
                Positioned(
                  left: -2000,
                  top: -2000,
                  width: 360,
                  height: 640,
                  child: WebViewWidget(controller: _controller),
                ),
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(color: AppColors.primary),
                    const SizedBox(height: 20),
                    Text(
                      'Отправляем запрос…',
                      style: AppTypography.heading('',
                          color: colors.textPrimary, size: 15),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Fully invisible counterpart of [_YandexFormSubmitSheetState] — same
/// hidden-WebView submission, but hosted via [Overlay] instead of a modal
/// route, so nothing is ever shown on screen. Reuses the same injected JS.
class _HeadlessYandexFormSubmit extends StatefulWidget {
  const _HeadlessYandexFormSubmit({
    required this.formUrl,
    required this.onDone,
  });

  final String formUrl;
  final void Function(bool success) onDone;

  @override
  State<_HeadlessYandexFormSubmit> createState() =>
      _HeadlessYandexFormSubmitState();
}

class _HeadlessYandexFormSubmitState extends State<_HeadlessYandexFormSubmit> {
  static const _channel = 'FlutterYandexFormChannelHeadless';

  late final WebViewController _controller;
  Timer? _timeoutTimer;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel(_channel, onMessageReceived: _onMessage)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) => _inject(),
          onUrlChange: (_) => _inject(),
        ),
      )
      ..loadRequest(Uri.parse(widget.formUrl));

    _timeoutTimer = Timer(const Duration(seconds: 20), () => _finish(false));
  }

  Future<void> _inject() async {
    try {
      // Same script as the visible sheet, just posting to this widget's own
      // channel name.
      await _controller.runJavaScript(
        _YandexFormSubmitSheetState._script
            .replaceAll('FlutterYandexFormChannel', _channel),
      );
    } catch (_) {
      // Page not ready yet; the next navigation callback retries.
    }
  }

  void _onMessage(JavaScriptMessage message) {
    if (message.message == 'submitted') {
      _finish(true);
    } else if (message.message == 'error') {
      _finish(false);
    }
  }

  void _finish(bool success) {
    if (_done) return;
    _done = true;
    _timeoutTimer?.cancel();
    widget.onDone(success);
  }

  @override
  void dispose() {
    _timeoutTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: -2000,
      top: -2000,
      width: 360,
      height: 640,
      child: WebViewWidget(controller: _controller),
    );
  }
}
