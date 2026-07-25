import 'dart:async';
import 'package:flutter/foundation.dart';
import 'dart:io';
import 'dart:isolate';

import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/errors/exceptions.dart';
import 'package:vless_vpn_app/core/olcrtc/olcrtc_bindings.dart';
import 'package:vless_vpn_app/models/olcrtc_config.dart';

/// Drives the olcRTC engine (SOCKS5 tunnel) through [OlcrtcBindings].
///
/// The engine is a process-wide singleton, so this service is stateless beyond
/// caching the requested SOCKS port. Blocking native calls ([OlcWaitReady],
/// [OlcStop]) are offloaded to a short-lived isolate that shares the same Go
/// runtime in-process.
class OlcrtcService {
  OlcrtcService({OlcrtcBindings? bindings}) : _injectedBindings = bindings;

  static const _tag = 'OlcrtcService';

  /// True once the engine has actually been started in this process. Guards
  /// [teardownIfTouched] so a plain VPN disconnect never loads the ~30 MB
  /// libolcrtc.so (and its Go runtime, whose GC would add jank) when olcRTC was
  /// never used.
  static bool _engineTouched = false;

  // Bindings load the native library on first access — keep it lazy so merely
  // constructing the service (e.g. for teardown checks) does not load it.
  final OlcrtcBindings? _injectedBindings;
  OlcrtcBindings? _resolvedBindings;
  OlcrtcBindings get _bindings =>
      _resolvedBindings ??= _injectedBindings ?? OlcrtcBindings.instance();

  int _socksPort = AppConstants.olcrtcDefaultSocksPort;

  int get socksPort => _socksPort;

  bool get isRunning => _bindings.isRunning();

  /// Tears down the engine + protector only if olcRTC was started this session.
  /// A no-op (no native load) otherwise — safe to call on every VPN disconnect.
  static Future<void> teardownIfTouched() async {
    if (!_engineTouched) return;
    await OlcrtcService().disconnect();
  }

  /// Starts the tunnel and waits until the SOCKS listener is ready.
  ///
  /// [clientId] must be a stable non-empty device id (the engine maps it to
  /// DeviceID). [wbToken] is required for the `datachannel` transport.
  Future<void> connect(
    OlcrtcConfig config, {
    required String clientId,
    String wbToken = '',
    int? socksPort,
    String? dns,
    int readyTimeoutMillis = 20000,
    bool debug = false,
  }) async {
    if (clientId.trim().isEmpty) {
      throw const VpnException('olcRTC requires a non-empty client id');
    }
    if (config.requiresWbToken && wbToken.trim().isEmpty) {
      throw const VpnException(
        'datachannel transport requires a WB account token',
      );
    }

    _engineTouched = true;

    if (isRunning) {
      await disconnect();
    }

    _socksPort = socksPort ?? AppConstants.olcrtcDefaultSocksPort;

    _bindings
      ..setProviders()
      ..setDebug(debug)
      ..setTransport(config.transport)
      ..setDns(dns ?? AppConstants.olcrtcDefaultDns)
      // Android tun2socks connects from the tun interface, so bind wide there.
      ..setSocksListenHost(Platform.isAndroid ? '0.0.0.0' : '127.0.0.1')
      ..setWbToken(wbToken);

    if (config.vp8Fps > 0 || config.vp8Batch > 0) {
      _bindings.setVp8Options(config.vp8Fps, config.vp8Batch);
    }

    if (config.transport == 'datachannel') {
      // datachannel carries no media, so the connection needs longer to start
      // returning control pongs. The default liveness (≈18s) tears the session
      // down and re-joins, colliding with the srv's control phase (reconnect
      // loop, traffic never flows). Relax it so the session can settle.
      _bindings.setLivenessOptions(15000, 120000, 30);
    }

    debugPrint(
      '[$_tag] connect: carrier=${config.carrier} transport=${config.transport} '
      'room=${config.roomId} port=$_socksPort',
    );

    final started = _bindings.start(
      config.carrier,
      config.roomId,
      clientId,
      config.keyHex,
      _socksPort,
    );
    if (!started) {
      final err = _bindings.lastError();
      debugPrint('[$_tag] START FAILED: $err');
      throw VpnException('olcRTC start failed: $err');
    }

    final ok = await Isolate.run(() {
      return OlcrtcBindings.instance().waitReady(readyTimeoutMillis);
    });
    if (!ok) {
      final err = _bindings.lastError();
      debugPrint('[$_tag] NOT READY: $err');
      await disconnect();
      throw VpnException('olcRTC not ready: $err');
    }
    debugPrint('[$_tag] connect: ready on 127.0.0.1:$_socksPort');
  }

  /// Gracefully stops the tunnel. Idempotent.
  Future<void> disconnect() async {
    if (!isRunning) return;
    await Isolate.run(() => OlcrtcBindings.instance().stop());
    debugPrint('[$_tag] disconnect: stopped');
  }
}
