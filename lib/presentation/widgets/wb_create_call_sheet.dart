import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:vless_vpn_app/core/olcrtc/wb_token.dart';
import 'package:vless_vpn_app/core/services/secure_storage_service.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Result of creating a WB call: the room link/id to hand to `/api/olcrtc/wake`.
class WbRoom {
  const WbRoom({required this.roomId, required this.roomUrl});

  /// Bare room id (e.g. `wb_stream_xxxx` or a UUID).
  final String roomId;

  /// Full room URL (`https://stream.wb.ru/room/<id>`). `/wake` accepts either.
  final String roomUrl;

  @override
  String toString() => 'WbRoom($roomId)';
}

/// Opens the (already logged-in) WB stream site so the user can create a call
/// with one tap; captures the resulting room link.
///
/// Crucially, the owner (this WebView) stays IN the room while [onRoom] runs —
/// the WB room only exists while a participant is present, so the olcRTC
/// server must be commanded to join before we tear the WebView down. Unlike
/// the old modal-bottom-sheet version, the visible panel collapses the
/// instant a room is captured — [onRoom] can now take a while (it round
/// trips through the Yandex-form channel, not a fast direct HTTP call), and
/// the wake/connect UI is the server tile's blink, not a WebView left open.
/// The WebView itself stays mounted off-screen (same trick as
/// [YandexFormSubmitSheet]) so the owner keeps its WB session — and thus the
/// room — alive while [onRoom] finishes in the background.
class WbCreateCallSheet<T> extends StatefulWidget {
  const WbCreateCallSheet({
    super.key,
    required this.onRoom,
    required this.onDone,
    this.storage,
  });

  /// Runs while the owner is still in the room.
  final Future<T?> Function(WbRoom room) onRoom;

  /// Called exactly once with the final result (or null on cancel/failure).
  final void Function(T? result) onDone;

  /// Overridable for tests; defaults to the real secure store.
  final SecureStorageService? storage;

  static const url = 'https://stream.wb.ru';

  /// Shows the room-creation panel and resolves once [onRoom] settles (or
  /// the user cancels before a room exists). The panel itself collapses to
  /// an invisible, non-blocking off-screen WebView as soon as a room is
  /// captured — the returned future only completes later, once [onRoom]
  /// actually finishes.
  static Future<T?> show<T>(
    BuildContext context, {
    required Future<T?> Function(WbRoom room) onRoom,
    SecureStorageService? storage,
  }) {
    final completer = Completer<T?>();
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => WbCreateCallSheet<T>(
        onRoom: onRoom,
        storage: storage,
        onDone: (result) {
          if (!completer.isCompleted) completer.complete(result);
          entry.remove();
        },
      ),
    );
    Overlay.of(context, rootOverlay: true).insert(entry);
    return completer.future;
  }

  @override
  State<WbCreateCallSheet<T>> createState() => _WbCreateCallSheetState<T>();
}

class _WbCreateCallSheetState<T> extends State<WbCreateCallSheet<T>> {
  late final WebViewController _controller;
  late final SecureStorageService _storage =
      widget.storage ?? SecureStorageService();
  bool _handled = false;
  // Set once we've captured & stored the owner's WB account token, so the
  // olcRTC engine can join the room as the authenticated owner (not a guest).
  bool _tokenStored = false;
  // True once a room id was captured: the visible panel hides and the
  // WebView is parked off-screen while onRoom runs in the background.
  bool _collapsed = false;

  static const _channel = 'FlutterWbRoomChannel';

  /// Detects the created room from the location URL and from room-ish network
  /// responses, and forwards candidates to Dart. Logs everything under
  /// `[WBROOM]` (logcat tag `chromium`) so the exact room-link shape can be
  /// confirmed on-device.
  static const _script = r'''
(function() {
  function send(obj) { try { FlutterWbRoomChannel.postMessage(JSON.stringify(obj)); } catch (e) {} }
  function diag(m) { try { console.log('[WBROOM] ' + m); } catch (e) {} }

  // A room URL looks like https://stream.wb.ru/room/<id> (id: uuid or wb_stream_*).
  function roomFromUrl(u) {
    try {
      var m = String(u).match(/https?:\/\/[^\/]*wb\.ru\/(?:room|call)\/([A-Za-z0-9_\-]{6,})/i);
      return m ? { id: m[1], url: m[0] } : null;
    } catch (e) { return null; }
  }
  function scanKeys(o, depth) {
    // Pull a room id out of a JSON response: keys like roomId/room_id/id/room.
    if (!o || typeof o !== 'object' || depth > 4) return null;
    var keys = ['roomId','room_id','room','id','name'];
    for (var i = 0; i < keys.length; i++) {
      var v = o[keys[i]];
      if (typeof v === 'string' && /^(wb_stream_|[0-9a-f]{8}-)/i.test(v)) return v;
    }
    for (var k in o) { var r = scanKeys(o[k], depth + 1); if (r) return r; }
    return null;
  }

  // Pull the owner's WB account JWT out of localStorage so the olcRTC engine
  // can join the room as the authenticated owner instead of a guest. WB stores
  // it (wrapped) under wb_auth_auth_slice; scan other keys as a fallback.
  function findJwt() {
    try {
      var direct = localStorage.getItem('wb_auth_auth_slice');
      var hit = direct && String(direct).match(/eyJ[A-Za-z0-9_\-]+\.[A-Za-z0-9_\-]+\.[A-Za-z0-9_\-]+/);
      if (hit) return hit[0];
      for (var i = 0; i < localStorage.length; i++) {
        var v = localStorage.getItem(localStorage.key(i));
        var m = v && String(v).match(/eyJ[A-Za-z0-9_\-]+\.[A-Za-z0-9_\-]+\.[A-Za-z0-9_\-]+/);
        if (m) return m[0];
      }
    } catch (e) {}
    return null;
  }
  var tokenSent = false;
  function checkToken() {
    if (tokenSent) return;
    var t = findJwt();
    if (t) { tokenSent = true; diag('TOKEN captured len=' + t.length); send({ token: t }); }
  }

  var roomFound = false;

  // Auto-create the call so the user doesn't have to tap "Создать звонок".
  // Only fires on the landing page (before we've entered a room) and matches
  // the create-call control specifically to avoid clicking unrelated buttons.
  var createTries = 0;
  function autoCreate() {
    if (roomFound || createTries > 24) return; // give up after ~12s
    if (roomFromUrl(location.href)) return;    // already inside a room
    createTries++;
    var re = /созда(ть|йте)?\s*(звонок|встреч|конференц)|нов(ый|ая)\s*(звонок|встреч)|create\s*(call|meeting|room)|new\s*(call|meeting)|start\s*(call|meeting)/i;
    var els = document.querySelectorAll('button, a, [role="button"]');
    for (var i = 0; i < els.length; i++) {
      var t = (els[i].textContent || '').trim();
      if (t && re.test(t)) {
        diag('auto-click create: ' + t.slice(0, 40));
        try { els[i].click(); } catch (e) {}
        return;
      }
    }
  }

  var lastUrl = '';
  function checkUrl() {
    if (location.href === lastUrl) return;
    lastUrl = location.href;
    diag('url ' + location.href);
    var r = roomFromUrl(location.href);
    if (r) { roomFound = true; diag('ROOM from url id=' + r.id); send({ id: r.id, url: r.url }); }
  }
  setInterval(function(){ checkUrl(); checkToken(); autoCreate(); }, 500);
  checkUrl();
  checkToken();

  if (!window.__wbRoomPatched) {
    window.__wbRoomPatched = true;
    var of = window.fetch;
    window.fetch = function() {
      var url = arguments[0]; if (typeof url === 'object' && url && url.url) url = url.url;
      var p = of.apply(this, arguments);
      if (String(url).indexOf('wb.ru') !== -1 && /room|call|create/i.test(String(url))) {
        diag('fetch ' + String(url));
        p.then(function(x){ return x.clone().text(); }).then(function(t){
          try { var id = scanKeys(JSON.parse(t), 0); if (id) { roomFound = true; diag('ROOM from fetch id=' + id); send({ id: id, url: 'https://stream.wb.ru/room/' + id }); } } catch (e) {}
        }).catch(function(){});
      }
      return p;
    };
    var xo = XMLHttpRequest.prototype.open, xs = XMLHttpRequest.prototype.send;
    XMLHttpRequest.prototype.open = function(){ this.__u = arguments[1]; return xo.apply(this, arguments); };
    XMLHttpRequest.prototype.send = function(){
      var x = this;
      if (String(x.__u).indexOf('wb.ru') !== -1 && /room|call|create/i.test(String(x.__u))) {
        x.addEventListener('load', function(){
          diag('xhr ' + x.__u);
          try { var id = scanKeys(JSON.parse(x.responseText), 0); if (id) { roomFound = true; diag('ROOM from xhr id=' + id); send({ id: id, url: 'https://stream.wb.ru/room/' + id }); } } catch (e) {}
        });
      }
      return xs.apply(this, arguments);
    };
  }
  diag('installed @ ' + location.href);
})();
''';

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
      ..loadRequest(Uri.parse(WbCreateCallSheet.url));
  }

  Future<void> _inject() async {
    try {
      await _controller.runJavaScript(_script);
    } catch (_) {}
  }

  Future<void> _onMessage(JavaScriptMessage message) async {
    Map<String, dynamic> data;
    try {
      data = jsonDecode(message.message) as Map<String, dynamic>;
    } catch (_) {
      return;
    }

    // Owner token capture: store the account JWT so the engine joins as owner.
    final token = (data['token'] as String?)?.trim() ?? '';
    if (token.isNotEmpty) {
      await _storeOwnerToken(token);
      return;
    }

    if (_handled) return;
    final id = (data['id'] as String?)?.trim() ?? '';
    final url = (data['url'] as String?)?.trim() ?? '';
    if (id.isEmpty) return;
    _handled = true;
    debugPrint('[WbCreateCall] captured room id=$id url=$url');

    // Collapse the visible panel immediately — the caller's own UI (the
    // server tile blink) takes over from here. The WebView stays mounted
    // (just parked off-screen) so the owner keeps the room alive while the
    // server is commanded to join.
    setState(() => _collapsed = true);

    T? result;
    try {
      result = await widget.onRoom(WbRoom(roomId: id, roomUrl: url));
    } catch (e) {
      debugPrint('[WbCreateCall] onRoom error: $e');
      result = null;
    }
    widget.onDone(result);
  }

  /// Stores the captured owner JWT (once) so the olcRTC engine can present it
  /// as `auth.token` and join the room as the authenticated owner. Prefers an
  /// account (non-guest) token; never logs the raw value (PII).
  Future<void> _storeOwnerToken(String rawToken) async {
    if (_tokenStored) return;
    final decoded = WbToken.tryDecode(rawToken);
    if (decoded == null) return;
    // A guest token here keeps the engine a guest — skip it and wait for the
    // account token the WB session holds after login.
    if (decoded.isGuest) {
      debugPrint('[WbCreateCall] token is guest — skipping');
      return;
    }
    _tokenStored = true;
    await _storage.writeWbToken(decoded.raw);
    debugPrint('[WbCreateCall] owner token stored '
        '(len=${decoded.raw.length}, expired=${decoded.isExpired})');
  }

  @override
  Widget build(BuildContext context) {
    if (_collapsed) {
      // Parked far outside the composited viewport (not just transparent —
      // an opacity-0 platform view can still flash through on some devices)
      // so it keeps running without being visible or blocking touches.
      return Positioned(
        left: -2000,
        top: -2000,
        width: 360,
        height: 640,
        child: WebViewWidget(controller: _controller),
      );
    }

    final mq = MediaQuery.of(context);
    return Positioned.fill(
      child: Stack(
        children: [
          GestureDetector(
            onTap: () => widget.onDone(null),
            child: Container(color: Colors.black54),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: FractionallySizedBox(
              heightFactor: 0.9,
              widthFactor: 1,
              child: Padding(
                padding: EdgeInsets.only(top: mq.padding.top + 8),
                child: ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(16),
                  ),
                  child: Material(
                    child: Column(
                      children: [
                        AppBar(
                          title: const Text('Создать звонок WB'),
                          leading: IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () => widget.onDone(null),
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.all(10),
                          child: Text(
                            'Нажмите «Создать звонок» — ссылку подхватим автоматически.',
                            style: TextStyle(fontSize: 13),
                          ),
                        ),
                        Expanded(
                          child: WebViewWidget(controller: _controller),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
