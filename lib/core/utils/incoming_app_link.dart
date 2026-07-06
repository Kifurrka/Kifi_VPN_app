import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/utils/subscription_fetcher.dart';
import 'package:vless_vpn_app/core/utils/vless_parser.dart';

/// Parses app / proxy deep links handled outside [DeepLinkService].
class IncomingAppLink {
  const IncomingAppLink._();

  /// `vk-turn://<BASE64_JSON>#TunnelName` from Telegram bot.
  static bool isVkTurnLink(Uri uri) =>
      uri.scheme == AppConstants.vkTurnScheme;

  /// Stub unlock link from Telegram bot: `vpnapp://unlock/vk-turn`
  static bool isVkTurnProxyUnlock(Uri uri) =>
      uri.scheme == AppConstants.deepLinkScheme &&
      uri.host == AppConstants.vkTurnProxyUnlockDeepLinkHost &&
      uri.pathSegments.isNotEmpty &&
      uri.pathSegments.first == AppConstants.vkTurnProxyUnlockDeepLinkPath;

  static String? extractProxyLink(Uri uri, VlessParser parser) {
    if (uri.scheme == AppConstants.deepLinkScheme &&
        uri.host == AppConstants.deepLinkHost) {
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
    if (uri.scheme == AppConstants.deepLinkScheme && uri.host == 'uuid') {
      final value = uri.pathSegments.isNotEmpty ? uri.pathSegments.first : '';
      if (value.isNotEmpty) return value;
    }
    return null;
  }
}
