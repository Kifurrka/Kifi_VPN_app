import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/utils/subscription_fetcher.dart';
import 'package:vless_vpn_app/core/utils/vless_parser.dart';

/// Parses app / proxy deep links handled outside [DeepLinkService].
class IncomingAppLink {
  const IncomingAppLink._();

  /// `vk-turn://<BASE64_JSON>#TunnelName` from Telegram bot.
  static bool isVkTurnLink(Uri uri) =>
      uri.scheme == AppConstants.vkTurnScheme;

  static bool _isAppScheme(String scheme) =>
      scheme == AppConstants.deepLinkScheme ||
      scheme == AppConstants.legacyDeepLinkScheme;

  /// Stub unlock link from Telegram bot: `kifivpn://unlock/vk-turn` (or the
  /// pre-rename `vpnapp://unlock/vk-turn`, already distributed by the bot).
  static bool isVkTurnProxyUnlock(Uri uri) =>
      _isAppScheme(uri.scheme) &&
      uri.host == AppConstants.vkTurnProxyUnlockDeepLinkHost &&
      uri.pathSegments.isNotEmpty &&
      uri.pathSegments.first == AppConstants.vkTurnProxyUnlockDeepLinkPath;

  static String? extractProxyLink(Uri uri, VlessParser parser) {
    if (_isAppScheme(uri.scheme) && uri.host == AppConstants.deepLinkHost) {
      final raw = parser.extractVlessFromDeepLink(uri);
      if (raw != null && raw.isNotEmpty) return raw;
    } else if (uri.scheme == 'vless' || uri.scheme == 'vmess') {
      return uri.toString();
    } else if (SubscriptionFetcher.isSubscriptionUrl(uri.toString())) {
      return uri.toString();
    }
    return null;
  }

  static String? extractVkSessionUuid(Uri uri) {
    if (_isAppScheme(uri.scheme) && uri.host == 'uuid') {
      final value = uri.pathSegments.isNotEmpty ? uri.pathSegments.first : '';
      if (value.isNotEmpty) return value;
    }
    return null;
  }

  /// Yandex OAuth redirect: `kifivpn://oauth-callback?code=...`
  static bool isYandexOAuthCallback(Uri uri) =>
      uri.scheme == AppConstants.deepLinkScheme &&
      uri.host == AppConstants.oauthCallbackHost;

  static String? extractYandexAuthCode(Uri uri) {
    if (!isYandexOAuthCallback(uri)) return null;
    final code = uri.queryParameters['code'];
    return (code != null && code.isNotEmpty) ? code : null;
  }
}
