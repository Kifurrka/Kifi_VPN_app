import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/constants/route_constants.dart';
import 'package:vless_vpn_app/core/localization/app_strings.dart';
import 'package:vless_vpn_app/core/platform/platform_utils.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/domain/entities/connection_settings.dart';
import 'package:vless_vpn_app/domain/usecases/get_connection_settings.dart';
import 'package:vless_vpn_app/domain/usecases/set_connection_settings.dart';
import 'package:vless_vpn_app/core/di/injection.dart';
import 'package:vless_vpn_app/domain/repositories/server_repository.dart';
import 'package:vless_vpn_app/presentation/blocs/locale/locale_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/split_tunnel/split_tunnel_cubit.dart';
import 'package:vless_vpn_app/presentation/widgets/section_header.dart';
import 'package:vless_vpn_app/presentation/widgets/tech_grid_background.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _getConnectionSettings = sl<GetConnectionSettings>();
  final _setConnectionSettings = sl<SetConnectionSettings>();
  final _serverRepository = sl<ServerRepository>();

  final _mtuController = TextEditingController();

  ConnectionSettings _settings = const ConnectionSettings();
  bool _pinEnabledApps = true;
  int _subscriptionRefreshIntervalMin =
      AppConstants.subscriptionRefreshIntervalMin;
  bool _loaded = false;
  bool _devUnlocked = false;
  int _versionTapCount = 0;
  DateTime? _lastVersionTap;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final settings = await _getConnectionSettings();
    final pin = await _serverRepository.getPinEnabledApps();
    final refreshInterval =
        await _serverRepository.getSubscriptionRefreshIntervalMin();
    final devUnlocked = await _serverRepository.isDevSettingsUnlocked();
    if (!mounted) return;
    setState(() {
      _settings = settings;
      _pinEnabledApps = pin;
      _subscriptionRefreshIntervalMin = refreshInterval;
      _devUnlocked = devUnlocked;
      _mtuController.text = settings.mtu.toString();
      _loaded = true;
    });
  }

  Future<void> _onVersionTap() async {
    final now = DateTime.now();
    if (_lastVersionTap == null ||
        now.difference(_lastVersionTap!) > const Duration(seconds: 2)) {
      _versionTapCount = 0;
    }
    _lastVersionTap = now;
    _versionTapCount++;

    if (_versionTapCount >= 7) {
      _versionTapCount = 0;
      await _serverRepository.setDevSettingsUnlocked(true);
      if (!mounted) return;
      setState(() => _devUnlocked = true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.strings.devSettingsUnlocked)),
      );
    }
  }

  Future<void> _save(ConnectionSettings settings) async {
    setState(() => _settings = settings);
    await _setConnectionSettings(settings);
  }

  void _onMtuChanged(String value) {
    final mtu = int.tryParse(value.trim());
    if (mtu == null || mtu <= 0) return;
    _save(_settings.copyWith(mtu: mtu));
  }

  @override
  void dispose() {
    _mtuController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final strings = context.strings;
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
            strings.configTitle,
            style: AppTypography.display('', color: colors.textPrimary, size: 22),
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SectionHeader(title: strings.vpnModuleSection),
            _SettingsTile(
              icon: Icons.call_split_rounded,
              iconColor: AppColors.primary,
              title: strings.splitTunneling,
              subtitle: strings.routingSubtitle(isDesktopVpn),
              onTap: () => context.go(RouteConstants.splitTunnel),
              trailing:
                  Icon(Icons.chevron_right_rounded, color: colors.textSecondary),
            ),
            _PinToggleTile(
              value: _pinEnabledApps,
              onChanged: (v) async {
                final splitCubit = context.read<SplitTunnelCubit>();
                setState(() => _pinEnabledApps = v);
                await _serverRepository.savePinEnabledApps(v);
                splitCubit.setPinEnabled(v);
              },
            ),
            SectionHeader(title: strings.subscriptionsSection),
            _SubscriptionRefreshTile(
              value: _subscriptionRefreshIntervalMin,
              onChanged: (v) async {
                setState(() => _subscriptionRefreshIntervalMin = v);
                await _serverRepository.saveSubscriptionRefreshIntervalMin(v);
              },
            ),
            SectionHeader(title: strings.connectionSection),
            _AntiDpiBlock(
              loaded: _loaded,
              settings: _settings,
              mtuController: _mtuController,
              onMtuChanged: _onMtuChanged,
              onFragmentToggled: (v) =>
                  _save(_settings.copyWith(fragmentEnabled: v)),
            ),
            SectionHeader(title: strings.appearanceSection),
            _LanguageTile(strings: strings),
            _SettingsTile(
              icon: Icons.brightness_auto_rounded,
              iconColor: AppColors.accent,
              title: strings.theme,
              subtitle: themeMode,
              onTap: null,
              trailing: Icon(
                isDesktopVpn
                    ? Icons.desktop_windows_rounded
                    : Icons.android_rounded,
                color: colors.textSecondary,
                size: 20,
              ),
            ),
            SectionHeader(title: strings.systemInfoSection),
            _SettingsTile(
              icon: Icons.article_outlined,
              iconColor: colors.textSecondary,
              title: strings.logs,
              subtitle: 'box.log',
              onTap: () => context.push(RouteConstants.logs),
            ),
            _SettingsTile(
              icon: Icons.info_outline_rounded,
              iconColor: colors.textSecondary,
              title: strings.version,
              subtitle: '1.0.0',
              onTap: _onVersionTap,
            ),
            if (_devUnlocked)
              _SettingsTile(
                icon: Icons.developer_mode_rounded,
                iconColor: AppColors.primary,
                title: strings.devSettingsTitle,
                subtitle: strings.pingTargetLabel,
                onTap: () => context.push(RouteConstants.devSettings),
              ),
            _SettingsTile(
              icon: Icons.code_rounded,
              iconColor: colors.textSecondary,
              title: strings.engine,
              subtitle: 'sing-box + VLESS Reality',
              onTap: null,
            ),
            _SettingsTile(
              icon: Icons.shield_rounded,
              iconColor: colors.textSecondary,
              title: strings.protocol,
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

/// Card shell: border on the outside, [Material] + ink on the inside.
class _SettingsCard extends StatelessWidget {
  final Widget child;

  const _SettingsCard({required this.child});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: colors.border),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Material(color: colors.card, child: child),
      ),
    );
  }
}

class _LanguageTile extends StatelessWidget {
  final AppStrings strings;
  const _LanguageTile({required this.strings});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return BlocBuilder<LocaleCubit, AppLanguage>(
      builder: (context, language) {
        return _SettingsCard(
          child: ListTile(
            leading: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(
                  color: AppColors.primary.withValues(alpha: 0.2),
                ),
              ),
              child: const Icon(Icons.language_rounded,
                  color: AppColors.primary, size: 18),
            ),
            title: Text(
              strings.language,
              style: AppTypography.heading('',
                  color: colors.textPrimary, size: 15),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _LangSegment(
                  label: 'EN',
                  selected: language == AppLanguage.en,
                  onTap: () =>
                      context.read<LocaleCubit>().setLanguage(AppLanguage.en),
                ),
                const SizedBox(width: 6),
                _LangSegment(
                  label: 'RU',
                  selected: language == AppLanguage.ru,
                  onTap: () =>
                      context.read<LocaleCubit>().setLanguage(AppLanguage.ru),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _LangSegment extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _LangSegment({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: selected ? AppColors.primary : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected ? AppColors.primary : colors.border,
            ),
          ),
          child: Text(
            label,
            style: AppTypography.label(
              label,
              color: selected ? Colors.white : colors.textSecondary,
              size: 11,
            ),
          ),
        ),
      ),
    );
  }
}

class _PinToggleTile extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;

  const _PinToggleTile({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final strings = context.strings;
    return _SettingsCard(
      child: SwitchListTile(
        value: value,
        title: Text(
          strings.pinEnabledApps,
          style: AppTypography.heading('', color: colors.textPrimary, size: 15),
        ),
        subtitle: Text(
          strings.pinEnabledAppsSubtitle,
          style: AppTypography.mono('', color: colors.textSecondary, size: 11),
        ),
        onChanged: onChanged,
      ),
    );
  }
}

class _SubscriptionRefreshTile extends StatelessWidget {
  final int value;
  final ValueChanged<int> onChanged;

  const _SubscriptionRefreshTile({
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final strings = context.strings;

    return _SettingsCard(
      child: ListTile(
        leading: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: AppColors.accent.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: AppColors.accent.withValues(alpha: 0.2)),
          ),
          child: const Icon(Icons.sync_rounded, color: AppColors.accent, size: 18),
        ),
        title: Text(
          strings.subscriptionRefreshInterval,
          style: AppTypography.heading('', color: colors.textPrimary, size: 15),
        ),
        subtitle: Text(
          strings.subscriptionRefreshIntervalLabel(value),
          style: AppTypography.mono('', color: colors.textSecondary, size: 11),
        ),
        trailing: DropdownButtonHideUnderline(
          child: DropdownButton<int>(
            value: value,
            items: AppConstants.subscriptionRefreshIntervalOptions
                .map(
                  (minutes) => DropdownMenuItem(
                    value: minutes,
                    child: Text(
                      strings.subscriptionRefreshIntervalLabel(minutes),
                      style: AppTypography.mono('', size: 12),
                    ),
                  ),
                )
                .toList(),
            onChanged: (v) {
              if (v != null) onChanged(v);
            },
          ),
        ),
      ),
    );
  }
}

class _AntiDpiBlock extends StatelessWidget {
  final bool loaded;
  final ConnectionSettings settings;
  final TextEditingController mtuController;
  final ValueChanged<String> onMtuChanged;
  final ValueChanged<bool> onFragmentToggled;

  const _AntiDpiBlock({
    required this.loaded,
    required this.settings,
    required this.mtuController,
    required this.onMtuChanged,
    required this.onFragmentToggled,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final strings = context.strings;

    return _SettingsCard(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                      color: AppColors.accent.withValues(alpha: 0.2)),
                ),
                child: const Icon(Icons.security_rounded,
                    color: AppColors.accent, size: 18),
              ),
              title: Text(
                strings.antiDpiSettings,
                style: AppTypography.heading('',
                    color: colors.textPrimary, size: 15),
              ),
            ),
            const SizedBox(height: 8),
            _FieldLabel(label: strings.mtu, subtitle: strings.mtuSubtitle),
            const SizedBox(height: 8),
            TextField(
              controller: mtuController,
              enabled: loaded,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: AppTypography.mono('', color: colors.textPrimary, size: 13),
              decoration: const InputDecoration(hintText: '1500'),
              onChanged: onMtuChanged,
            ),
            const Divider(height: 24),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: settings.fragmentEnabled,
              title: Text(
                strings.fragment,
                style: AppTypography.heading('',
                    color: colors.textPrimary, size: 15),
              ),
              subtitle: Text(
                strings.fragmentSubtitle,
                style: AppTypography.mono('',
                    color: colors.textSecondary, size: 11),
              ),
              onChanged: loaded ? onFragmentToggled : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  final String label;
  final String? subtitle;
  const _FieldLabel({required this.label, this.subtitle});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTypography.label('', color: colors.textPrimary, size: 11),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 2),
          Text(
            subtitle!,
            style: AppTypography.mono('', color: colors.textSecondary, size: 10),
          ),
        ],
      ],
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

    return _SettingsCard(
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
      ),
    );
  }
}
