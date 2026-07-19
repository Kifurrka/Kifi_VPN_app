class VpnException implements Exception {
  final String message;
  const VpnException(this.message);

  @override
  String toString() => 'VpnException: $message';
}

class InvalidLinkException implements Exception {
  final String message;
  const InvalidLinkException(this.message);

  @override
  String toString() => 'InvalidLinkException: $message';
}

class StorageException implements Exception {
  final String message;
  const StorageException(this.message);

  @override
  String toString() => 'StorageException: $message';
}

class PermissionException implements Exception {
  final String message;
  const PermissionException(this.message);

  @override
  String toString() => 'PermissionException: $message';
}

class SubscriptionException implements Exception {
  final String message;
  const SubscriptionException(this.message);

  @override
  String toString() => 'SubscriptionException: $message';
}

/// Network / server failure talking to the account backend.
class AccountApiException implements Exception {
  final String message;
  final int? statusCode;
  const AccountApiException(this.message, {this.statusCode});

  @override
  String toString() => 'AccountApiException($statusCode): $message';
}

/// The device secret is unknown or invalid (HTTP 401) — the local secret must
/// be discarded and the device re-initialised.
class DeviceUnauthorizedException implements Exception {
  const DeviceUnauthorizedException();

  @override
  String toString() => 'DeviceUnauthorizedException';
}

/// The device is not linked to an account and has no purchases (HTTP 409 on
/// `/account`) — the caller should present the link screen.
class DeviceNotLinkedException implements Exception {
  const DeviceNotLinkedException();

  @override
  String toString() => 'DeviceNotLinkedException';
}

/// Bootstrap re-issue limit exhausted (HTTP 429 on `/device/bootstrap`) —
/// prompt the user to link or buy a subscription instead.
class BootstrapLimitException implements Exception {
  const BootstrapLimitException();

  @override
  String toString() => 'BootstrapLimitException';
}

/// The upstream panel (Marzban) is temporarily unavailable (HTTP 502 on
/// `/device/bootstrap`) — the caller may retry.
class BootstrapUnavailableException implements Exception {
  const BootstrapUnavailableException();

  @override
  String toString() => 'BootstrapUnavailableException';
}
