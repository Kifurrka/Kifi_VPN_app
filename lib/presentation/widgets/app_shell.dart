import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';

/// Fluid Ambient shell: the VPN screen is the whole app — no bottom bar.
/// Config lives behind the header button, Split behind Config.
class AppShell extends StatelessWidget {
  final StatefulNavigationShell navigationShell;

  const AppShell({super.key, required this.navigationShell});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.background,
      body: navigationShell,
    );
  }
}
