import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:vless_vpn_app/core/olcrtc/olcrtc_server_mapping.dart';
import 'package:vless_vpn_app/core/olcrtc/wb_room_token_service.dart';
import 'package:vless_vpn_app/core/olcrtc/wb_token.dart';
import 'package:vless_vpn_app/core/services/secure_storage_service.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/presentation/widgets/wb_login_webview_sheet.dart';

/// Presentation-layer gate for olcRTC connects.
///
/// The datachannel transport needs a valid (non-guest, unexpired) WB account
/// token. This ensures one is present before the VPN connect is dispatched,
/// launching the WB WebView login when it is missing or stale. The connector's
/// [OlcrtcTokenRequiredException] is the belt-and-suspenders backstop.
class OlcrtcConnectFlow {
  const OlcrtcConnectFlow._();

  /// Returns true when the connect may proceed. Returns false when a required
  /// WB login was cancelled or unavailable, in which case the caller must not
  /// dispatch the connect.
  static Future<bool> ensureReady(
    BuildContext context,
    Server server, {
    SecureStorageService? storage,
  }) async {
    final config = server.toOlcrtcConfig();
    debugPrint('[OlcrtcConnectFlow] ensureReady olcrtc=${server.isOlcrtc} '
        'transport=${config?.transport} requiresWbToken=${config?.requiresWbToken}');
    if (config == null || !config.requiresWbToken) {
      return true; // vp8channel / non-olcRTC: no token needed.
    }

    final store = storage ?? SecureStorageService();
    final existing = WbToken.tryDecode((await store.readWbToken()) ?? '');
    String? tokenRaw =
        (existing != null && existing.isValidAccount) ? existing.raw : null;

    if (tokenRaw == null) {
      // Need a fresh account token — the WB WebView login targets Android.
      if (!Platform.isAndroid) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content:
                  Text('Вход в WB для datachannel доступен только на Android'),
            ),
          );
        }
        return false;
      }
      if (!context.mounted) return false;
      final token = await WbLoginWebViewSheet.show(context);
      if (token == null || !token.isValidAccount) {
        return false; // user cancelled or no account token obtained.
      }
      await store.writeWbToken(token.raw);
      tokenRaw = token.raw;
    }

    // datachannel additionally needs the srv to grant canPublishData for this
    // participant. Fetch the participant id from WB and, until the bot has
    // whitelisted it, hand the user the `/olcrtc_participant_id` command.
    if (!context.mounted) return false;
    return _ensureParticipantWhitelisted(context, config.roomId, tokenRaw);
  }

  static Future<bool> _ensureParticipantWhitelisted(
    BuildContext context,
    String roomId,
    String accountToken, {
    WbRoomTokenService? tokenService,
  }) async {
    debugPrint('[OlcrtcConnectFlow] fetching participant for room=$roomId');
    final WbParticipant participant;
    try {
      participant = await (tokenService ?? WbRoomTokenService())
          .fetchParticipant(accountToken: accountToken, roomId: roomId);
    } catch (e) {
      debugPrint('[OlcrtcConnectFlow] participant fetch failed: $e');
      // If we cannot resolve the participant, let the connect proceed — the
      // engine will surface the real error rather than blocking the user.
      return true;
    }

    debugPrint('[OlcrtcConnectFlow] participant=${participant.participantId} '
        'canPublishData=${participant.canPublishData}');
    if (participant.canPublishData) {
      return true; // bot already whitelisted us — datachannel will work.
    }

    final command = '/olcrtc_participant_id ${participant.participantId}';
    await Clipboard.setData(ClipboardData(text: command));
    if (!context.mounted) return false;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Нужно разрешение на datachannel'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Отправьте боту эту команду (уже скопирована), затем '
              'переподключитесь:',
            ),
            const SizedBox(height: 8),
            SelectableText(
              command,
              style: const TextStyle(fontFamily: 'monospace'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: command));
              Navigator.of(dialogContext).pop();
            },
            child: const Text('Копировать снова'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Понятно'),
          ),
        ],
      ),
    );
    // Don't connect yet — the user needs to send the command and reconnect.
    return false;
  }
}
