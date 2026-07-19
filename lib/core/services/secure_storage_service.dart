import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Platform-backed secret storage: Android Keystore, iOS/macOS Keychain,
/// Windows DPAPI. Holds the account backend's `device_secret`, which the
/// server issues exactly once.
class SecureStorageService {
  static const _deviceSecretKey = 'account_device_secret';
  static const _deviceUuidKey = 'account_device_uuid';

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

  /// Wipes device credentials — used on logout / revoke or a hard 401 reset.
  Future<void> clear() async {
    await _storage.delete(key: _deviceSecretKey);
    await _storage.delete(key: _deviceUuidKey);
  }
}
