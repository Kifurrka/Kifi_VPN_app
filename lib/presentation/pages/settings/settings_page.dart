import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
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
  final _lengthController = TextEditingController();
  final _intervalController = TextEditingController();

  ConnectionSettings _settings = const ConnectionSettings();
  bool _pinEnabledApps = true;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final settings = await _getConnectionSettings();
    final pin = await _serverRepository.getPinEnabledApps();
    if (!mounted) return;
    setState(() {
      _settings = settings;
      _pinEnabledApps = pin;
      _mtuController.text = settings.mtu.toString();
      _lengthController.text = settings.fragmentLength;
      _intervalController.text = settings.fragmentInterval;
      _loaded = true;
    });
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
    _lengthController.dispose();
    _intervalController.dispose();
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
            SectionHeader(title: strings.connectionSection),
            _AntiDpiBlock(
              loaded: _loaded,
              settings: _settings,
              mtuController: _mtuController,
              lengthController: _lengthController,
              intervalController: _intervalController,
              onMtuChanged: _onMtuChanged,
              onFragmentToggled: (v) =>
                  _save(_settings.copyWith(fragmentEnabled: v)),
              onLengthChanged: (v) =>
                  _save(_settings.copyWith(fragmentLength: v.trim())),
              onIntervalChanged: (v) =>
                  _save(_settings.copyWith(fragmentInterval: v.trim())),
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
              icon: Icons.info_outline_rounded,
              iconColor: colors.textSecondary,
              title: strings.version,
              subtitle: '1.0.0',
              onTap: null,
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

class _LanguageTile extends StatelessWidget {
  final AppStrings strings;
  const _LanguageTile({required this.strings});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return BlocBuilder<LocaleCubit, AppLanguage>(
      builder: (context, language) {
        return _SettingsTile(
          icon: Icons.language_rounded,
          iconColor: AppColors.primary,
          title: strings.language,
          subtitle: language.displayName,
          onTap: () => _pickLanguage(context, language),
          trailing:
              Icon(Icons.chevron_right_rounded, color: colors.textSecondary),
        );
      },
    );
  }

  Future<void> _pickLanguage(BuildContext context, AppLanguage current) async {
    final cubit = context.read<LocaleCubit>();
    final selected = await showModalBottomSheet<AppLanguage>(
      context: context,
      backgroundColor: context.colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: AppLanguage.values.map((lang) {
              final selected = lang == current;
              return ListTile(
                title: Text(
                  lang.displayName,
                  style: AppTypography.heading('',
                      color: context.colors.textPrimary, size: 15),
                ),
                trailing: selected
                    ? const Icon(Icons.check_circle_rounded,
                        color: AppColors.primary)
                    : null,
                onTap: () => Navigator.pop(sheetContext, lang),
              );
            }).toList(),
          ),
        );
      },
    );
    if (selected != null) {
      await cubit.setLanguage(selected);
    }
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
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: colors.border),
      ),
      child: SwitchListTile(
        value: value,
        activeThumbColor: AppColors.primary,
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

class _AntiDpiBlock extends StatelessWidget {
  final bool loaded;
  final ConnectionSettings settings;
  final TextEditingController mtuController;
  final TextEditingController lengthController;
  final TextEditingController intervalController;
  final ValueChanged<String> onMtuChanged;
  final ValueChanged<bool> onFragmentToggled;
  final ValueChanged<String> onLengthChanged;
  final ValueChanged<String> onIntervalChanged;

  const _AntiDpiBlock({
    required this.loaded,
    required this.settings,
    required this.mtuController,
    required this.lengthController,
    required this.intervalController,
    required this.onMtuChanged,
    required this.onFragmentToggled,
    required this.onLengthChanged,
    required this.onIntervalChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final strings = context.strings;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(9),
                  border:
                      Border.all(color: AppColors.accent.withValues(alpha: 0.2)),
                ),
                child: const Icon(Icons.security_rounded,
                    color: AppColors.accent, size: 18),
              ),
              const SizedBox(width: 12),
              Text(
                strings.antiDpiSettings,
                style:
                    AppTypography.heading('', color: colors.textPrimary, size: 15),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // MTU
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
          const SizedBox(height: 16),
          // Fragment switch
          Row(
            children: [
              Expanded(
                child: _FieldLabel(
                  label: strings.fragment,
                  subtitle: strings.fragmentSubtitle,
                ),
              ),
              Switch(
                value: settings.fragmentEnabled,
                activeThumbColor: AppColors.accent,
                onChanged: loaded ? onFragmentToggled : null,
              ),
            ],
          ),
          if (settings.fragmentEnabled) ...[
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _FieldLabel(label: strings.fragmentLength),
                      const SizedBox(height: 8),
                      TextField(
                        controller: lengthController,
                        enabled: loaded,
                        style: AppTypography.mono('',
                            color: colors.textPrimary, size: 13),
                        decoration: const InputDecoration(hintText: '10-20'),
                        onChanged: onLengthChanged,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _FieldLabel(label: strings.fragmentInterval),
                      const SizedBox(height: 8),
                      TextField(
                        controller: intervalController,
                        enabled: loaded,
                        style: AppTypography.mono('',
                            color: colors.textPrimary, size: 13),
                        decoration: const InputDecoration(hintText: '10-20'),
                        onChanged: onIntervalChanged,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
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
