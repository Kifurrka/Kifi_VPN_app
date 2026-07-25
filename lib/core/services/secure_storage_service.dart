import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';

/// Platform-backed secret storage: Android Keystore, iOS/macOS Keychain,
/// Windows DPAPI. Holds the account backend's `device_secret`, which the
/// server issues exactly once.
class SecureStorageService {
  static const _deviceSecretKey = 'account_device_secret';
  static const _deviceUuidKey = 'account_device_uuid';
  // olcRTC WB account token (PII). On-device only, never logged or uploaded.
  static const _wbTokenKey = 'olcrtc_wb_token';
  // Last WB room used for olcRTC wake, so reconnects reuse it instead of
  // creating (and dragging the server into) a fresh room each time.
  static const _olcrtcRoomKey = 'olcrtc_last_room';
  // Last olcrtc:// uri returned by a successful wake. Lets a reconnect skip the
  // wake API entirely (e.g. LTE whitelists block it) and connect vp8 straight
  // to the room the server is still sitting in.
  static const _olcrtcUriKey = 'olcrtc_last_uri';

  // Anonymous Yandex-form account channel: the server's RSA public key and
  // Yandex.Disk public folder link change only when the operator rotates
  // them manually, so they are cached forever on first fetch.
  static const _yandexPublicKeyPemKey = 'yandex_channel_public_key_pem';
  static const _yandexDiskFolderKey = 'yandex_channel_disk_public_folder';
  // Client-generated device identity for the Yandex channel (distinct from
  // the Telegram-backend device_uuid, which the server issues instead).
  static const _yandexDeviceUuidKey = 'yandex_channel_device_uuid';
  // Permanent 8-digit key returned by a successful yandex_auth — lets the
  // user link other devices via command=activate without repeating OAuth.
  static const _yandexAccountKeyKey = 'yandex_channel_account_key';
  static const _yandexCachedResultKey = 'yandex_channel_cached_result';
  // "Did this device ever actually receive account data via the Yandex
  // channel" (OAuth or code — the server treats them as the same account,
  // so a single flag is enough; tracking them separately just meant two
  // things that could each independently go stale) — the account screen's
  // "Яндекс"/"Код" indicators.
  static const _yandexConfirmedKey = 'yandex_channel_confirmed';
  // Same idea for the separate Telegram/tgapp backend.
  static const _telegramConfirmedKey = 'account_telegram_confirmed';
  // OAuth code received via the kifivpn://oauth-callback deep link, held
  // here until consumed. The app can be backgrounded (and its process
  // killed by Android) while the system browser handles the Yandex login,
  // so the in-memory stream a live screen listens to isn't reliable by
  // itself — this survives that and lets the account screen resume the
  // exchange next time it opens, even after a cold start.
  static const _yandexPendingOAuthCodeKey = 'yandex_channel_pending_oauth_code';
  static const _yandexLastProcessedOAuthCodeKey =
      'yandex_channel_last_processed_oauth_code';
  // The device uuid that was current when the cached result / confirmed
  // flag / account key were last written. Checked against the *current*
  // uuid on every read — see readYandexConfirmed doc for why this exists.
  static const _yandexCacheSessionUuidKey = 'yandex_channel_cache_session_uuid';

  final FlutterSecureStorage _storage;

  SecureStorageService({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
              // The macOS app is ad-hoc signed (no Team ID) for AltStore-style
              // distribution, so the entitlement-gated data-protection Keychain
              // fails with errSecMissingEntitlement (-34018).  Fall back to the
              // legacy file-based login Keychain, which a non-sandboxed app can
              // use without keychain-access-groups entitlements.
              mOptions: MacOsOptions(useDataProtectionKeyChain: false),
            );

  Future<String?> readDeviceSecret() => _storage.read(key: _deviceSecretKey);

  Future<void> writeDeviceSecret(String secret) =>
      _storage.write(key: _deviceSecretKey, value: secret);

  Future<String?> readDeviceUuid() => _storage.read(key: _deviceUuidKey);

  Future<void> writeDeviceUuid(String uuid) =>
      _storage.write(key: _deviceUuidKey, value: uuid);

  Future<bool> hasDeviceSecret() async {
    final secret = await readDeviceSecret();
    return secret != null && secret.isNotEmpty;
  }

  Future<String?> readWbToken() => _storage.read(key: _wbTokenKey);

  Future<void> writeWbToken(String token) =>
      _storage.write(key: _wbTokenKey, value: token);

  Future<void> clearWbToken() => _storage.delete(key: _wbTokenKey);

  Future<String?> readOlcrtcRoom() => _storage.read(key: _olcrtcRoomKey);

  Future<void> writeOlcrtcRoom(String room) =>
      _storage.write(key: _olcrtcRoomKey, value: room);

  Future<void> clearOlcrtcRoom() => _storage.delete(key: _olcrtcRoomKey);

  Future<String?> readOlcrtcUri() => _storage.read(key: _olcrtcUriKey);

  Future<void> writeOlcrtcUri(String uri) =>
      _storage.write(key: _olcrtcUriKey, value: uri);

  Future<void> clearOlcrtcUri() => _storage.delete(key: _olcrtcUriKey);

  Future<String?> readYandexPublicKeyPem() =>
      _storage.read(key: _yandexPublicKeyPemKey);

  Future<void> writeYandexPublicKeyPem(String pem) =>
      _storage.write(key: _yandexPublicKeyPemKey, value: pem);

  Future<String?> readYandexDiskPublicFolder() =>
      _storage.read(key: _yandexDiskFolderKey);

  Future<void> writeYandexDiskPublicFolder(String folder) =>
      _storage.write(key: _yandexDiskFolderKey, value: folder);

  // Deliberately Hive, not FlutterSecureStorage: this value isn't sensitive
  // (it's sent in plaintext with every request) and the server reported
  // devices sending a *different* uuid across separate logins. Android's
  // encrypted-shared-prefs backing can silently fail to decrypt a
  // previously-written value after Keystore key invalidation (OS updates,
  // backup/restore, some OEM quirks) — `read()` then returns null as if
  // nothing was ever stored, and the old code minted a brand-new uuid right
  // there. Hive's plain key-value store has no such decrypt-or-lose-it
  // failure mode, so once written it stays written.
  Box get _settingsBox => Hive.box<dynamic>(AppConstants.settingsBoxName);

  String? readYandexDeviceUuid() =>
      _settingsBox.get(_yandexDeviceUuidKey) as String?;

  Future<void> writeYandexDeviceUuid(String uuid) =>
      _settingsBox.put(_yandexDeviceUuidKey, uuid);

  /// True only if a cached Yandex-channel value (result/confirmed
  /// flag/account key) was stamped under the *current* device uuid. A
  /// value stamped under a since-replaced uuid (or never stamped at all,
  /// i.e. written before this check existed) is stale — the server never
  /// actually saw a login for the uuid this device sends now, even though
  /// local storage still says "confirmed". Self-heals by wiping the stale
  /// entries as soon as it notices the mismatch, so this only pays the
  /// cost once.
  bool _yandexCacheMatchesCurrentUuid() {
    final currentUuid = readYandexDeviceUuid();
    final sessionUuid = _settingsBox.get(_yandexCacheSessionUuidKey) as String?;
    if (currentUuid == null || sessionUuid == null || currentUuid != sessionUuid) {
      unawaited(clearYandexSessionCache());
      return false;
    }
    return true;
  }

  Future<void> _stampYandexCacheSessionUuid() async {
    final currentUuid = readYandexDeviceUuid();
    if (currentUuid != null) {
      await _settingsBox.put(_yandexCacheSessionUuidKey, currentUuid);
    }
  }

  Future<String?> readYandexAccountKey() async {
    if (!_yandexCacheMatchesCurrentUuid()) return null;
    return _storage.read(key: _yandexAccountKeyKey);
  }

  Future<void> writeYandexAccountKey(String key) async {
    await _stampYandexCacheSessionUuid();
    await _storage.write(key: _yandexAccountKeyKey, value: key);
  }

  /// Whether this device has ever actually received account data through
  /// the Yandex channel (OAuth or code — same account either way). Purely
  /// a "remember it happened" fact for the indicator; re-verifying live on
  /// every open isn't viable since that channel's round trip can take
  /// minutes. The account screen also treats its *live* cubit state as
  /// confirmation, so the indicator lights up immediately within a
  /// session — this flag is the fallback for a cold reopen.
  Future<bool> readYandexConfirmed() async {
    if (!_yandexCacheMatchesCurrentUuid()) return false;
    return (await _storage.read(key: _yandexConfirmedKey)) == 'true';
  }

  Future<void> writeYandexConfirmed(bool confirmed) async {
    if (confirmed) await _stampYandexCacheSessionUuid();
    await _storage.write(key: _yandexConfirmedKey, value: confirmed.toString());
  }

  /// Whether this device has actually reached `AccountLoaded` via Telegram
  /// (not just registered a device secret, which happens automatically on
  /// every account-screen open regardless of whether linking finished).
  Future<bool> readTelegramConfirmed() async =>
      (await _storage.read(key: _telegramConfirmedKey)) == 'true';

  Future<void> writeTelegramConfirmed(bool confirmed) =>
      _storage.write(key: _telegramConfirmedKey, value: confirmed.toString());

  Future<String?> readYandexPendingOAuthCode() =>
      _storage.read(key: _yandexPendingOAuthCodeKey);

  Future<void> writeYandexPendingOAuthCode(String code) =>
      _storage.write(key: _yandexPendingOAuthCodeKey, value: code);

  Future<void> clearYandexPendingOAuthCode() =>
      _storage.delete(key: _yandexPendingOAuthCodeKey);

  /// The last OAuth code actually acted upon — lets the deep-link handler
  /// tell a genuinely new login apart from Android redelivering the same
  /// launch intent (see the doc on the call site in main.dart).
  Future<String?> readYandexLastProcessedOAuthCode() =>
      _storage.read(key: _yandexLastProcessedOAuthCodeKey);

  Future<void> writeYandexLastProcessedOAuthCode(String code) =>
      _storage.write(key: _yandexLastProcessedOAuthCodeKey, value: code);

  /// Last successful Yandex-channel result (JSON-encoded), so the account
  /// screen can show it instantly on open instead of re-running the slow
  /// channel round trip. See [readYandexConfirmed] for why this isn't a live
  /// check.
  Future<String?> readYandexCachedResult() async {
    if (!_yandexCacheMatchesCurrentUuid()) return null;
    return _storage.read(key: _yandexCachedResultKey);
  }

  Future<void> writeYandexCachedResult(String json) async {
    await _stampYandexCacheSessionUuid();
    await _storage.write(key: _yandexCachedResultKey, value: json);
  }

  /// Wipes everything that implies "this device is logged in to the Yandex
  /// channel" — called when the device uuid itself is (re)generated, since
  /// any of this from before refers to a device identity that no longer
  /// matches what's about to be sent to the server.
  Future<void> clearYandexSessionCache() async {
    await _storage.delete(key: _yandexCachedResultKey);
    await _storage.delete(key: _yandexConfirmedKey);
    await _storage.delete(key: _yandexAccountKeyKey);
    await _settingsBox.delete(_yandexCacheSessionUuidKey);
  }

  /// Wipes device credentials — used on logout / revoke or a hard 401 reset.
  Future<void> clear() async {
    await _storage.delete(key: _deviceSecretKey);
    await _storage.delete(key: _deviceUuidKey);
    await _storage.delete(key: _wbTokenKey);
    await _storage.delete(key: _olcrtcRoomKey);
    await _storage.delete(key: _olcrtcUriKey);
  }
}
