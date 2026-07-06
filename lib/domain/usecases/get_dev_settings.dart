import 'package:vless_vpn_app/domain/entities/dev_settings.dart';
import 'package:vless_vpn_app/domain/repositories/server_repository.dart';

class GetDevSettings {
  final ServerRepository _repository;

  const GetDevSettings(this._repository);

  Future<DevSettings> call() => _repository.getDevSettings();
}
