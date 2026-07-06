import 'package:vless_vpn_app/domain/entities/tspu_audit_settings.dart';
import 'package:vless_vpn_app/domain/repositories/server_repository.dart';

class SetTspuAuditSettings {
  final ServerRepository _repository;

  const SetTspuAuditSettings(this._repository);

  Future<void> call(TspuAuditSettings settings) =>
      _repository.saveTspuAuditSettings(settings);
}
