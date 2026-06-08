import 'dart:async';
import 'dart:io';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:vless_vpn_app/app.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/di/injection.dart';
import 'package:vless_vpn_app/data/datasources/installed_apps_datasource.dart';
import 'package:vless_vpn_app/core/platform/desktop_shell.dart';
import 'package:vless_vpn_app/core/platform/platform_utils.dart';
import 'package:vless_vpn_app/core/utils/deep_link_service.dart';
import 'package:vless_vpn_app/core/utils/subscription_fetcher.dart';
import 'package:vless_vpn_app/core/utils/vless_parser.dart';
import 'package:window_manager/window_manager.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (!isDesktopUi) {
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
  }

  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Colors.transparent,
  ));

  if (isDesktopVpn) {
    await initDesktopShell();
  }

  await initDependencies();

  if (isDesktopVpn) {
    // Register listeners BEFORE runApp so tray clicks work immediately.
    windowManager.addListener(DesktopWindowListener());
    trayManager.addListener(DesktopTrayController.instance);
  }

  _initDeepLinks();

  runApp(const App());

  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(sl<InstalledAppsDatasource>().warmCache());
  });

  if (isDesktopVpn) {
    // Start tray + core init AFTER runApp so the UI renders before any
    // admin-password dialog appears.
    unawaited(DesktopTrayController.instance.start());
  } else {
    // Android 13+: prompt for notification permission on the very first launch.
    unawaited(_maybeRequestNotificationPermission());
  }
}

/// Requests the POST_NOTIFICATIONS permission once, on the first app launch
/// (Android 13+). The foreground VPN notification needs it to be visible.
Future<void> _maybeRequestNotificationPermission() async {
  try {
    if (!Platform.isAndroid) return;
    final box = Hive.box<dynamic>(AppConstants.settingsBoxName);
    final alreadyDone = box.get(AppConstants.firstLaunchKey) as bool? ?? false;
    if (alreadyDone) return;

    final status = await Permission.notification.status;
    if (!status.isGranted) {
      await Permission.notification.request();
    }
    await box.put(AppConstants.firstLaunchKey, true);
  } catch (_) {
    // Non-fatal — the app works without the prompt.
  }
}

void _initDeepLinks() {
  final appLinks = AppLinks();
  final parser = sl<VlessParser>();
  final deepLinkService = sl<DeepLinkService>();

  void handle(Uri? uri) {
    if (uri == null) return;

    final linkToPush = _extractIncomingLink(uri, parser);
    if (linkToPush != null) {
      deepLinkService.push(linkToPush);
    }
  }

  appLinks.getInitialAppLink().then(handle);
  appLinks.uriLinkStream.listen(handle);
}

String? _extractIncomingLink(Uri uri, VlessParser parser) {
  if (uri.scheme == AppConstants.deepLinkScheme &&
      uri.host == AppConstants.deepLinkHost) {
    final raw = parser.extractVlessFromDeepLink(uri);
    if (raw != null && raw.isNotEmpty) {
      return raw;
    }
  } else if (uri.scheme == 'vless' || uri.scheme == 'vmess') {
    return uri.toString();
  } else if (SubscriptionFetcher.isSubscriptionUrl(uri.toString())) {
    return uri.toString();
  }

  return null;
}
