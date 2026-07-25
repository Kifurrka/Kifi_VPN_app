import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/di/injection.dart';
import 'package:vless_vpn_app/core/olcrtc/olcrtc_server_mapping.dart';
import 'package:vless_vpn_app/core/olcrtc/olcrtc_wake_service.dart';
import 'package:vless_vpn_app/core/services/secure_storage_service.dart';
import 'package:vless_vpn_app/core/utils/olcrtc_link_parser.dart';
import 'package:vless_vpn_app/domain/entities/split_tunnel_rule.dart';
import 'package:vless_vpn_app/presentation/blocs/split_tunnel/split_tunnel_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/vpn_connection/vpn_connection_bloc.dart';
import 'package:vless_vpn_app/presentation/blocs/yandex_account/yandex_account_cubit.dart';
import 'package:vless_vpn_app/presentation/widgets/wb_create_call_sheet.dart';
import 'package:vless_vpn_app/presentation/widgets/yandex_form_submit_sheet.dart';

/// Wake-on-demand olcRTC connect: reuse (or create) a WB room → wake the server
/// into it → connect the vp8channel tunnel.
///
/// The last room is persisted and reused on the next connect: the server is
/// already sitting in it, so re-waking is cheap and it isn't dragged into a
/// fresh room every time. The WB "create call" popup only appears when there is
/// no stored room, or the stored one has expired (server returns 400).
///
/// If the wake host itself is unreachable (e.g. an LTE carrier whose whitelist
/// blocks the account API while WB/SFU stays reachable), the flow falls back to
/// the last cached uri and connects vp8 straight to the room the server is
/// still sitting in — no wake call needed.
class OlcrtcWakeConnectFlow {
  const OlcrtcWakeConnectFlow._();

  /// Ephemeral server id used for the live olcRTC session. Matches the
  /// placeholder tile so its connecting/connected state (and blink) lines up.
  static const ephemeralServerId = AppConstants.olcrtcLiveServerId;

  static Future<void> connect(
    BuildContext context, {
    required VpnConnectionBloc bloc,
    YandexAccountCubit? yandexCubit,
    SecureStorageService? storage,
    // True when the VPN is already connected to a different server and this
    // is a switch, not a fresh connect. The placeholder olcRTC tile always
    // carries an empty room id (the real one only exists post-wake) — a
    // caller that dispatches VpnSwitchServerRequested directly with that
    // placeholder sends an empty roomId to the native engine ("roomID is
    // required"). Routing switches through here too, with the right event,
    // avoids that.
    bool switching = false,
  }) async {
    final cubit = yandexCubit ?? sl<YandexAccountCubit>();
    final store = storage ?? SecureStorageService();

    // No snackbars/dialogs anywhere in this flow — the server tile's blink
    // (driven by the caller, e.g. VpnPage's _olcrtcPreparing notifier) is the
    // only feedback while waking. Failures just leave nothing connected.
    void log(String msg) => debugPrint('[OlcrtcWakeConnectFlow] $msg');

    // 1. Resolve a room and wake the server. If the wake host is unreachable
    //    (e.g. LTE whitelist blocks the account API while WB/SFU stays up),
    //    fall back to the last cached uri and connect straight to that room.
    OlcrtcWakeResult? wake;
    try {
      wake = await _resolveAndWake(context, store, cubit, log);
    } on OlcrtcWakeUnreachableException {
      final cachedUri = await store.readOlcrtcUri();
      if (cachedUri == null || cachedUri.isEmpty) {
        log('wake unreachable, no cached session');
        return;
      }
      log('wake unreachable — falling back to cached session');
      if (!context.mounted) return;
      _connectWithUri(context, bloc, cachedUri, log, switching: switching);
      return;
    }
    if (wake == null || !context.mounted) return;

    // Persist the room + uri that worked so the next connect can reuse them —
    // the uri also enables the offline fallback above.
    await store.writeOlcrtcRoom(wake.roomId);
    await store.writeOlcrtcUri(wake.uri);

    // 2. uri → config → ephemeral server → connect (vp8 guest, no WB token).
    if (!context.mounted) return;
    _connectWithUri(context, bloc, wake.uri, log, switching: switching);
  }

  /// Resolves a room (reuse stored, else create via the WB popup) and wakes the
  /// server into it. Returns null when a handled error already surfaced.
  /// Propagates [OlcrtcWakeUnreachableException] so the caller can fall back to
  /// a cached uri.
  static Future<OlcrtcWakeResult?> _resolveAndWake(
    BuildContext context,
    SecureStorageService store,
    YandexAccountCubit cubit,
    void Function(String) log,
  ) async {
    final storedRoom = await store.readOlcrtcRoom();
    if (!context.mounted) return null;

    var needCreate = storedRoom == null || storedRoom.isEmpty;
    if (!needCreate) {
      try {
        return await _wakeHandlingErrors(context, cubit, storedRoom, log);
      } on OlcrtcRoomInvalidException {
        // Stored room expired — clear it and create a fresh one.
        await store.clearOlcrtcRoom();
        needCreate = true;
      }
    }

    if (needCreate) {
      if (!context.mounted) return null;
      // The owner (WebView) stays in the freshly created room while onRoom
      // wakes the server into it — the room only lives while a participant is
      // present, so the server must join before the sheet closes. The panel
      // itself collapses the instant a room is captured (see
      // WbCreateCallSheet) — this future only resolves once onRoom finishes.
      return WbCreateCallSheet.show<OlcrtcWakeResult>(
        context,
        onRoom: (room) async {
          try {
            return await _wakeHandlingErrors(
                context, cubit, room.roomId, log);
          } on OlcrtcRoomInvalidException {
            log('WB room not recognised — giving up on this attempt');
            return null;
          }
        },
      );
    }
    return null;
  }

  /// Parses [uri] → config → ephemeral server and dispatches the connect (or
  /// switch, when [switching] — the VPN is already up on a different server).
  static void _connectWithUri(
    BuildContext context,
    VpnConnectionBloc bloc,
    String uri,
    void Function(String) log, {
    bool switching = false,
  }) {
    try {
      final parsed = const OlcrtcLinkParser().parse(uri);
      // If the uri ships a bare `vp8channel` with no tuning, the engine falls
      // back to a very conservative bitrate. Seed sane vp8 defaults so
      // throughput isn't throttled; server-provided values always win.
      final config = parsed.copyWith(
        profileName: 'olcRTC',
        vp8Fps: parsed.vp8Fps > 0 ? parsed.vp8Fps : 30,
        vp8Batch: parsed.vp8Batch > 0 ? parsed.vp8Batch : 64,
      );
      final server = config.toServer(id: ephemeralServerId);

      SplitTunnelConfig split = const SplitTunnelConfig();
      try {
        final splitState = context.read<SplitTunnelCubit>().state;
        if (splitState is SplitTunnelLoaded) split = splitState.config;
      } catch (_) {
        // SplitTunnelCubit not in scope here — default (no split) is fine.
      }

      if (switching) {
        bloc.add(
            VpnSwitchServerRequested(server: server, splitTunnelConfig: split));
      } else {
        bloc.add(
            VpnConnectRequested(server: server, splitTunnelConfig: split));
      }
    } catch (e) {
      log('invalid olcRTC uri: $e');
    }
  }

  /// Wakes the server into [room] via `command=awake` on the Yandex channel.
  /// [OlcrtcRoomInvalidException] and [OlcrtcWakeUnreachableException] are
  /// *rethrown* so the caller can decide whether to create a fresh room or
  /// fall back to a cached uri. Maps the channel's coarser status vocabulary
  /// onto the same exceptions the old direct `/olcrtc/wake` call used, so the
  /// surrounding retry/fallback logic didn't need to change. Submits the form
  /// fully headlessly — no visible sheet here, the caller's tile blink is the
  /// only feedback while this runs.
  static Future<OlcrtcWakeResult?> _wakeHandlingErrors(
    BuildContext context,
    YandexAccountCubit cubit,
    String room,
    void Function(String) log,
  ) async {
    try {
      await cubit.awake(
        (formUrl) => YandexFormSubmitSheet.submitHeadless(context, formUrl),
        room: room,
      );
    } catch (e) {
      throw const OlcrtcWakeUnreachableException();
    }

    final state = cubit.state;
    if (state is YandexAccountLoaded && state.result.olcrtc != null) {
      final awake = state.result.olcrtc!;
      return OlcrtcWakeResult(
        uri: awake.uri,
        roomId: awake.roomId,
        transport: 'vp8channel',
        idleTimeoutSec: 0,
      );
    }
    if (state is YandexAccountAwakeFailed) {
      // Server didn't recognise the room id/link — same recovery as the old
      // HTTP 400: clear it and create a fresh one.
      throw const OlcrtcRoomInvalidException();
    }
    if (state is YandexAccountPaymentRequired) {
      log('no active olcRTC subscription');
      return null;
    }
    if (state is YandexAccountError) {
      // The channel itself (form submit, disk poll, decrypt) failed — treat
      // like the wake host being unreachable so the caller falls back to a
      // cached uri instead of dead-ending.
      throw const OlcrtcWakeUnreachableException();
    }
    log('unexpected awake response');
    return null;
  }
}
