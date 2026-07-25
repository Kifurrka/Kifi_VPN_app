import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:vless_vpn_app/core/olcrtc/wb_token.dart';

/// The participant identity WB/LiveKit assigns to the logged-in account for a
/// room, plus the data-publish grant decoded from the LiveKit room token.
class WbParticipant {
  const WbParticipant({
    required this.participantId,
    required this.canPublishData,
  });

  /// LiveKit participant identity (`sub`) — this is what the bot whitelists via
  /// `/olcrtc_participant_id <id>` so the srv grants canPublishData for it.
  final String participantId;

  /// Whether the current room token already grants data publishing. datachannel
  /// only works once this is true (after the bot whitelists [participantId]).
  final bool canPublishData;
}

/// Fetches the WB room (LiveKit) token via `connection-details` and extracts the
/// participant identity. Mirrors the olcRTC engine's own request so the id we
/// show matches the one the engine joins with.
class WbRoomTokenService {
  WbRoomTokenService({Dio? dio}) : _dio = dio ?? Dio();

  static const _apiBase = 'https://stream.wb.ru';
  final Dio _dio;

  Future<WbParticipant> fetchParticipant({
    required String accountToken,
    required String roomId,
    String displayName = 'olcbox',
  }) async {
    // The token is stored JSON-wrapped; the Bearer must be the bare JWT.
    final token = WbToken.tryDecode(accountToken)?.raw ?? accountToken.trim();
    final headers = {
      'Authorization': 'Bearer $token',
      'User-Agent': 'Mozilla/5.0 (Linux x86_64)',
    };

    // connection-details requires the account to have joined the room first —
    // the engine does joinRoom → getToken, so we mirror that order.
    await _dio.post<dynamic>(
      '$_apiBase/api-room/api/v1/room/$roomId/join',
      data: '{}',
      options: Options(
        headers: {...headers, 'Content-Type': 'application/json'},
      ),
    );

    final resp = await _dio.get<Map<String, dynamic>>(
      '$_apiBase/api-room-manager/v2/room/$roomId/connection-details',
      queryParameters: {
        'deviceType': 'PARTICIPANT_DEVICE_TYPE_WEB_DESKTOP',
        'displayName': displayName,
      },
      options: Options(headers: headers),
    );

    final roomToken = resp.data?['roomToken'] as String?;
    if (roomToken == null || roomToken.isEmpty) {
      throw const WbRoomTokenException('connection-details returned no roomToken');
    }

    final payload = _decodeJwtPayload(roomToken);
    if (payload == null) {
      throw const WbRoomTokenException('room token is not a decodable JWT');
    }

    final identity = _readIdentity(payload);
    if (identity == null || identity.isEmpty) {
      throw const WbRoomTokenException('room token carries no participant identity');
    }

    return WbParticipant(
      participantId: identity,
      canPublishData: _readCanPublishData(payload),
    );
  }

  /// LiveKit puts the participant identity in `sub`; some issuers also mirror it
  /// under a `video.identity` grant.
  static String? _readIdentity(Map<String, dynamic> payload) {
    final sub = payload['sub'];
    if (sub is String && sub.isNotEmpty) return sub;
    final video = payload['video'];
    if (video is Map && video['identity'] is String) {
      return video['identity'] as String;
    }
    final id = payload['identity'];
    return id is String ? id : null;
  }

  static bool _readCanPublishData(Map<String, dynamic> payload) {
    final video = payload['video'];
    if (video is Map && video['canPublishData'] is bool) {
      return video['canPublishData'] as bool;
    }
    return false;
  }

  static Map<String, dynamic>? _decodeJwtPayload(String token) {
    final parts = token.split('.');
    if (parts.length < 2) return null;
    try {
      final decoded =
          utf8.decode(base64Url.decode(base64Url.normalize(parts[1])));
      final json = jsonDecode(decoded);
      return json is Map<String, dynamic> ? json : null;
    } catch (_) {
      return null;
    }
  }
}

class WbRoomTokenException implements Exception {
  const WbRoomTokenException(this.message);
  final String message;
  @override
  String toString() => 'WbRoomTokenException: $message';
}
