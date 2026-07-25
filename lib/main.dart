import 'dart:async';
import 'dart:developer' as dev;
import 'dart:io';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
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
import 'package:vless_vpn_app/services/tunnel_config_storage.dart';
import 'package:vless_vpn_app/core/platform/platform_utils.dart';
import 'package:vless_vpn_app/core/services/secure_storage_service.dart';
import 'package:vless_vpn_app/data/datasources/yandex_channel_datasource.dart';
import 'package:vless_vpn_app/core/utils/deep_link_service.dart';
import 'package:vless_vpn_app/core/utils/incoming_app_link.dart';
import 'package:vless_vpn_app/core/utils/vless_parser.dart';
import 'package:vless_vpn_app/core/services/vk_turn_proxy_access_service.dart';
import 'package:vless_vpn_app/core/utils/vk_turn_proxy_subscription_importer.dart';
import 'package:window_manager/window_manager.dart';

void main() {
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      _installGlobalErrorHandlers();

      await _bootstrapApp();
    },
    _logZoneError,
  );
}

void _installGlobalErrorHandlers() {
  FlutterError.onError = (details) {
    dev.log(
      'Flutter framework error',
      name: 'FlutterError',
      error: details.exception,
      stackTrace: details.stack,
      level: 1000,
    );
    if (kDebugMode) {
      FlutterError.presentError(details);
    }
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    _logZoneError(error, stack);
    return true;
  };
}

void _logZoneError(Object error, StackTrace stack) {
  dev.log(
    'Uncaught zone error',
    name: 'AppZone',
    error: error,
    stackTrace: stack,
    level: 1000,
  );
}

Future<void> _bootstrapApp() async {
  if (!isDesktopUi) {
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
  }

  // Keep the status bar visible (edge-to-edge, content draws behind it) — the
  // launch theme's fullscreen flag would otherwise carry over and hide it.
  if (!isDesktopUi) {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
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
  // Mint (or load) the Yandex-channel device uuid once, up front, so it's
  // guaranteed stable before any login attempt — rather than being minted
  // lazily by whichever command happens to run first.
  await sl<YandexChannelDatasource>().ensureDeviceUuid();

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

    if (IncomingAppLink.isVkTurnLink(uri)) {
      unawaited(_importVkTurnLink(uri.toString()));
      return;
    }

    if (IncomingAppLink.isVkTurnProxyUnlock(uri)) {
      unawaited(_unlockVkTurnProxy(deepLinkService));
      return;
    }

    final oauthCode = IncomingAppLink.extractYandexAuthCode(uri);
    if (oauthCode != null) {
      unawaited(_handleYandexOAuthCode(oauthCode, deepLinkService));
      return;
    }

    final uuid = IncomingAppLink.extractVkSessionUuid(uri);
    if (uuid != null) {
      unawaited(TunnelConfigStorage.instance.saveSessionUuid(uuid));
      return;
    }

    final linkToPush = IncomingAppLink.extractProxyLink(uri, parser);
    if (linkToPush != null) {
      deepLinkService.push(linkToPush);
    }
  }

  appLinks.getInitialAppLink().then(handle);
  appLinks.uriLinkStream.listen(handle);
}

/// Persists the OAuth code before doing anything else — the app can be
/// backgrounded (and its process killed by Android) while the system
/// browser handles the Yandex login, so a broadcast stream alone can lose
/// this if no screen happens to be listening at that exact moment. Once
/// persisted, it survives even a cold restart; the account panel picks it
/// up and resumes the exchange the next time it's opened.
///
/// `getInitialAppLink()` can redeliver the same launch intent's URI on a
/// later resume/relaunch (a well-known Android quirk when the Activity
/// isn't truly recreated) — without a dedupe guard that replay would
/// re-trigger the whole exchange with an already-used, now-invalid code,
/// bouncing the account screen between "loading" and "login" every time
/// the app is reopened. A given OAuth code is one-time-use, so seeing the
/// exact same value again is unambiguous proof of a replay, not a new login.
Future<void> _handleYandexOAuthCode(
  String code,
  DeepLinkService deepLinkService,
) async {
  final storage = sl<SecureStorageService>();
  if (await storage.readYandexLastProcessedOAuthCode() == code) {
    dev.log('Ignoring replayed Yandex OAuth code', name: 'AppZone');
    return;
  }
  await storage.writeYandexLastProcessedOAuthCode(code);
  await storage.writeYandexPendingOAuthCode(code);
  // Fast path for when the account panel is already open and its
  // `_startYandexOAuth` is actively awaiting this exact stream.
  deepLinkService.pushYandexOAuthCode(code);
  // Account lives behind the header's morph-expand panel now, not a route
  // — there is no "/account" to navigate to. If the panel isn't already
  // open (the fast path above has nothing listening), ask the header
  // button to open itself; the AccountPage it mounts picks up the pending
  // code from storage in its own initState. Pushing a *real* `/account`
  // route here (the old behavior) created a second, independent
  // AccountPage/cubit pair racing the panel's — whichever won left the
  // other's screen looking stuck on the login step.
  deepLinkService.requestOpenAccountPanel();
}

Future<void> _importVkTurnLink(String link) async {
  await sl<VkTurnProxySubscriptionImporter>().importUnlockLink(link);
  sl<DeepLinkService>().notifyVkTurnAccessChanged();
}

Future<void> _unlockVkTurnProxy(DeepLinkService deepLinkService) async {
  await sl<VkTurnProxyAccessService>().unlock();
}
