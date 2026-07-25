import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:vless_vpn_app/core/olcrtc/wb_auth_response_parser.dart';
import 'package:vless_vpn_app/core/olcrtc/wb_token.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// WB (Wildberries Stream) phone+SMS login for olcRTC's datachannel transport.
///
/// Loads `stream.wb.ru/login`, lets the user authenticate (phone → SMS), and
/// intercepts the `auth-stream.wb.ru/v2/auth` response via injected JS to
/// capture the account access token. The captured token is validated
/// (`guest == false`) before it is returned to the caller.
///
/// Privacy: the token and phone number are PII. The token is only handed back
/// to the caller (which persists it in secure storage) and is never logged.
class WbLoginWebViewSheet extends StatefulWidget {
  const WbLoginWebViewSheet({super.key});

  /// The WB stream login entry point.
  static const loginUrl = 'https://stream.wb.ru/login';

  /// Shows the sheet and resolves with a validated account [WbToken], or null
  /// if the user dismissed it or no valid (non-guest) token was obtained.
  static Future<WbToken?> show(BuildContext context) {
    return showModalBottomSheet<WbToken>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      isDismissible: true,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (_) => const WbLoginWebViewSheet(),
    );
  }

  @override
  State<WbLoginWebViewSheet> createState() => _WbLoginWebViewSheetState();
}

class _WbLoginWebViewSheetState extends State<WbLoginWebViewSheet> {
  late final WebViewController _controller;
  bool _submitting = false;
  bool _handled = false;

  /// JS that hooks fetch/XHR and forwards any auth response body to Dart, and
  /// periodically scans web storage / cookies for a JWT. The Dart side decides
  /// which payload actually carries the account token.
  ///
  /// Messages are `{kind, url?, body?, key?}`:
  ///   net     — an intercepted network response (url + body)
  ///   storage — a JWT-looking value found in storage/cookies (key + body)
  ///   diag    — a plain diagnostic line (url)
  static const _channel = 'FlutterWbAuthChannel';
  static const _interceptScript = r'''
(function() {
  function send(obj) {
    try { FlutterWbAuthChannel.postMessage(JSON.stringify(obj)); } catch (e) {}
  }
  // console.log surfaces under logcat tag "chromium" — reliable, unlike Dart
  // dev.log. We never log the token value, only its shape.
  function diag(msg) { try { console.log('[WBDIAG] ' + msg); } catch (e) {} }
  function looksJwt(v) {
    return typeof v === 'string' && v.split('.').length === 3 && v.length > 40;
  }
  function jwtGuest(v) {
    try {
      var p = JSON.parse(atob(v.split('.')[1].replace(/-/g,'+').replace(/_/g,'/')));
      var g = p.guest;
      if (typeof g !== 'boolean' && p.metadata) {
        try { g = JSON.parse(p.metadata).guest; } catch (e) {}
      }
      return 'guest=' + g + ' exp=' + p.exp + ' keys=' + Object.keys(p).join(',');
    } catch (e) { return 'undecodable'; }
  }
  function isAuth(url) {
    url = String(url || '');
    return url.indexOf('auth') !== -1 || url.indexOf('token') !== -1 ||
           url.indexOf('login') !== -1 || url.indexOf('wb.ru') !== -1;
  }
  // Find which storage/cookie holds a given bearer value.
  function findSource(b) {
    try {
      for (var i = 0; i < localStorage.length; i++) {
        var k = localStorage.key(i);
        var v = localStorage.getItem(k);
        if (v === b) return 'local:' + k;
        if (v && v.indexOf(b) !== -1) return 'local(sub):' + k;
      }
    } catch (e) {}
    try {
      for (var j = 0; j < sessionStorage.length; j++) {
        var sk = sessionStorage.key(j);
        var sv = sessionStorage.getItem(sk);
        if (sv === b) return 'session:' + sk;
        if (sv && sv.indexOf(b) !== -1) return 'session(sub):' + sk;
      }
    } catch (e) {}
    try {
      var found = null;
      String(document.cookie || '').split(';').forEach(function(c){
        var p = c.split('='); if (p.slice(1).join('=').trim() === b) found = 'cookie:' + p[0].trim();
      });
      if (found) return found;
    } catch (e) {}
    return 'unmatched';
  }
  // Report the actual Bearer sent to stream.wb.ru: its source + JWT claim keys.
  function reportBearer(url, auth) {
    try {
      var b = String(auth || '').replace(/^Bearer\s+/i, '');
      if (b.length < 20) return;
      diag('APIBEARER ' + url + ' src=' + findSource(b) + ' ' + jwtGuest(b));
    } catch (e) {}
  }
  function matchBearer(auth) {
    var b = String(auth || '').replace(/^Bearer\s+/i, '');
    return findSource(b);
  }

  if (!XMLHttpRequest.prototype.__wbPatched) {
    XMLHttpRequest.prototype.__wbPatched = true;
    var origOpen = XMLHttpRequest.prototype.open;
    var origSend = XMLHttpRequest.prototype.send;
    XMLHttpRequest.prototype.open = function() {
      this.__wbUrl = arguments[1];
      return origOpen.apply(this, arguments);
    };
    var origSetHeader = XMLHttpRequest.prototype.setRequestHeader;
    XMLHttpRequest.prototype.setRequestHeader = function(name, value) {
      try {
        if (String(name).toLowerCase() === 'authorization' &&
            String(this.__wbUrl || '').indexOf('wb.ru') !== -1) {
          reportBearer(String(this.__wbUrl), value);
        }
      } catch (e) {}
      return origSetHeader.apply(this, arguments);
    };
    XMLHttpRequest.prototype.send = function() {
      var xhr = this;
      var url = xhr.__wbUrl;
      xhr.addEventListener('load', function() {
        try {
          diag('xhr ' + url);
          if (isAuth(url)) send({kind: 'net', url: String(url), body: xhr.responseText});
        } catch (e) {}
      });
      return origSend.apply(this, arguments);
    };
  }

  if (window.fetch && !window.fetch.__wbPatched) {
    var origFetch = window.fetch;
    window.fetch = function() {
      var url = arguments[0];
      if (typeof url === 'object' && url && url.url) url = url.url;
      var p = origFetch.apply(this, arguments);
      diag('fetch ' + String(url));
      try {
        if (String(url).indexOf('wb.ru') !== -1) {
          var auth = null;
          // Headers may live on a Request object (arguments[0]) or in init.headers.
          var sources = [arguments[0] && arguments[0].headers, arguments[1] && arguments[1].headers];
          for (var si = 0; si < sources.length && !auth; si++) {
            var h = sources[si];
            if (!h) continue;
            if (typeof h.get === 'function') auth = h.get('authorization') || h.get('Authorization');
            else if (Array.isArray(h)) { h.forEach(function(p){ if (String(p[0]).toLowerCase()==='authorization') auth = p[1]; }); }
            else { auth = h.authorization || h.Authorization; }
          }
          if (auth) reportBearer(String(url), auth);
          else diag('no-auth-header ' + String(url));
        }
      } catch (e) {}
      if (isAuth(url)) {
        p.then(function(r) { return r.clone().text(); })
         .then(function(text) { send({kind: 'net', url: String(url), body: text}); })
         .catch(function() {});
      }
      return p;
    };
    window.fetch.__wbPatched = true;
  }

  // Periodic storage/cookie scan: catches tokens the app persists after login,
  // even when the /auth response itself was missed.
  function scanStore(store, label) {
    if (!store) return;
    try {
      for (var i = 0; i < store.length; i++) {
        var k = store.key(i);
        var v = store.getItem(k);
        if (looksJwt(v)) {
          diag('JWT ' + label + ':' + k + ' ' + jwtGuest(v));
          send({kind: 'storage', key: label + ':' + k, body: v});
        } else if (v && v.length < 4000 && v.indexOf('.') !== -1) {
          // token may be nested in a JSON blob
          try {
            var o = JSON.parse(v);
            (function walk(x, path){
              if (!x || typeof x !== 'object') return;
              for (var kk in x) {
                if (looksJwt(x[kk])) {
                  diag('JWT ' + label + ':' + k + path + '.' + kk + ' ' + jwtGuest(x[kk]));
                  send({kind: 'storage', key: label + ':' + k + path + '.' + kk, body: x[kk]});
                } else if (x[kk] && typeof x[kk] === 'object') walk(x[kk], path + '.' + kk);
              }
            })(o, '');
          } catch (e) {}
        }
      }
    } catch (e) {}
  }
  // One-time structural dump of both auth slices, so we can see where a stream
  // access token lives even when it is nested inside a JSON object.
  function dumpSlice(k) {
    try {
      var v = localStorage.getItem(k);
      if (!v) { diag('slice ' + k + ' = <absent>'); return; }
      if (looksJwt(v)) { diag('slice ' + k + ' = JWT ' + jwtGuest(v)); return; }
      try {
        var o = JSON.parse(v);
        diag('slice ' + k + ' = object keys=' + Object.keys(o).join(','));
        (function walk(x, path){
          if (!x || typeof x !== 'object') return;
          for (var kk in x) {
            if (looksJwt(x[kk])) diag('  nested JWT ' + k + path + '.' + kk + ' ' + jwtGuest(x[kk]));
            else if (x[kk] && typeof x[kk] === 'object') walk(x[kk], path + '.' + kk);
          }
        })(o, '');
      } catch (e) { diag('slice ' + k + ' = raw(len=' + v.length + ')'); }
    } catch (e) {}
  }

  if (!window.__wbScan) {
    diag('interceptor installed @ ' + location.href);
    dumpSlice('wb_auth_auth_slice');
    dumpSlice('wb_stream_auth_slice');
    window.__wbScan = setInterval(function() {
      try {
        var lk = []; for (var i=0;i<localStorage.length;i++) lk.push(localStorage.key(i));
        diag('scan localStorage keys: ' + lk.join(','));
      } catch (e) { diag('localStorage read error: ' + e); }
      scanStore(window.localStorage, 'local');
      scanStore(window.sessionStorage, 'session');
      try {
        String(document.cookie || '').split(';').forEach(function(c) {
          var parts = c.split('='); var v = parts.slice(1).join('=');
          if (looksJwt(v)) {
            diag('JWT cookie:' + (parts[0]||'').trim() + ' ' + jwtGuest(v));
            send({kind: 'storage', key: 'cookie:' + (parts[0]||'').trim(), body: v});
          }
        });
      } catch (e) {}
    }, 2000);
  }
})();
''';

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel(_channel, onMessageReceived: _onAuthMessage)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) => _inject(),
          onUrlChange: (_) => _inject(),
        ),
      )
      ..loadRequest(Uri.parse(WbLoginWebViewSheet.loginUrl));
  }

  Future<void> _inject() async {
    try {
      await _controller.runJavaScript(_interceptScript);
    } catch (_) {
      // Page not ready yet; the next navigation callback retries.
    }
  }

  void _onAuthMessage(JavaScriptMessage message) {
    if (_handled) return;

    Map<String, dynamic> env;
    try {
      env = jsonDecode(message.message) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    final kind = env['kind'] as String? ?? 'net';

    if (kind == 'diag') {
      debugPrint('[WbLogin] req ${env['url']}');
      return;
    }

    // Locate a JWT: storage messages carry it directly in body; net messages
    // need parsing out of the response.
    final String? token;
    if (kind == 'storage') {
      final body = env['body'];
      token = (body is String && body.split('.').length >= 2)
          ? body
          : WbAuthResponseParser.findToken(body);
    } else {
      token = WbAuthResponseParser.extractFromEnvelope(message.message);
    }

    final source = kind == 'storage' ? 'storage[${env['key']}]' : 'net[${env['url']}]';
    if (token == null) {
      if (kind == 'net') debugPrint('[WbLogin] $source: no token in body');
      return;
    }

    final decoded = WbToken.tryDecode(token);
    if (decoded == null) {
      debugPrint('[WbLogin] $source: token not decodable');
      return;
    }
    debugPrint('[WbLogin] $source: token found guest=${decoded.isGuest} expired=${decoded.isExpired}');
    if (decoded.isGuest || decoded.isExpired) {
      // Keep waiting for the account token that follows the phone+SMS login.
      return;
    }
    _handled = true;
    debugPrint('[WbLogin] $source: ACCOUNT token accepted');
    setState(() => _submitting = true);
    Navigator.of(context).pop(decoded);
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.only(top: mq.padding.top + 8),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Вход в WB'),
            leading: IconButton(
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.of(context).maybePop(),
            ),
          ),
          body: Stack(
            children: [
              WebViewWidget(controller: _controller),
              if (_submitting)
                const ColoredBox(
                  color: Colors.black54,
                  child: Center(child: CircularProgressIndicator()),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
