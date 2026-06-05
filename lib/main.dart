import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:vless_vpn_app/app.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/di/injection.dart';
import 'package:vless_vpn_app/core/utils/deep_link_service.dart';
import 'package:vless_vpn_app/core/utils/subscription_fetcher.dart';
import 'package:vless_vpn_app/core/utils/vless_parser.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Colors.transparent,
  ));

  await initDependencies();

  _initDeepLinks();

  runApp(const App());
}

/// Handles all incoming deep links and pushes them to [DeepLinkService].
///
/// Supported deep link formats:
///   vpnapp://add?link=vless%3A%2F%2F...        → single VLESS server
///   vpnapp://add?link=http%3A%2F%2Fhost%2Fsub  → Marzban subscription URL
///   vless://uuid@host:port?...                  → direct VLESS link
void _initDeepLinks() {
  final appLinks = AppLinks();
  final parser = sl<VlessParser>();
  final deepLinkService = sl<DeepLinkService>();

  void handle(Uri? uri) {
    if (uri == null) return;

    String? linkToPush;

    if (uri.scheme == AppConstants.deepLinkScheme &&
        uri.host == AppConstants.deepLinkHost) {
      // vpnapp://add?link=<encoded>
      // The link param can be a vless:// link OR an http(s):// subscription URL
      final raw = parser.extractVlessFromDeepLink(uri);
      if (raw != null && raw.isNotEmpty) {
        linkToPush = raw; // DeepLinkService subscriber routes by scheme
      }
    } else if (uri.scheme == 'vless') {
      linkToPush = uri.toString();
    } else if (SubscriptionFetcher.isSubscriptionUrl(uri.toString())) {
      // Direct http(s):// link opened in the app
      linkToPush = uri.toString();
    }

    if (linkToPush != null) {
      deepLinkService.push(linkToPush);
    }
  }

  appLinks.getInitialAppLink().then(handle);
  appLinks.uriLinkStream.listen(handle);
}
