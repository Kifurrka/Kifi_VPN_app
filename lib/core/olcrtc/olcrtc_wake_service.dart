import 'dart:io';

import 'package:dio/dio.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/errors/exceptions.dart';
import 'package:vless_vpn_app/core/services/secure_storage_service.dart';

/// Result of waking the olcRTC server into a room.
class OlcrtcWakeResult {
  const OlcrtcWakeResult({
    required this.uri,
    required this.roomId,
    required this.transport,
    required this.idleTimeoutSec,
  });

  /// Ready `olcrtc://…` config the engine connects with.
  final String uri;
  final String roomId;
  final String transport;

  /// Seconds of zero traffic after which the server leaves the room.
  final int idleTimeoutSec;
}

/// Thrown when the account has no active olcRTC subscription (`/wake` 403).
class OlcrtcNoSubscriptionException implements Exception {
  const OlcrtcNoSubscriptionException();
  @override
  String toString() => 'OlcrtcNoSubscriptionException';
}

/// Thrown when the server did not recognise the room (`/wake` 400), e.g. a
/// reused room that has since expired — the caller should create a fresh one.
class OlcrtcRoomInvalidException implements Exception {
  const OlcrtcRoomInvalidException();
  @override
  String toString() => 'OlcrtcRoomInvalidException';
}

/// Thrown when the wake API itself could not be reached (connection refused /
/// timeout), e.g. an LTE carrier whose whitelist blocks the account host while
/// WB/SFU stays reachable. The caller can fall back to a cached uri.
class OlcrtcWakeUnreachableException implements Exception {
  const OlcrtcWakeUnreachableException();
  @override
  String toString() => 'OlcrtcWakeUnreachableException';
}

/// Wakes the olcRTC server into a WB room and gets a fresh connect URI.
///
///   POST {accountApi}/olcrtc/wake   (Bearer device_secret)
///   { "room": "<id|url>", "transport": "vp8channel" }
///   → { room_id, transport, carrier, uri, idle_timeout_sec }
class OlcrtcWakeService {
  OlcrtcWakeService({Dio? dio, SecureStorageService? storage})
      : _dio = dio ??
            Dio(BaseOptions(
              baseUrl: AppConstants.accountApiBaseUrl,
              // Short connect timeout: on LTE the account host may be
              // whitelist-blocked and the SYN just gets dropped, so detect
              // "unreachable" fast and fail over to the cached uri instead of
              // hanging ~20s. Receive stays generous — a reachable server still
              // needs a few seconds to actually join the room.
              connectTimeout: AppConstants.olcrtcWakeConnectTimeout,
              receiveTimeout: AppConstants.accountApiTimeout,
              sendTimeout: AppConstants.olcrtcWakeConnectTimeout,
              validateStatus: (code) => code != null && code < 600,
            )),
        _storage = storage ?? SecureStorageService();

  final Dio _dio;
  final SecureStorageService _storage;

  Future<OlcrtcWakeResult> wake({
    required String room,
    String transport = 'vp8channel',
  }) async {
    final secret = await _storage.readDeviceSecret();
    if (secret == null || secret.isEmpty) {
      throw const DeviceUnauthorizedException();
    }

    final Response<Map<String, dynamic>> resp;
    try {
      resp = await _dio.post<Map<String, dynamic>>(
        '/olcrtc/wake',
        data: {'room': room, 'transport': transport},
        options: Options(headers: {'Authorization': 'Bearer $secret'}),
      );
    } on DioException catch (e) {
      // Connection/timeout errors mean the wake host itself is unreachable
      // (blocked route, DNS, carrier whitelist) — a distinct, recoverable case
      // from an error the server actually answered with.
      switch (e.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
        case DioExceptionType.connectionError:
          throw const OlcrtcWakeUnreachableException();
        case DioExceptionType.unknown:
          if (e.error is SocketException) {
            throw const OlcrtcWakeUnreachableException();
          }
          rethrow;
        default:
          rethrow;
      }
    }

    final code = resp.statusCode ?? 0;
    switch (code) {
      case 200:
        break;
      case 403:
        throw const OlcrtcNoSubscriptionException();
      case 409:
        throw const DeviceNotLinkedException();
      case 400:
        throw const OlcrtcRoomInvalidException();
      default:
        throw VpnException('olcRTC wake failed (HTTP $code)');
    }

    final data = resp.data ?? const {};
    final uri = (data['uri'] as String?) ?? '';
    if (uri.isEmpty) {
      throw const VpnException('olcRTC wake returned no uri');
    }
    return OlcrtcWakeResult(
      uri: uri,
      roomId: (data['room_id'] as String?) ?? room,
      transport: (data['transport'] as String?) ?? transport,
      idleTimeoutSec: (data['idle_timeout_sec'] as num?)?.toInt() ?? 300,
    );
  }
}
