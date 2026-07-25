import 'package:equatable/equatable.dart';

/// Telegram identity attached to a linked account.
class TelegramInfo extends Equatable {
  final int id;
  final String? username;
  final String? fullName;

  const TelegramInfo({
    required this.id,
    this.username,
    this.fullName,
  });

  /// Best display name: full name, else @username, else the numeric id.
  String get displayName {
    final name = fullName?.trim();
    if (name != null && name.isNotEmpty) return name;
    final user = username?.trim();
    if (user != null && user.isNotEmpty) return '@$user';
    return 'ID $id';
  }

  @override
  List<Object?> get props => [id, username, fullName];
}

/// Lifecycle state of a subscription as reported by the server.
enum AccountSubscriptionStatus {
  active,
  limited,
  expired,
  disabled,
  unknown;

  static AccountSubscriptionStatus fromApi(String? raw) {
    switch (raw) {
      case 'active':
        return AccountSubscriptionStatus.active;
      case 'limited':
        return AccountSubscriptionStatus.limited;
      case 'expired':
        return AccountSubscriptionStatus.expired;
      case 'disabled':
        return AccountSubscriptionStatus.disabled;
      default:
        return AccountSubscriptionStatus.unknown;
    }
  }

  /// Usable subscriptions are worth importing/keeping connected.
  bool get isUsable =>
      this == AccountSubscriptionStatus.active ||
      this == AccountSubscriptionStatus.limited;
}

/// A single subscription owned by the account ("our" subscription).
class AccountSubscription extends Equatable {
  final String id;
  final String serviceName;
  final AccountSubscriptionStatus status;

  /// Expiry; null means unlimited (∞).
  final DateTime? expiresAt;

  /// Data cap in bytes; null means unlimited (∞).
  final int? dataLimitBytes;
  final int usedTrafficBytes;

  /// Remaining bytes; null means unlimited (∞).
  final int? remainingBytes;

  /// Subscription URL to import nodes from.
  final String? importUrl;

  /// Inline base64 of subscription content (alternative to [importUrl]).
  final String? subscriptionContentBase64;

  final String? tariffName;
  final int? durationDays;
  final DateTime? createdAt;

  /// Backend product family, e.g. `olcrtc`. Distinguishes wake-on-demand
  /// olcRTC subscriptions (no [importUrl]) from ordinary node subscriptions.
  final String? productType;

  const AccountSubscription({
    required this.id,
    required this.serviceName,
    required this.status,
    this.expiresAt,
    this.dataLimitBytes,
    this.usedTrafficBytes = 0,
    this.remainingBytes,
    this.importUrl,
    this.subscriptionContentBase64,
    this.tariffName,
    this.durationDays,
    this.createdAt,
    this.productType,
  });

  bool get isUnlimitedData => dataLimitBytes == null;
  bool get isUnlimitedTime => expiresAt == null;

  /// True for wake-on-demand olcRTC subscriptions.
  bool get isOlcrtc => productType?.toLowerCase() == 'olcrtc';

  @override
  List<Object?> get props => [
        id,
        serviceName,
        status,
        expiresAt,
        dataLimitBytes,
        usedTrafficBytes,
        remainingBytes,
        importUrl,
        subscriptionContentBase64,
        tariffName,
        durationDays,
        createdAt,
        productType,
      ];
}

/// The account behind the current device.
class Account extends Equatable {
  final String accountId;
  final bool isAnonymous;
  final TelegramInfo? telegram;
  final List<AccountSubscription> subscriptions;

  const Account({
    required this.accountId,
    this.isAnonymous = false,
    this.telegram,
    this.subscriptions = const [],
  });

  /// Subscriptions the app should treat as "ours" and keep non-deletable.
  List<AccountSubscription> get usableSubscriptions =>
      subscriptions.where((s) => s.status.isUsable).toList();

  bool get hasSubscriptions => subscriptions.isNotEmpty;

  @override
  List<Object?> get props => [accountId, isAnonymous, telegram, subscriptions];
}
