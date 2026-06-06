import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:vless_vpn_app/core/constants/route_constants.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/presentation/blocs/locale/locale_cubit.dart';

class AppShell extends StatelessWidget {
  final StatefulNavigationShell navigationShell;

  const AppShell({super.key, required this.navigationShell});

  int _indexFromLocation(String location) {
    if (location.startsWith(RouteConstants.servers)) return 1;
    if (location.startsWith(RouteConstants.splitTunnel)) return 2;
    if (location.startsWith(RouteConstants.settings)) return 3;
    return 0;
  }

  void _onTap(BuildContext context, int index) {
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).uri.toString();
    final currentIndex = _indexFromLocation(location);
    final colors = context.colors;
    final strings = context.strings;

    return Scaffold(
      backgroundColor: colors.background,
      body: navigationShell,
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: colors.surface,
          border: Border(top: BorderSide(color: colors.border)),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.06),
              blurRadius: 20,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: NavigationBar(
            selectedIndex: currentIndex,
            onDestinationSelected: (index) => _onTap(context, index),
            backgroundColor: Colors.transparent,
            elevation: 0,
            destinations: [
              NavigationDestination(
                icon: const Icon(Icons.power_settings_new_rounded),
                selectedIcon: const Icon(Icons.power_settings_new_rounded),
                label: strings.navHome,
              ),
              NavigationDestination(
                icon: const Icon(Icons.dns_rounded),
                selectedIcon: const Icon(Icons.dns_rounded),
                label: strings.navNodes,
              ),
              NavigationDestination(
                icon: const Icon(Icons.call_split_rounded),
                selectedIcon: const Icon(Icons.call_split_rounded),
                label: strings.navSplit,
              ),
              NavigationDestination(
                icon: const Icon(Icons.tune_rounded),
                selectedIcon: const Icon(Icons.tune_rounded),
                label: strings.navConfig,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
