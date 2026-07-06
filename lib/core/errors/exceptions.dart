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
