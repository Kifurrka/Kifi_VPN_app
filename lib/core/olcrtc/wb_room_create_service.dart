import 'package:dio/dio.dart';
import 'package:vless_vpn_app/core/olcrtc/wb_token.dart';

/// Creates a WB stream room with the user's WB account so the olcRTC server can
/// be woken into it. Per the wake-on-demand model the app only needs the room
/// link — it does not have to stay in the call, so this just POSTs the create
/// endpoint and returns the room id.
///
///   POST https://stream.wb.ru/api-room/api/v2/room   (Bearer <account token>)
///   → 200 { "roomId": "<uuid>" }
class WbRoomCreateService {
  WbRoomCreateService({Dio? dio}) : _dio = dio ?? Dio();

  static const _apiBase = 'https://stream.wb.ru';
  final Dio _dio;

  /// Creates a room and returns its id (e.g. `019f8f90-…`). Throws
  /// [WbRoomCreateException] on failure.
  Future<String> createRoom({required String accountToken}) async {
    final token = WbToken.tryDecode(accountToken)?.raw ?? accountToken.trim();

    final resp = await _dio.post<Map<String, dynamic>>(
      '$_apiBase/api-room/api/v2/room',
      // TODO(olcrtc): the WB web client sends a 72-byte JSON body here; replace
      // once its exact shape is confirmed. Empty object works for many WB
      // create-with-defaults endpoints.
      data: const <String, dynamic>{},
      options: Options(
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Origin': _apiBase,
          'Referer': '$_apiBase/',
          'User-Agent':
              'Mozilla/5.0 (Linux; Android) AppleWebKit/537.36 Chrome/150.0 Mobile',
        },
      ),
    );

    final roomId = resp.data?['roomId'] as String?;
    if (roomId == null || roomId.isEmpty) {
      throw const WbRoomCreateException('create room returned no roomId');
    }
    return roomId;
  }
}

class WbRoomCreateException implements Exception {
  const WbRoomCreateException(this.message);
  final String message;
  @override
  String toString() => 'WbRoomCreateException: $message';
}
