import 'package:vless_vpn_app/domain/entities/dev_settings.dart';
import 'package:vless_vpn_app/domain/repositories/server_repository.dart';

class SetDevSettings {
  final ServerRepository _repository;

  const SetDevSettings(this._repository);

  Future<void> call(DevSettings settings) =>
      _repository.saveDevSettings(settings);
}
