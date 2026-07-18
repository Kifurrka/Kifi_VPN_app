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
    // On a non-home branch (Config/Split), back should return to Home instead
    // of exiting the app. BackButtonListener hooks the dispatcher directly,
    // which the go_router shell's own back handling doesn't consult via PopScope.
    return BackButtonListener(
      onBackButtonPressed: () async {
        if (navigationShell.currentIndex != 0) {
          navigationShell.goBranch(0);
          return true; // handled — don't exit the app
        }
        return false; // on Home — let the system handle it
      },
      child: Scaffold(
        backgroundColor: context.colors.background,
        body: navigationShell,
      ),
    );
  }
}
