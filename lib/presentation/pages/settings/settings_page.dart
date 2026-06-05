import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:vless_vpn_app/core/constants/route_constants.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/presentation/widgets/section_header.dart';
import 'package:vless_vpn_app/presentation/widgets/tech_grid_background.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final themeMode = switch (MediaQuery.platformBrightnessOf(context)) {
      Brightness.dark => 'System · Dark',
      Brightness.light => 'System · Light',
    };

    return TechGridBackground(
      showGlow: false,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: Text(
            'CONFIG',
            style: AppTypography.display('', color: colors.textPrimary, size: 22),
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const SectionHeader(title: 'VPN MODULE'),
            _SettingsTile(
              icon: Icons.call_split_rounded,
              iconColor: AppColors.primary,
              title: 'Split Tunneling',
              subtitle: 'Per-app routing rules',
              onTap: () => context.go(RouteConstants.splitTunnel),
              trailing: Icon(Icons.chevron_right_rounded, color: colors.textSecondary),
            ),
            const SectionHeader(title: 'APPEARANCE'),
            _SettingsTile(
              icon: Icons.brightness_auto_rounded,
              iconColor: AppColors.accent,
              title: 'Theme',
              subtitle: themeMode,
              onTap: null,
              trailing: Icon(Icons.android_rounded, color: colors.textSecondary, size: 20),
            ),
            const SectionHeader(title: 'SYSTEM INFO'),
            _SettingsTile(
              icon: Icons.info_outline_rounded,
              iconColor: colors.textSecondary,
              title: 'Version',
              subtitle: '1.0.0',
              onTap: null,
            ),
            _SettingsTile(
              icon: Icons.code_rounded,
              iconColor: colors.textSecondary,
              title: 'Engine',
              subtitle: 'sing-box + VLESS Reality',
              onTap: null,
            ),
            _SettingsTile(
              icon: Icons.shield_rounded,
              iconColor: colors.textSecondary,
              title: 'Protocol',
              subtitle: 'VLESS · XTLS-RPRX-Vision',
              onTap: null,
            ),
            const SizedBox(height: 24),
            Center(
              child: Text(
                'KIFI VPN',
                style: AppTypography.label('', color: colors.textSecondary, size: 10),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;

  const _SettingsTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: colors.border),
      ),
      child: ListTile(
        onTap: onTap,
        leading: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: iconColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: iconColor.withValues(alpha: 0.2)),
          ),
          child: Icon(icon, color: iconColor, size: 18),
        ),
        title: Text(
          title,
          style: AppTypography.heading('', color: colors.textPrimary, size: 15),
        ),
        subtitle: Text(
          subtitle,
          style: AppTypography.mono('', color: colors.textSecondary, size: 11),
        ),
        trailing: trailing,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
      ),
    );
  }
}
