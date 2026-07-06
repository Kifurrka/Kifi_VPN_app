import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:vless_vpn_app/core/constants/route_constants.dart';
import 'package:vless_vpn_app/core/di/injection.dart';
import 'package:vless_vpn_app/presentation/blocs/server_list/server_list_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/split_tunnel/split_tunnel_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/vpn_connection/vpn_connection_bloc.dart';
import 'package:vless_vpn_app/presentation/pages/home/home_page.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/presentation/pages/servers/server_config_inspector_page.dart';
import 'package:vless_vpn_app/presentation/pages/servers/servers_page.dart';
import 'package:vless_vpn_app/presentation/pages/logs/logs_page.dart';
import 'package:vless_vpn_app/presentation/pages/settings/dev_settings_page.dart';
import 'package:vless_vpn_app/presentation/pages/settings/vk_turn_calibration_page.dart';
import 'package:vless_vpn_app/presentation/pages/settings/tspu_audit_page.dart';
import 'package:vless_vpn_app/presentation/pages/settings/settings_page.dart';
import 'package:vless_vpn_app/presentation/pages/split_tunnel/split_tunnel_page.dart';
import 'package:vless_vpn_app/core/services/vpn_command_gateway.dart';
import 'package:vless_vpn_app/data/datasources/singbox_platform_datasource.dart';
import 'package:vless_vpn_app/presentation/widgets/app_shell.dart';
import 'package:vless_vpn_app/presentation/widgets/keep_alive_tab.dart';
import 'package:vless_vpn_app/presentation/widgets/vk_turn_network_reload_listener.dart';
import 'package:vless_vpn_app/presentation/widgets/vk_turn_notification_connect_listener.dart';
import 'package:vless_vpn_app/presentation/widgets/vk_turn_proxy_captcha_listener.dart';
import 'package:vless_vpn_app/presentation/widgets/vpn_command_gateway_binder.dart';
import 'package:vless_vpn_app/presentation/widgets/vpn_health_watcher.dart';
import 'package:vless_vpn_app/presentation/widgets/vpn_notification_listener.dart';

final GoRouter appRouter = GoRouter(
  initialLocation: RouteConstants.home,
  routes: [
    GoRoute(
      path: RouteConstants.logs,
      builder: (context, state) => const LogsPage(),
    ),
    GoRoute(
      path: RouteConstants.devSettings,
      builder: (context, state) {
        final cubit = state.extra;
        if (cubit is ServerListCubit) {
          return BlocProvider.value(
            value: cubit,
            child: const DevSettingsPage(),
          );
        }
        return const DevSettingsPage();
      },
    ),
    GoRoute(
      path: RouteConstants.tspuAudit,
      builder: (context, state) => const TspuAuditPage(),
    ),
    GoRoute(
      path: RouteConstants.vkTurnCalibration,
      builder: (context, state) => const VkTurnCalibrationPage(),
    ),
    GoRoute(
      path: RouteConstants.serverInspector,
      builder: (context, state) {
        final server = state.extra as Server;
        return ServerConfigInspectorPage(server: server);
      },
    ),
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) {
        return MultiBlocProvider(
          providers: [
            BlocProvider(create: (_) => sl<VpnConnectionBloc>()),
            BlocProvider(
              create: (_) => sl<ServerListCubit>()..loadServers(),
            ),
            BlocProvider(create: (_) => sl<SplitTunnelCubit>()),
          ],
          child: VpnCommandGatewayBinder(
            gateway: sl<VpnCommandGateway>(),
            child: VkTurnProxyCaptchaListener(
              child: VkTurnNetworkReloadListener(
                child: VkTurnNotificationConnectListener(
                  child: VpnHealthWatcher(
                    child: VpnNotificationListener(
                      datasource: sl<SingBoxPlatformDatasource>(),
                      vpnCommandGateway: sl<VpnCommandGateway>(),
                      child: AppShell(navigationShell: navigationShell),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: RouteConstants.home,
              builder: (context, state) =>
                  const KeepAliveTab(child: HomePage()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: RouteConstants.servers,
              builder: (context, state) =>
                  const KeepAliveTab(child: ServersPage()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: RouteConstants.splitTunnel,
              builder: (context, state) =>
                  const KeepAliveTab(child: SplitTunnelPage()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: RouteConstants.settings,
              builder: (context, state) =>
                  const KeepAliveTab(child: SettingsPage()),
            ),
          ],
        ),
      ],
    ),
  ],
);
