import 'package:vless_vpn_app/core/services/secure_storage_service.dart';
import 'package:vless_vpn_app/data/datasources/account_remote_datasource.dart';
import 'package:vless_vpn_app/domain/entities/account.dart';
import 'package:vless_vpn_app/domain/entities/device_link.dart';
import 'package:vless_vpn_app/domain/repositories/account_repository.dart';

class AccountRepositoryImpl implements AccountRepository {
  final AccountRemoteDatasource _remote;
  final SecureStorageService _secureStorage;

  AccountRepositoryImpl(this._remote, this._secureStorage);

  @override
  Future<bool> isDeviceInitialized() => _secureStorage.hasDeviceSecret();

  @override
  Future<DeviceInit> ensureDeviceInitialized() async {
    final secret = await _secureStorage.readDeviceSecret();
    final uuid = await _secureStorage.readDeviceUuid();
    if (secret != null && secret.isNotEmpty && uuid != null) {
      return DeviceInit(deviceUuid: uuid, deviceSecret: secret);
    }
    return _remote.initDevice();
  }

  @override
  Future<DeviceLinkStart> startLink() async {
    await ensureDeviceInitialized();
    return _remote.startLink();
  }

  @override
  Future<DeviceBootstrap> bootstrap() => _remote.bootstrap();

  @override
  Future<DeviceStatus> getStatus() => _remote.getStatus();

  @override
  Future<Account> getAccount() => _remote.getAccount();

  @override
  Future<void> revoke() => _remote.revoke();
}
