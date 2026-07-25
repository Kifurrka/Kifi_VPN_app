import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:uuid/uuid.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/crypto/yandex_channel_crypto.dart';
import 'package:vless_vpn_app/core/errors/exceptions.dart';
import 'package:vless_vpn_app/core/services/secure_storage_service.dart';
import 'package:vless_vpn_app/domain/entities/yandex_channel.dart';

/// A prepared, not-yet-submitted request against the anonymous Yandex-form
/// channel. [formUrl] is the URL the client must load (and submit) — either
/// silently via a headless WebView or by handing it to the system browser.
class YandexChannelRequest {
  final String formUrl;
  final String fileId;
  final Uint8List aesKey;

  const YandexChannelRequest({
    required this.formUrl,
    required this.fileId,
    required this.aesKey,
  });
}

/// Talks to the anonymous Yandex-form account channel (`yandex.k1f1.xyz`).
///
/// Every request: generate a one-time AES-256 key, RSA-OAEP-encrypt it with
/// the server's public key, submit the encrypted key + params through the
/// public Yandex Form, then poll a public Yandex.Disk folder for the
/// encrypted response blob and AES-GCM-decrypt it locally.
class YandexChannelDatasource {
  final Dio _dio;
  final SecureStorageService _secureStorage;
  final Uuid _uuid;

  YandexChannelDatasource({
    Dio? dio,
    required SecureStorageService secureStorage,
    Uuid? uuid,
  })  : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: AppConstants.yandexChannelHttpTimeout,
              receiveTimeout: AppConstants.yandexChannelHttpTimeout,
              sendTimeout: AppConstants.yandexChannelHttpTimeout,
            )),
        _secureStorage = secureStorage,
        _uuid = uuid ?? const Uuid();

  /// Builds a fully-prepared `init` / `activate` / `yandex_auth` / `awake` /
  /// `promo` request: fetches (and forever-caches) the server's public key,
  /// mints a session AES key, and returns the prefilled form URL to submit.
  Future<YandexChannelRequest> prepareRequest({
    String command = 'init',
    String? activationKey,
    String? yandexAuthCode,
    String? promoCode,
    String? olcrtcRoom,
    String? olcrtcTransport,
  }) async {
    final publicKeyPem = await _ensurePublicKeyPem();
    final deviceUuid = await _ensureDeviceUuid();

    final fileId = _uuid.v4();
    final aesKey = YandexChannelCrypto.generateAesKey();
    final encryptedSecretKey =
        YandexChannelCrypto.encryptAesKey(aesKey, publicKeyPem);

    final params = <String, String>{
      AppConstants.yandexChannelFieldFileId: fileId,
      AppConstants.yandexChannelFieldEncryptedSecretKey: encryptedSecretKey,
      AppConstants.yandexChannelFieldDeviceUuid: deviceUuid,
      AppConstants.yandexChannelFieldCommand: command,
      if (activationKey != null && activationKey.isNotEmpty)
        AppConstants.yandexChannelFieldActivationKey: activationKey,
      if (yandexAuthCode != null && yandexAuthCode.isNotEmpty)
        AppConstants.yandexChannelFieldYandexAuthCode: yandexAuthCode,
      if (promoCode != null && promoCode.isNotEmpty)
        AppConstants.yandexChannelFieldPromoCode: promoCode,
      if (olcrtcRoom != null && olcrtcRoom.isNotEmpty)
        AppConstants.yandexChannelFieldOlcrtcRoom: olcrtcRoom,
      if (olcrtcTransport != null && olcrtcTransport.isNotEmpty)
        AppConstants.yandexChannelFieldOlcrtcTransport: olcrtcTransport,
    };

    final uri = Uri.parse(AppConstants.yandexChannelFormUrl)
        .replace(queryParameters: params);

    return YandexChannelRequest(
      formUrl: uri.toString(),
      fileId: fileId,
      aesKey: aesKey,
    );
  }

  /// Polls the public Yandex.Disk folder for `<fileId>.enc`, decrypts it and
  /// parses the resulting JSON. Retries for
  /// [AppConstants.yandexChannelDiskPollTimeout] before giving up.
  Future<YandexChannelResult> fetchResult(
    String fileId,
    Uint8List aesKey,
  ) async {
    final diskFolder = await _secureStorage.readYandexDiskPublicFolder();
    if (diskFolder == null || diskFolder.isEmpty) {
      throw const YandexChannelException('Yandex.Disk folder not cached');
    }

    final deadline =
        DateTime.now().add(AppConstants.yandexChannelDiskPollTimeout);
    Object? lastError;
    // A blob that downloads but won't decrypt/parse is a *different* failure
    // mode than "not uploaded yet" (404): retrying it for the full 5-minute
    // window just burns time on a file that will never work, since the
    // aesKey/fileId pairing is fixed for this request. It's usually a file
    // caught mid-upload on Yandex's end, so a handful of re-downloads is
    // worth it, but not the whole timeout.
    var decodeFailures = 0;
    const maxDecodeFailures = 5;
    while (DateTime.now().isBefore(deadline)) {
      Uint8List? blob;
      try {
        blob = await _downloadBlob(diskFolder, '/$fileId.enc');
      } catch (e) {
        lastError = e;
      }
      if (blob != null) {
        try {
          final json = YandexChannelCrypto.decryptResponse(blob, aesKey);
          return _parseResult(jsonDecode(json) as Map<String, dynamic>);
        } catch (e) {
          lastError = e;
          decodeFailures++;
          if (decodeFailures >= maxDecodeFailures) {
            throw YandexChannelException(
              'Не удалось разобрать ответ сервера: $e',
            );
          }
        }
      }
      await Future.delayed(AppConstants.yandexChannelDiskPollInterval);
    }
    if (lastError != null) {
      throw YandexChannelException('Yandex channel: $lastError');
    }
    throw const YandexDiskTimeoutException();
  }

  /// Returns the decrypted response bytes, or null if the file isn't on the
  /// Disk yet (404 — keep polling).
  Future<Uint8List?> _downloadBlob(String diskFolder, String path) async {
    final metaResponse = await _dio.get<Map<String, dynamic>>(
      'https://cloud-api.yandex.net/v1/disk/public/resources/download',
      queryParameters: {'public_key': diskFolder, 'path': path},
      options: Options(validateStatus: (c) => c != null && c < 500),
    );
    if (metaResponse.statusCode == 404) return null;
    if (metaResponse.statusCode != 200) {
      throw YandexChannelException(
        'Yandex.Disk meta HTTP ${metaResponse.statusCode}',
      );
    }
    final href = metaResponse.data?['href'] as String?;
    if (href == null || href.isEmpty) return null;

    final fileResponse = await _dio.get<List<int>>(
      href,
      options: Options(
        responseType: ResponseType.bytes,
        validateStatus: (c) => c != null && c < 500,
      ),
    );
    if (fileResponse.statusCode != 200 || fileResponse.data == null) {
      return null;
    }
    return Uint8List.fromList(fileResponse.data!);
  }

  /// Returns the cached key, falling back instantly to the bundled default
  /// (see [AppConstants.yandexChannelDefaultPublicKeyPem]) rather than
  /// blocking on a direct connection to the operator's VPS — that request
  /// alone has been observed to time out on restricted mobile data. A live
  /// refresh is still kicked off in the background to pick up rotations,
  /// but it never blocks (or fails) the current login attempt.
  Future<String> _ensurePublicKeyPem() async {
    final cached = await _secureStorage.readYandexPublicKeyPem();
    if (cached != null && cached.isNotEmpty) {
      unawaited(_refreshPublicKeyInBackground());
      return cached;
    }

    await _secureStorage.writeYandexPublicKeyPem(
      AppConstants.yandexChannelDefaultPublicKeyPem,
    );
    await _secureStorage.writeYandexDiskPublicFolder(
      AppConstants.yandexChannelDefaultDiskFolder,
    );
    unawaited(_refreshPublicKeyInBackground());
    return AppConstants.yandexChannelDefaultPublicKeyPem;
  }

  Future<void> _refreshPublicKeyInBackground() async {
    try {
      final response = await _dio
          .get<Map<String, dynamic>>(
            '${AppConstants.yandexChannelBaseUrl}/public-key',
          )
          .timeout(const Duration(seconds: 5));
      final pem = response.data?['public_key_pem'] as String?;
      final folder = response.data?['yandex_disk_public_folder'] as String?;
      if (pem != null && pem.isNotEmpty && folder != null && folder.isNotEmpty) {
        await _secureStorage.writeYandexPublicKeyPem(pem);
        await _secureStorage.writeYandexDiskPublicFolder(folder);
      }
    } catch (_) {
      // Best-effort only — the bundled/cached key is used regardless.
    }
  }

  // Every command (init/activate/yandex_auth/awake) must send the exact
  // same device_uuid — it's how the server recognizes "this device" across
  // logins. Memoized in-flight so two calls racing before the first write
  // lands (e.g. a resumed pending OAuth firing alongside a manual tap)
  // can't each read "nothing cached" and mint two different uuids.
  Future<String>? _deviceUuidInFlight;

  /// Ensures the device uuid exists, generating and persisting it if this
  /// is truly the first time. Called once eagerly at app startup (see
  /// main.dart) so it's guaranteed to exist — and be stable — before any
  /// login attempt ever runs, rather than being minted lazily on whichever
  /// command happens to go first.
  Future<String> ensureDeviceUuid() => _ensureDeviceUuid();

  Future<String> _ensureDeviceUuid() {
    return _deviceUuidInFlight ??= _loadOrCreateDeviceUuid();
  }

  Future<String> _loadOrCreateDeviceUuid() async {
    final cached = _secureStorage.readYandexDeviceUuid();
    if (cached != null && cached.isNotEmpty) return cached;
    final uuid = _uuid.v4();
    await _secureStorage.writeYandexDeviceUuid(uuid);
    // A cached login result / "confirmed" flag / account key from *before*
    // this uuid existed refers to a device identity the server no longer
    // recognizes as this one — restoring it would show the account screen
    // as logged in (checkbox lit, buttons hidden) for a login that never
    // actually happened under the new uuid. Only reachable in practice
    // right after a uuid regeneration (e.g. the storage-backend migration
    // that prompted this), but cheap to guard against generally.
    await _secureStorage.clearYandexSessionCache();
    return uuid;
  }

  YandexChannelResult _parseResult(Map<String, dynamic> json) {
    final status = YandexChannelStatus.fromApi(json['status'] as String?);
    final subs = (json['subscriptions'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((m) => _parseSubscription(m.cast<String, dynamic>()))
        .toList();

    YandexOlcrtcAwake? olcrtc;
    final olcrtcRaw = json['olcrtc'];
    if (olcrtcRaw is Map) {
      final m = olcrtcRaw.cast<String, dynamic>();
      olcrtc = YandexOlcrtcAwake(
        roomId: m['room_id']?.toString() ?? '',
        channel: m['channel']?.toString() ?? '',
        uri: m['uri']?.toString() ?? '',
      );
    }

    return YandexChannelResult(
      status: status,
      message: json['message'] as String?,
      subscriptions: subs,
      accountKey: json['account_key']?.toString(),
      olcrtc: olcrtc,
    );
  }

  YandexChannelSubscription _parseSubscription(Map<String, dynamic> m) {
    return YandexChannelSubscription(
      productType: (m['product_type'] ?? '').toString(),
      tariffName: (m['tariff_name'] ?? '').toString(),
      expiresAt: DateTime.tryParse((m['expires_at'] ?? '').toString())
          ?.toLocal(),
      importUrl: m['import_url'] as String?,
      subscriptionContentBase64: m['subscription_content_base64'] as String?,
    );
  }
}
