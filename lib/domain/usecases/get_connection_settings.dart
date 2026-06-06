import 'package:vless_vpn_app/domain/entities/connection_settings.dart';
import 'package:vless_vpn_app/domain/repositories/server_repository.dart';

class GetConnectionSettings {
  final ServerRepository _serverRepository;

  const GetConnectionSettings(this._serverRepository);

  Future<ConnectionSettings> call() => _serverRepository.getConnectionSettings();
}
