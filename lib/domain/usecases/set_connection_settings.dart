import 'package:vless_vpn_app/domain/entities/connection_settings.dart';
import 'package:vless_vpn_app/domain/repositories/server_repository.dart';

class SetConnectionSettings {
  final ServerRepository _serverRepository;

  const SetConnectionSettings(this._serverRepository);

  Future<void> call(ConnectionSettings settings) =>
      _serverRepository.saveConnectionSettings(settings);
}
