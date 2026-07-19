import 'package:vless_vpn_app/domain/entities/account.dart';
import 'package:vless_vpn_app/domain/entities/device_link.dart';

/// Coordinates device registration, account linking and account data.
abstract class AccountRepository {
  /// True once a device secret is stored locally.
  Future<bool> isDeviceInitialized();

  /// Registers the device if it has no secret yet; a no-op otherwise.
  Future<DeviceInit> ensureDeviceInitialized();

  /// Begins a one-time Telegram link and returns the deep link to open.
  Future<DeviceLinkStart> startLink();

  /// Current link/account status for this device.
  Future<DeviceStatus> getStatus();

  /// Full account with subscriptions. Throws [DeviceNotLinkedException] when
  /// the device is neither linked nor carrying purchases.
  Future<Account> getAccount();

  /// Logs the device out and wipes its stored secret.
  Future<void> revoke();
}
