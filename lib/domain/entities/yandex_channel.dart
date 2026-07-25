import 'package:equatable/equatable.dart';

/// Top-level `status` field of a decrypted Yandex-channel response.
enum YandexChannelStatus {
  ok,
  paymentRequired,
  activationFailed,
  authFailed,
  promoFailed,
  awakeFailed,
  unknown;

  static YandexChannelStatus fromApi(String? raw) {
    switch (raw) {
      case 'ok':
        return YandexChannelStatus.ok;
      case 'payment_required':
        return YandexChannelStatus.paymentRequired;
      case 'activation_failed':
        return YandexChannelStatus.activationFailed;
      case 'auth_failed':
        return YandexChannelStatus.authFailed;
      case 'promo_failed':
        return YandexChannelStatus.promoFailed;
      case 'awake_failed':
        return YandexChannelStatus.awakeFailed;
      default:
        return YandexChannelStatus.unknown;
    }
  }
}

/// `command=awake` success payload: an already-running olcRTC session.
class YandexOlcrtcAwake extends Equatable {
  final String roomId;
  final String channel;
  final String uri;

  const YandexOlcrtcAwake({
    required this.roomId,
    required this.channel,
    required this.uri,
  });

  @override
  List<Object?> get props => [roomId, channel, uri];
}

/// Decrypted result of any `init` / `activate` / `yandex_auth` / `awake`
/// request against the anonymous Yandex-form account channel.
class YandexChannelResult extends Equatable {
  final YandexChannelStatus status;
  final String? message;

  /// Present on `status=ok` for init/activate/yandex_auth.
  final List<YandexChannelSubscription> subscriptions;

  /// Present on a successful `yandex_auth` — lets the user link other
  /// devices later via `command=activate` without repeating OAuth.
  final String? accountKey;

  /// Present on a successful `awake`.
  final YandexOlcrtcAwake? olcrtc;

  const YandexChannelResult({
    required this.status,
    this.message,
    this.subscriptions = const [],
    this.accountKey,
    this.olcrtc,
  });

  /// Local-cache serialization (not the wire format) — lets the account
  /// screen show the last known state instantly on open instead of
  /// re-running the multi-minute Yandex-channel round trip every time.
  Map<String, dynamic> toCacheJson() => {
        'status': status.name,
        'message': message,
        'accountKey': accountKey,
        'subscriptions': subscriptions.map((s) => s.toCacheJson()).toList(),
      };

  static YandexChannelResult? fromCacheJson(Map<String, dynamic> json) {
    final statusName = json['status'] as String?;
    final status = YandexChannelStatus.values
        .where((s) => s.name == statusName)
        .firstOrNull;
    if (status == null) return null;
    return YandexChannelResult(
      status: status,
      message: json['message'] as String?,
      accountKey: json['accountKey'] as String?,
      subscriptions: (json['subscriptions'] as List<dynamic>? ?? const [])
          .whereType<Map>()
          .map((m) => YandexChannelSubscription.fromCacheJson(
                m.cast<String, dynamic>(),
              ))
          .toList(),
    );
  }

  @override
  List<Object?> get props =>
      [status, message, subscriptions, accountKey, olcrtc];
}

/// A single subscription entry as returned by the Yandex channel. Shape
/// mirrors the Telegram-backend `AccountSubscription` closely enough that
/// both feed the same server-list import path.
class YandexChannelSubscription extends Equatable {
  final String productType;
  final String tariffName;
  final DateTime? expiresAt;
  final String? importUrl;
  final String? subscriptionContentBase64;

  const YandexChannelSubscription({
    required this.productType,
    required this.tariffName,
    this.expiresAt,
    this.importUrl,
    this.subscriptionContentBase64,
  });

  bool get isOlcrtc => productType.toLowerCase() == 'olcrtc';

  Map<String, dynamic> toCacheJson() => {
        'productType': productType,
        'tariffName': tariffName,
        'expiresAt': expiresAt?.toIso8601String(),
        'importUrl': importUrl,
        'subscriptionContentBase64': subscriptionContentBase64,
      };

  static YandexChannelSubscription fromCacheJson(Map<String, dynamic> json) {
    return YandexChannelSubscription(
      productType: json['productType'] as String? ?? '',
      tariffName: json['tariffName'] as String? ?? '',
      expiresAt: (json['expiresAt'] as String?) != null
          ? DateTime.tryParse(json['expiresAt'] as String)
          : null,
      importUrl: json['importUrl'] as String?,
      subscriptionContentBase64: json['subscriptionContentBase64'] as String?,
    );
  }

  @override
  List<Object?> get props =>
      [productType, tariffName, expiresAt, importUrl, subscriptionContentBase64];
}
