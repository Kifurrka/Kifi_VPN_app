part of 'yandex_account_cubit.dart';

abstract class YandexAccountState extends Equatable {
  const YandexAccountState();

  @override
  List<Object?> get props => [];
}

class YandexAccountInitial extends YandexAccountState {
  const YandexAccountInitial();
}

/// Encrypting the request and opening the hidden form-submit WebView.
class YandexAccountSubmitting extends YandexAccountState {
  const YandexAccountSubmitting();
}

/// Form submitted; polling Yandex.Disk for the encrypted reply.
class YandexAccountWaiting extends YandexAccountState {
  const YandexAccountWaiting();
}

class YandexAccountLoaded extends YandexAccountState {
  final YandexChannelResult result;
  const YandexAccountLoaded(this.result);

  @override
  List<Object?> get props => [result];
}

/// `status=payment_required` — device/account has no active subscription.
/// The server still returns `account_key` here (the account exists, it just
/// has nothing active yet), so it's kept for display/linking-other-devices.
class YandexAccountPaymentRequired extends YandexAccountState {
  final String message;
  final String? accountKey;
  const YandexAccountPaymentRequired(this.message, {this.accountKey});

  @override
  List<Object?> get props => [message, accountKey];
}

/// `status=awake_failed` — the olcRTC room id/link sent with `command=awake`
/// wasn't recognized by the server. Kept distinct from [YandexAccountError]
/// so callers (e.g. [OlcrtcWakeConnectFlow]) can tell "room is stale, mint a
/// fresh one" apart from other failures without parsing message text.
class YandexAccountAwakeFailed extends YandexAccountState {
  final String message;
  const YandexAccountAwakeFailed(this.message);

  @override
  List<Object?> get props => [message];
}

class YandexAccountError extends YandexAccountState {
  final String message;
  const YandexAccountError(this.message);

  @override
  List<Object?> get props => [message];
}
