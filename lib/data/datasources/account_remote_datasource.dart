import 'dart:io';

import 'package:dio/dio.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/errors/exceptions.dart';
import 'package:vless_vpn_app/core/services/secure_storage_service.dart';
import 'package:vless_vpn_app/domain/entities/account.dart';
import 'package:vless_vpn_app/domain/entities/device_link.dart';

/// Talks to the account backend (`tgapp.k1f1.xyz/api`).
///
/// Every call except [initDevice] authenticates with
/// `Authorization: Bearer <device_secret>`. A 401 anywhere means the stored
/// secret is unusable: the datasource wipes it and surfaces
/// [DeviceUnauthorizedException] so the caller can re-init.
class AccountRemoteDatasource {
  final Dio _dio;
  final SecureStorageService _secureStorage;

  AccountRemoteDatasource({
    Dio? dio,
    required SecureStorageService secureStorage,
  })  : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: AppConstants.accountApiBaseUrl,
                connectTimeout: AppConstants.accountApiTimeout,
                receiveTimeout: AppConstants.accountApiTimeout,
                sendTimeout: AppConstants.accountApiTimeout,
                // Handle non-2xx ourselves instead of throwing generically.
                validateStatus: (code) => code != null && code < 500,
              ),
            ),
        _secureStorage = secureStorage;

  static String get _platform {
    if (Platform.isAndroid) return 'android';
    if (Platform.isIOS) return 'ios';
    if (Platform.isWindows) return 'windows';
    if (Platform.isMacOS) return 'macos';
    if (Platform.isLinux) return 'linux';
    return 'unknown';
  }

  Future<Options> _authOptions() async {
    final secret = await _secureStorage.readDeviceSecret();
    if (secret == null || secret.isEmpty) {
      throw const DeviceUnauthorizedException();
    }
    return Options(headers: {'Authorization': 'Bearer $secret'});
  }

  /// Registers this device and persists the one-time secret. If the server
  /// reports the uuid is already taken (409) we keep any secret we already
  /// hold rather than losing access.
  Future<DeviceInit> initDevice() async {
    late final Response response;
    try {
      response = await _dio.post<Map<String, dynamic>>(
        '/device/init',
        data: {'platform': _platform},
      );
    } on DioException catch (e) {
      throw AccountApiException(_dioMessage(e));
    }

    final code = response.statusCode ?? 0;
    if (code == 409) {
      // uuid already registered — reuse the secret we stored before.
      final secret = await _secureStorage.readDeviceSecret();
      final uuid = await _secureStorage.readDeviceUuid();
      if (secret != null && secret.isNotEmpty && uuid != null) {
        return DeviceInit(deviceUuid: uuid, deviceSecret: secret);
      }
      throw const AccountApiException('Device already registered',
          statusCode: 409);
    }
    if (code < 200 || code >= 300) {
      throw AccountApiException(
        _httpError('/device/init', code, response.data),
        statusCode: code,
      );
    }

    final json = _asMap(response.data);
    final init = DeviceInit(
      deviceUuid: json['device_uuid'] as String,
      deviceSecret: json['device_secret'] as String,
    );
    // The secret is shown exactly once — persist immediately.
    await _secureStorage.writeDeviceSecret(init.deviceSecret);
    await _secureStorage.writeDeviceUuid(init.deviceUuid);
    return init;
  }

  Future<DeviceLinkStart> startLink() async {
    final json = await _authedGet('/device/link/start', post: true);
    return DeviceLinkStart(
      linkCode: json['link_code'] as String,
      deeplink: json['deeplink'] as String,
      webFallback: json['web_fallback'] as String,
      expiresAt: _parseDate(json['expires_at']),
    );
  }

  /// Requests a temporary bootstrap subscription. 429 = re-issue limit
  /// exhausted; 502 = upstream panel unavailable (retryable).
  Future<DeviceBootstrap> bootstrap() async {
    final options = await _authOptions();
    // Accept 5xx as a response so 502 (panel down) is handled explicitly
    // rather than surfacing as a generic DioException.
    options.validateStatus = (code) => code != null && code < 600;
    late final Response response;
    try {
      response = await _dio.post<dynamic>('/device/bootstrap', options: options);
    } on DioException catch (e) {
      final sc = e.response?.statusCode;
      if (sc == 502) throw const BootstrapUnavailableException();
      throw AccountApiException(_dioMessage(e));
    }

    final code = response.statusCode ?? 0;
    if (code == 401) {
      await _secureStorage.clear();
      throw const DeviceUnauthorizedException();
    }
    if (code == 429) throw const BootstrapLimitException();
    if (code == 502) throw const BootstrapUnavailableException();
    if (code < 200 || code >= 300) {
      throw AccountApiException(
        _httpError('/device/bootstrap', code, response.data),
        statusCode: code,
      );
    }

    final json = _asMap(response.data);
    final content = json['subscription_content_base64'] as String?;
    if (content == null || content.isEmpty) {
      throw const AccountApiException('bootstrap returned empty content');
    }
    return DeviceBootstrap(
      subscriptionContentBase64: content,
      expiresAt: _parseDate(json['expires_at']),
      dataLimitBytes: _asInt(json['data_limit_bytes']),
      note: json['note'] as String?,
    );
  }

  Future<DeviceStatus> getStatus() async {
    final json = await _authedGet('/device/status');
    return DeviceStatus(
      deviceUuid: json['device_uuid'] as String? ?? '',
      linked: json['linked'] as bool? ?? false,
      accountId: json['account_id']?.toString(),
      telegram: _parseTelegram(json['telegram']),
    );
  }

  /// Fetches the account. A 409 here means the device is neither linked nor
  /// carrying purchases → [DeviceNotLinkedException].
  Future<Account> getAccount() async {
    final json = await _authedGet('/device/account', allow409: true);
    final subs = (json['subscriptions'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((m) => _parseSubscription(m.cast<String, dynamic>()))
        .toList();
    return Account(
      accountId: json['account_id']?.toString() ?? '',
      isAnonymous: json['is_anonymous'] as bool? ?? false,
      telegram: _parseTelegram(json['telegram']),
      subscriptions: subs,
    );
  }

  Future<void> revoke() async {
    final options = await _authOptions();
    try {
      final response = await _dio.delete('/device/revoke', options: options);
      final code = response.statusCode ?? 0;
      if (code == 401) {
        await _secureStorage.clear();
        throw const DeviceUnauthorizedException();
      }
    } on DioException catch (e) {
      throw AccountApiException(_dioMessage(e));
    } finally {
      await _secureStorage.clear();
    }
  }

  // ── Internals ──────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> _authedGet(
    String path, {
    bool post = false,
    bool allow409 = false,
  }) async {
    final options = await _authOptions();
    late final Response response;
    try {
      response = post
          ? await _dio.post<dynamic>(path, options: options)
          : await _dio.get<dynamic>(path, options: options);
    } on DioException catch (e) {
      throw AccountApiException(_dioMessage(e));
    }

    final code = response.statusCode ?? 0;
    if (code == 401) {
      await _secureStorage.clear();
      throw const DeviceUnauthorizedException();
    }
    if (code == 409 && allow409) {
      throw const DeviceNotLinkedException();
    }
    if (code < 200 || code >= 300) {
      throw AccountApiException(
        _httpError(path, code, response.data),
        statusCode: code,
      );
    }
    return _asMap(response.data);
  }

  /// Builds a diagnostic message including the endpoint, status and a short
  /// snippet of the server's response body.
  String _httpError(String path, int code, dynamic data) {
    final snippet = _bodySnippet(data);
    final base = 'HTTP $code · $path';
    return snippet.isEmpty ? base : '$base · $snippet';
  }

  String _bodySnippet(dynamic data) {
    if (data == null) return '';
    var text = data is String ? data : data.toString();
    text = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (text.length > 160) text = '${text.substring(0, 160)}…';
    return text;
  }

  Map<String, dynamic> _asMap(dynamic data) {
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return data.cast<String, dynamic>();
    throw AccountApiException(
      'Неожиданный ответ сервера: ${_bodySnippet(data)}',
    );
  }

  TelegramInfo? _parseTelegram(dynamic raw) {
    if (raw is! Map) return null;
    final map = raw.cast<String, dynamic>();
    final id = map['id'];
    if (id == null) return null;
    return TelegramInfo(
      id: id is int ? id : int.tryParse(id.toString()) ?? 0,
      username: map['username'] as String?,
      fullName: map['full_name'] as String?,
    );
  }

  AccountSubscription _parseSubscription(Map<String, dynamic> m) {
    return AccountSubscription(
      id: m['id']?.toString() ?? '',
      serviceName: m['service_name'] as String? ?? '',
      status: AccountSubscriptionStatus.fromApi(m['status'] as String?),
      expiresAt: _parseDate(m['expires_at']),
      dataLimitBytes: _asInt(m['data_limit_bytes']),
      usedTrafficBytes: _asInt(m['used_traffic_bytes']) ?? 0,
      remainingBytes: _asInt(m['remaining_bytes']),
      importUrl: m['import_url'] as String?,
      subscriptionContentBase64: m['subscription_content_base64'] as String?,
      tariffName: m['tariff_name'] as String?,
      durationDays: _asInt(m['duration_days']),
      createdAt: _parseDate(m['created_at']),
    );
  }

  int? _asInt(dynamic v) {
    if (v == null) return null;
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v.toString());
  }

  DateTime? _parseDate(dynamic v) {
    if (v == null) return null;
    return DateTime.tryParse(v.toString())?.toLocal();
  }

  String _dioMessage(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return 'Превышено время ожидания сервера';
      case DioExceptionType.connectionError:
        return 'Нет соединения с сервером';
      default:
        return e.message ?? 'Ошибка сети';
    }
  }
}
