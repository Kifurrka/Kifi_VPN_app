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

/// Thrown when an olcRTC datachannel connection needs a valid (non-guest,
/// unexpired) WB account token and none is stored. The presentation layer
/// catches this to launch the WB WebView login, then retries the connect.
class OlcrtcTokenRequiredException implements Exception {
  const OlcrtcTokenRequiredException();

  @override
  String toString() => 'OlcrtcTokenRequiredException';
}

/// Thrown when the olcRTC engine could not join the room because it no longer
/// exists (WB 403 "guests cannot create rooms"). The cached room/uri have been
/// cleared; the caller should create a fresh room and retry.
class OlcrtcRoomGoneException implements Exception {
  const OlcrtcRoomGoneException();

  @override
  String toString() => 'OlcrtcRoomGoneException';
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

/// The Yandex-form anonymous channel returned an unexpected/failed response.
class YandexChannelException implements Exception {
  final String message;
  const YandexChannelException(this.message);

  @override
  String toString() => 'YandexChannelException: $message';
}

/// `command=activate` rejected the activation key.
class YandexActivationFailedException implements Exception {
  final String message;
  const YandexActivationFailedException(this.message);

  @override
  String toString() => 'YandexActivationFailedException: $message';
}

/// `command=yandex_auth` failed (bad/expired OAuth code, etc).
class YandexAuthFailedException implements Exception {
  final String message;
  const YandexAuthFailedException(this.message);

  @override
  String toString() => 'YandexAuthFailedException: $message';
}

/// The device/account has no active subscription (`status=payment_required`).
class YandexPaymentRequiredException implements Exception {
  final String message;
  const YandexPaymentRequiredException(this.message);

  @override
  String toString() => 'YandexPaymentRequiredException: $message';
}

/// The encrypted response file never appeared on Yandex.Disk within the
/// retry window (or was already deleted by the server's TTL sweep).
class YandexDiskTimeoutException implements Exception {
  const YandexDiskTimeoutException();

  @override
  String toString() => 'YandexDiskTimeoutException';
}
