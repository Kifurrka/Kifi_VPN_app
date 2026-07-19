import 'dart:async';
import 'dart:developer' as dev;
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:vless_vpn_app/core/di/injection.dart';
import 'package:vless_vpn_app/core/hiddify/hiddify_core_service.dart';
import 'package:vless_vpn_app/core/platform/platform_utils.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/entities/vpn_status.dart';
import 'package:vless_vpn_app/domain/repositories/server_repository.dart';
import 'package:vless_vpn_app/domain/repositories/vpn_repository.dart';
import 'package:vless_vpn_app/domain/usecases/connect_vpn.dart';
import 'package:vless_vpn_app/domain/usecases/disconnect_vpn.dart';
import 'package:vless_vpn_app/domain/usecases/get_servers.dart';
import 'package:vless_vpn_app/domain/usecases/get_split_tunnel_config.dart';
import 'package:window_manager/window_manager.dart';

Future<void> initDesktopShell() async {
  if (!isDesktopVpn) return;

  await windowManager.ensureInitialized();
  await windowManager.setPreventClose(true);

  const windowOptions = WindowOptions(
    size: Size(480, 860),
    minimumSize: Size(400, 700),
    center: true,
    title: 'KIFI VPN',
  );

  windowManager.waitUntilReadyToShow(windowOptions, () async {
    await windowManager.show();
    await windowManager.focus();
  });

  await trayManager.setIcon(
    'assets/images/app_icon.png',
    isTemplate: false,
  );
  await DesktopTrayController.instance.refresh();
}

class DesktopWindowListener extends WindowListener {
  @override
  Future<void> onWindowClose() async {
    if (!isDesktopVpn) return;
    await windowManager.hide();
  }

  @override
  void onWindowBlur() {
    // Popover behaviour: the mini window dismisses itself when it loses focus
    // (e.g. the user clicks elsewhere), just like a native menu-bar popover.
    unawaited(DesktopTrayController.instance.onWindowBlurred());
  }
}

class DesktopTrayController with TrayListener {
  DesktopTrayController._();

  static final DesktopTrayController instance = DesktopTrayController._();

  StreamSubscription<VpnStatus>? _statusSubscription;
  VpnStatus _status = VpnStatus.initial;
  bool _busy = false;

  /// Whether the window is currently shown as the compact menu-bar popover.
  bool _miniMode = false;

  // Full window (menu "Show KIFI VPN") vs. compact popover (tray right-click).
  static const _fullSize = Size(480, 860);
  static const _fullMinSize = Size(400, 700);
  static const _miniSize = Size(384, 620);
  static const _miniMinSize = Size(360, 480);

  Future<void> start() async {
    // Show initial state immediately so tray has a label before core starts.
    await refresh();

    // Init the Hiddify core FIRST — before subscribing to statusStream.
    // statusStream.listen triggers _ensureListeners() which also calls
    // ensureInitialized(); subscribing after init avoids a duplicate launch.
    try {
      await sl<HiddifyCoreService>().ensureInitialized(debug: kDebugMode);
    } catch (e) {
      dev.log('Core init failed: $e', name: 'DesktopTrayController');
      return;
    }

    // Now subscribe; _ensureListeners sees _initialized==true and skips re-init.
    _statusSubscription?.cancel();
    _statusSubscription = sl<VpnRepository>().statusStream.listen((status) {
      _status = status;
      unawaited(refresh());
    });

    final current = await sl<VpnRepository>().getStatus();
    _status = current;
    await refresh();
  }

  Future<void> dispose() async {
    await _statusSubscription?.cancel();
  }

  Future<void> refresh() async {
    if (!isDesktopVpn) return;

    final label = _statusLabel(_status.status);
    await trayManager.setToolTip('KIFI VPN — $label');
    await trayManager.setContextMenu(_buildMenu(label));
  }

  Menu _buildMenu(String statusLabel) {
    final isConnected = _status.isConnected;
    final isConnecting = _status.isConnecting;
    final isDisconnecting = _status.status == VpnConnectionStatus.disconnecting;
    final canConnect = !isConnected && !isConnecting && !isDisconnecting && !_busy;
    final canDisconnect = (isConnected || isConnecting) && !_busy;

    return Menu(
      items: [
        MenuItem(key: 'status', label: statusLabel, disabled: true),
        MenuItem.separator(),
        MenuItem(
          key: 'connect',
          label: 'Connect',
          disabled: !canConnect,
        ),
        MenuItem(
          key: 'disconnect',
          label: 'Disconnect',
          disabled: !canDisconnect,
        ),
        MenuItem.separator(),
        MenuItem(key: 'show', label: 'Show KIFI VPN'),
        MenuItem(key: 'quit', label: 'Quit'),
      ],
    );
  }

  @override
  void onTrayIconMouseDown() {
    // Left click → quick-action context menu (Connect/Disconnect/Show/Quit).
    if (Platform.isMacOS) {
      trayManager.popUpContextMenu();
      return;
    }

    windowManager.show();
    windowManager.focus();
  }

  @override
  void onTrayIconRightMouseDown() {
    // Right click → the app itself as a compact popover under the menu bar.
    unawaited(showMiniWindow());
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    switch (menuItem.key) {
      case 'connect':
        unawaited(_connect());
      case 'disconnect':
        unawaited(_disconnect());
      case 'show':
        unawaited(showMainWindow());
      case 'quit':
        unawaited(_quitApp());
    }
  }

  /// Shows the app as a small frameless popover anchored top-right, under the
  /// menu-bar tray icon.  Reuses the same Flutter UI — just a smaller window.
  Future<void> showMiniWindow() async {
    _miniMode = true;
    await windowManager.setAlwaysOnTop(true);
    await windowManager.setTitleBarStyle(TitleBarStyle.hidden);
    await windowManager.setMinimumSize(_miniMinSize);
    await windowManager.setSize(_miniSize);
    await windowManager.setAlignment(Alignment.topRight);
    await windowManager.show();
    await windowManager.focus();
  }

  /// Restores the normal, framed, centered application window.
  Future<void> showMainWindow() async {
    _miniMode = false;
    await windowManager.setAlwaysOnTop(false);
    await windowManager.setTitleBarStyle(TitleBarStyle.normal);
    await windowManager.setMinimumSize(_fullMinSize);
    await windowManager.setSize(_fullSize);
    await windowManager.center();
    await windowManager.show();
    await windowManager.focus();
  }

  /// Dismiss the popover when it loses focus (native menu-bar behaviour).
  Future<void> onWindowBlurred() async {
    if (!_miniMode) return;
    _miniMode = false;
    await windowManager.hide();
  }

  Future<void> _connect() async {
    if (_busy) return;

    _busy = true;
    await refresh();

    try {
      final servers = await sl<GetServers>()();
      if (servers.isEmpty) {
        await trayManager.setToolTip('KIFI VPN — No servers configured');
        return;
      }

      final selectedId = await sl<ServerRepository>().getSelectedServerId();
      final server = _resolveServer(servers, selectedId);
      final splitConfig = await sl<GetSplitTunnelConfig>()();

      await sl<ConnectVpn>()(server, splitConfig);
    } catch (e) {
      await trayManager.setToolTip('KIFI VPN — Error: $e');
    } finally {
      _busy = false;
      await refresh();
    }
  }

  Future<void> _disconnect() async {
    if (_busy) return;

    _busy = true;
    await refresh();

    try {
      await sl<DisconnectVpn>()();
    } finally {
      _busy = false;
      await refresh();
    }
    // Do NOT stop the helper here — keep the core warm across connect/disconnect
    // cycles so we don't re-prompt for the admin password (macOS) on reconnect.
  }

  Future<void> _quitApp() async {
    // The privileged helper watches our PID and self-exits once we're gone, so
    // we don't kill it here — that would trigger another admin-password prompt.
    trayManager.destroy();
    exit(0);
  }

  Server _resolveServer(List<Server> servers, String? selectedId) {
    if (selectedId != null) {
      for (final server in servers) {
        if (server.id == selectedId) {
          return server;
        }
      }
    }
    return servers.first;
  }

  String _statusLabel(VpnConnectionStatus status) => switch (status) {
        VpnConnectionStatus.connected => 'Connected',
        VpnConnectionStatus.connecting => 'Connecting...',
        VpnConnectionStatus.disconnecting => 'Disconnecting...',
        VpnConnectionStatus.error => 'Error',
        _ => 'Disconnected',
      };
}
