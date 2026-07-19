part of 'account_cubit.dart';

abstract class AccountState extends Equatable {
  const AccountState();

  @override
  List<Object?> get props => [];
}

/// Nothing loaded yet.
class AccountInitial extends AccountState {
  const AccountInitial();
}

/// Talking to the backend (init / status / account fetch).
class AccountLoading extends AccountState {
  const AccountLoading();
}

/// Bringing up the hidden bootstrap VPN before opening Telegram / payment.
class AccountBootstrapping extends AccountState {
  final String message;
  const AccountBootstrapping([this.message = 'Устанавливаем соединение…']);

  @override
  List<Object?> get props => [message];
}

/// Device is initialised but not linked to any account and has no purchases.
class AccountLinkRequired extends AccountState {
  const AccountLinkRequired();
}

/// A link has been started; polling `GET /device/status` until it flips.
class AccountLinking extends AccountState {
  final DeviceLinkStart link;

  const AccountLinking(this.link);

  @override
  List<Object?> get props => [link];
}

/// Account loaded. [importedGroupIds] is set once its subscriptions have been
/// imported into the server list.
class AccountLoaded extends AccountState {
  final Account account;
  final bool subscriptionsImported;

  const AccountLoaded(this.account, {this.subscriptionsImported = false});

  AccountLoaded copyWith({Account? account, bool? subscriptionsImported}) =>
      AccountLoaded(
        account ?? this.account,
        subscriptionsImported:
            subscriptionsImported ?? this.subscriptionsImported,
      );

  @override
  List<Object?> get props => [account, subscriptionsImported];
}

/// A recoverable failure; [message] is user-facing.
class AccountError extends AccountState {
  final String message;

  const AccountError(this.message);

  @override
  List<Object?> get props => [message];
}
