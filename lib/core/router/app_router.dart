import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:vless_vpn_app/core/constants/route_constants.dart';
import 'package:vless_vpn_app/core/di/injection.dart';
import 'package:vless_vpn_app/presentation/blocs/server_list/server_list_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/split_tunnel/split_tunnel_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/vpn_connection/vpn_connection_bloc.dart';
import 'package:vless_vpn_app/presentation/pages/home/home_page.dart';
import 'package:vless_vpn_app/presentation/pages/servers/servers_page.dart';
import 'package:vless_vpn_app/presentation/pages/logs/logs_page.dart';
import 'package:vless_vpn_app/presentation/pages/settings/dev_settings_page.dart';
import 'package:vless_vpn_app/presentation/pages/settings/settings_page.dart';
import 'package:vless_vpn_app/presentation/pages/split_tunnel/split_tunnel_page.dart';
import 'package:vless_vpn_app/presentation/widgets/app_shell.dart';

final GoRouter appRouter = GoRouter(
  initialLocation: RouteConstants.home,
  routes: [
    GoRoute(
      path: RouteConstants.logs,
      builder: (context, state) => const LogsPage(),
    ),
    GoRoute(
      path: RouteConstants.devSettings,
      builder: (context, state) => const DevSettingsPage(),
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
          child: AppShell(navigationShell: navigationShell),
        );
      },
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: RouteConstants.home,
              builder: (context, state) => const HomePage(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: RouteConstants.servers,
              builder: (context, state) => const ServersPage(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: RouteConstants.splitTunnel,
              builder: (context, state) => const SplitTunnelPage(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: RouteConstants.settings,
              builder: (context, state) => const SettingsPage(),
            ),
          ],
        ),
      ],
    ),
  ],
);
