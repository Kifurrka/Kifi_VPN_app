import 'package:flutter/foundation.dart';

import 'package:uuid/uuid.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/errors/exceptions.dart';
import 'package:vless_vpn_app/core/olcrtc/olcrtc_native_channel.dart';
import 'package:vless_vpn_app/core/olcrtc/olcrtc_server_mapping.dart';
import 'package:vless_vpn_app/core/olcrtc/olcrtc_service.dart';
import 'package:vless_vpn_app/core/olcrtc/wb_token.dart';
import 'package:vless_vpn_app/core/services/secure_storage_service.dart';
import 'package:vless_vpn_app/core/utils/singbox_config_builder.dart';
import 'package:vless_vpn_app/data/datasources/singbox_platform_datasource.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';

/// Orchestrates an olcRTC tunnel: WB-token gating → engine (SOCKS) → sing-box
/// tun2socks → Android socket protector. Composes the primitives built in
/// M1–M5; the WB-login UI itself lives in the presentation layer, gated by the
/// [OlcrtcTokenRequiredException] this connector throws.
class OlcrtcConnector {
  OlcrtcConnector({
    required SingBoxPlatformDatasource datasource,
    OlcrtcService? engine,
    SecureStorageService? storage,
    SingBoxConfigBuilder configBuilder = const SingBoxConfigBuilder(),
    OlcrtcNativeChannel nativeChannel = const OlcrtcNativeChannel(),
    int socksPort = AppConstants.olcrtcDefaultSocksPort,
  })  : _datasource = datasource,
        _engine = engine,
        _storage = storage ?? SecureStorageService(),
        _configBuilder = configBuilder,
        _native = nativeChannel,
        _socksPort = socksPort;

  static const _tag = 'OlcrtcConnector';

  final SingBoxPlatformDatasource _datasource;
  // Created lazily so token-gating (and tests) never load the native library.
  OlcrtcService? _engine;
  OlcrtcService get _engineOrCreate => _engine ??= OlcrtcService();
  final SecureStorageService _storage;
  final SingBoxConfigBuilder _configBuilder;
  final OlcrtcNativeChannel _native;
  final int _socksPort;

  /// Connects the olcRTC tunnel for [server].
  ///
  /// Throws [OlcrtcTokenRequiredException] when the datachannel transport needs
  /// a valid WB account token and none is stored — the caller shows the WB
  /// login, persists the token, then retries.
  Future<void> connect(Server server) async {
    final config = server.toOlcrtcConfig();
    if (config == null) {
      throw const VpnException('Not an olcRTC server');
    }

    final rawStored = (await _storage.readWbToken()) ?? '';
    final decoded = WbToken.tryDecode(rawStored);
    if (config.requiresWbToken && (decoded == null || !decoded.isValidAccount)) {
      throw const OlcrtcTokenRequiredException();
    }
    // Use the unwrapped token: WB stores it wrapped, and wrapper bytes must not
    // reach the engine's Authorization header (401 otherwise).
    final wbToken = decoded?.raw ?? rawStored;
    if (wbToken.isNotEmpty) {
      // Safe shape check (no PII): a clean token is `eyJ…` with 3 segments.
      final pfx = wbToken.length >= 3 ? wbToken.substring(0, 3) : wbToken;
      debugPrint('[$_tag] wbToken len=${wbToken.length} '
          'parts=${wbToken.split('.').length} pfx=$pfx');
    }

    final clientId = await _ensureClientId();
    debugPrint('[$_tag] engine.connect room=${config.roomId} '
        'transport=${config.transport} client=$clientId');

    // 1) Engine up: opens the local SOCKS listener. RTC sockets dial out
    //    directly here (no tunnel yet).
    try {
      await _engineOrCreate.connect(
        config,
        clientId: clientId,
        wbToken: wbToken,
        socksPort: _socksPort,
        // Verbose engine logging for datachannel only (still unproven path);
        // vp8channel stays quiet for performance.
        debug: config.transport == 'datachannel',
      );
    } on VpnException catch (e) {
      // "guests cannot create rooms" (WB 403) means the reused/cached room has
      // died — a guest can only JOIN an existing room, not recreate it. Drop
      // the stale room+uri so the next connect creates a fresh WB room instead
      // of hammering the dead one.
      if (_isRoomGoneError(e.message)) {
        debugPrint('[$_tag] room gone — clearing cached olcRTC room/uri');
        await _storage.clearOlcrtcRoom();
        await _storage.clearOlcrtcUri();
        throw const OlcrtcRoomGoneException();
      }
      rethrow;
    }

    // 2) Best-effort: protect future engine sockets against the tunnel that is
    //    about to come up. exclude_package in the config is the primary bypass.
    await _native.installProtector();

    // 3) sing-box TUN → the engine's SOCKS listener.
    final vpnConfig = _configBuilder.buildOlcrtc(socksPort: _socksPort);
    debugPrint('[$_tag] connect: starting tun2socks for ${server.name}');
    await _datasource.startVpn(
      config: vpnConfig,
      splitMode: 'none',
      serverName: server.name,
    );
  }

  Future<void> disconnect() async {
    await _native.clearProtector();
    try {
      await _datasource.stopVpn();
    } finally {
      await _engineOrCreate.disconnect();
    }
  }

  /// Recognises the WB "room is gone / guest cannot recreate it" failure from
  /// the engine's error string (surfaced via OlcrtcService "not ready").
  static bool _isRoomGoneError(String message) {
    final m = message.toLowerCase();
    return m.contains('guests cannot create rooms') ||
        m.contains('cannot create room');
  }

  Future<String> _ensureClientId() async {
    final existing = await _storage.readDeviceUuid();
    if (existing != null && existing.isNotEmpty) return existing;
    final generated = const Uuid().v4();
    await _storage.writeDeviceUuid(generated);
    return generated;
  }
}
