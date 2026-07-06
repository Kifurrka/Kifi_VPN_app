import 'package:vless_vpn_app/domain/entities/tspu_audit_settings.dart';
import 'package:vless_vpn_app/domain/repositories/server_repository.dart';

class GetTspuAuditSettings {
  final ServerRepository _repository;

  const GetTspuAuditSettings(this._repository);

  Future<TspuAuditSettings> call() => _repository.getTspuAuditSettings();
}
