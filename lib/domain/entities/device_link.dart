import 'package:equatable/equatable.dart';
import 'package:vless_vpn_app/domain/entities/account.dart';

/// Credentials returned once by `POST /device/init`.
///
/// The [deviceSecret] is shown a single time and must be persisted in secure
/// storage immediately — the server never returns it again.
class DeviceInit extends Equatable {
  final String deviceUuid;
  final String deviceSecret;

  const DeviceInit({
    required this.deviceUuid,
    required this.deviceSecret,
  });

  @override
  List<Object?> get props => [deviceUuid, deviceSecret];
}

/// Result of `POST /device/link/start` — a short-lived, one-time link code.
class DeviceLinkStart extends Equatable {
  final String linkCode;

  /// `tg://resolve?domain=...&start=<code>` — opened first.
  final String deeplink;

  /// `https://t.me/...?start=<code>` — used when the tg:// scheme fails.
  final String webFallback;

  final DateTime? expiresAt;

  const DeviceLinkStart({
    required this.linkCode,
    required this.deeplink,
    required this.webFallback,
    this.expiresAt,
  });

  bool get isExpired {
    final exp = expiresAt;
    if (exp == null) return false;
    return DateTime.now().isAfter(exp);
  }

  @override
  List<Object?> get props => [linkCode, deeplink, webFallback, expiresAt];
}

/// Result of `POST /device/bootstrap` — a temporary subscription that lets an
/// unlinked device reach Telegram / payment before it has a real account.
///
/// [subscriptionContentBase64] is the same base64 format as `/account`
/// subscriptions (one proxy link per line). It is decoded and connected
/// silently; the nodes are never shown to the user.
class DeviceBootstrap extends Equatable {
  final String subscriptionContentBase64;
  final DateTime? expiresAt;
  final int? dataLimitBytes;
  final String? note;

  const DeviceBootstrap({
    required this.subscriptionContentBase64,
    this.expiresAt,
    this.dataLimitBytes,
    this.note,
  });

  @override
  List<Object?> get props =>
      [subscriptionContentBase64, expiresAt, dataLimitBytes, note];
}

/// Result of polling `GET /device/status`.
class DeviceStatus extends Equatable {
  final String deviceUuid;
  final bool linked;
  final String? accountId;
  final TelegramInfo? telegram;

  const DeviceStatus({
    required this.deviceUuid,
    required this.linked,
    this.accountId,
    this.telegram,
  });

  @override
  List<Object?> get props => [deviceUuid, linked, accountId, telegram];
}
