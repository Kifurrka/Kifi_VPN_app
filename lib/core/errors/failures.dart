import 'package:equatable/equatable.dart';

abstract class Failure extends Equatable {
  final String message;
  const Failure(this.message);

  @override
  List<Object?> get props => [message];
}

class VpnStartFailure extends Failure {
  const VpnStartFailure(super.message);
}

class VpnStopFailure extends Failure {
  const VpnStopFailure(super.message);
}

class InvalidLinkFailure extends Failure {
  const InvalidLinkFailure(super.message);
}

class StorageFailure extends Failure {
  const StorageFailure(super.message);
}

class PermissionFailure extends Failure {
  const PermissionFailure(super.message);
}

class ServerNotFoundFailure extends Failure {
  const ServerNotFoundFailure(super.message);
}
