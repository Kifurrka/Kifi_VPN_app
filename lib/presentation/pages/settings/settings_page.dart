import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:go_router/go_router.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/constants/route_constants.dart';
import 'package:vless_vpn_app/core/localization/app_strings.dart';
import 'package:vless_vpn_app/core/platform/platform_utils.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/core/di/injection.dart';
import 'package:vless_vpn_app/domain/entities/dev_settings.dart';
import 'package:vless_vpn_app/domain/entities/ping_target.dart';
import 'package:vless_vpn_app/domain/entities/server_sort_mode.dart';
import 'package:vless_vpn_app/domain/entities/ping_thresholds.dart';
import 'package:vless_vpn_app/domain/repositories/server_repository.dart';
import 'package:vless_vpn_app/domain/usecases/get_dev_settings.dart';
import 'package:vless_vpn_app/domain/usecases/set_dev_settings.dart';
import 'package:vless_vpn_app/presentation/blocs/locale/locale_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/server_list/server_list_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/split_tunnel/split_tunnel_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/theme/theme_customization_cubit.dart';
import 'package:vless_vpn_app/presentation/pages/split_tunnel/split_tunnel_page.dart';
import 'package:vless_vpn_app/presentation/widgets/section_header.dart';
import 'package:vless_vpn_app/presentation/widgets/ambient/ambient_background.dart';

class SettingsPage extends StatefulWidget {
  /// When set (embedded in the header's morph-expand panel), collapses the
  /// panel instead of navigating home, and replaces the back arrow with a
  /// close (X) action in the same app-bar row.
  final VoidCallback? onClose;

  const SettingsPage({super.key, this.onClose});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _getDevSettings = sl<GetDevSettings>();
  final _setDevSettings = sl<SetDevSettings>();
  final _serverRepository = sl<ServerRepository>();

  DevSettings _devSettings = DevSettings.defaults;
  bool _pinEnabledApps = true;
  int _subscriptionRefreshIntervalMin =
      AppConstants.subscriptionRefreshIntervalMin;
  bool _loaded = false;
  bool _devUnlocked = false;
  int _versionTapCount = 0;
  DateTime? _lastVersionTap;

  // Shown in place of the settings list, not via routing — Split Tunnel
  // stays inside this same panel/window instead of breaking out to a
  // full-screen route.
  bool _showSplitTunnel = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final devSettings = await _getDevSettings();
    final pin = await _serverRepository.getPinEnabledApps();
    final refreshInterval =
        await _serverRepository.getSubscriptionRefreshIntervalMin();
    final devUnlocked = await _serverRepository.isDevSettingsUnlocked();
    if (!mounted) return;
    setState(() {
      _devSettings = devSettings;
      _pinEnabledApps = pin;
      _subscriptionRefreshIntervalMin = refreshInterval;
      _devUnlocked = devUnlocked;
      _loaded = true;
    });
  }

  Future<void> _saveDevSettings(DevSettings settings) async {
    setState(() => _devSettings = settings);
    await _setDevSettings(settings);
    try {
      final cubit = context.read<ServerListCubit>();
      await cubit.setPingTarget(settings.pingTarget);
      await cubit.setPingThresholds(settings.pingThresholds);
      await cubit.syncConfigEditingEnabled();
    } catch (_) {
      // ServerListCubit may be unavailable outside main shell.
    }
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

  @override
  Widget build(BuildContext context) {
    if (_showSplitTunnel) {
      return SplitTunnelPage(
        onClose: () => setState(() => _showSplitTunnel = false),
      );
    }

    final colors = context.colors;
    final strings = context.strings;
    final themeMode = switch (MediaQuery.platformBrightnessOf(context)) {
      Brightness.dark => 'System · Dark',
      Brightness.light => 'System · Light',
    };

    return AmbientVpnBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          toolbarHeight: 40,
          automaticallyImplyLeading: widget.onClose == null,
          leading: widget.onClose == null
              ? IconButton(
                  icon: const Icon(Icons.arrow_back_rounded),
                  onPressed: () => context.go(RouteConstants.home),
                )
              : null,
          title: Text(
            strings.configTitle,
            style: AppTypography.display('', color: colors.textPrimary, size: 18),
          ),
          actions: [
            if (widget.onClose != null)
              IconButton(
                tooltip: 'Закрыть',
                icon: Icon(Icons.close_rounded, color: colors.textPrimary),
                onPressed: widget.onClose,
              ),
          ],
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
              onTap: () => setState(() => _showSplitTunnel = true),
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
            SectionHeader(title: strings.pingSettingsSection),
            _PingSettingsCard(
              loaded: _loaded,
              settings: _devSettings,
              strings: strings,
              onSortModeChanged: (mode) async {
                await _saveDevSettings(
                  _devSettings.copyWith(serverSortMode: mode),
                );
                try {
                  await context.read<ServerListCubit>().setServerSortMode(mode);
                } catch (_) {}
              },
              onPingCacheTtlChanged: (minutes) => _saveDevSettings(
                _devSettings.copyWith(pingCacheTtlMin: minutes),
              ),
              onTargetChanged: (target) async {
                await _saveDevSettings(
                  _devSettings.copyWith(pingTarget: target),
                );
                try {
                  await context.read<ServerListCubit>().setPingTarget(target);
                } catch (_) {}
              },
              onTimeoutChanged: (sec) => _saveDevSettings(
                _devSettings.copyWith(urlTestTimeoutSec: sec),
              ),
              onThresholdsChanged: (thresholds) => _saveDevSettings(
                _devSettings.copyWith(pingThresholds: thresholds),
              ),
              onPingNodeEnabledChanged: (enabled) => _saveDevSettings(
                _devSettings.copyWith(pingNodeEnabled: enabled),
              ),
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
            const _ColorCustomizationSection(),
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
            if (_devUnlocked) ...[
              SectionHeader(title: strings.testSection),
              _SettingsTile(
                icon: Icons.network_check_rounded,
                iconColor: AppColors.accent,
                title: strings.tspuAuditTitle,
                subtitle: strings.tspuAuditSubtitle,
                onTap: () => context.push(RouteConstants.tspuAudit),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: colors.textSecondary,
                ),
              ),
              _SettingsTile(
                icon: Icons.tune_rounded,
                iconColor: AppColors.primary,
                title: strings.vkTurnCalibrationEntryTitle,
                onTap: () => context.push(RouteConstants.vkTurnCalibration),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: colors.textSecondary,
                ),
              ),
              _SettingsTile(
                icon: Icons.developer_mode_rounded,
                iconColor: AppColors.primary,
                title: strings.devSettingsTitle,
                subtitle: strings.devSettingsNavSubtitle,
                onTap: () => context.push(
                  RouteConstants.devSettings,
                  extra: context.read<ServerListCubit>(),
                ),
              ),
            ],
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

class _PingSettingsCard extends StatelessWidget {
  final bool loaded;
  final DevSettings settings;
  final AppStrings strings;
  final ValueChanged<ServerSortMode> onSortModeChanged;
  final ValueChanged<int> onPingCacheTtlChanged;
  final ValueChanged<PingTarget> onTargetChanged;
  final ValueChanged<int> onTimeoutChanged;
  final ValueChanged<PingThresholds> onThresholdsChanged;
  final ValueChanged<bool> onPingNodeEnabledChanged;

  const _PingSettingsCard({
    required this.loaded,
    required this.settings,
    required this.strings,
    required this.onSortModeChanged,
    required this.onPingCacheTtlChanged,
    required this.onTargetChanged,
    required this.onTimeoutChanged,
    required this.onThresholdsChanged,
    required this.onPingNodeEnabledChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return _SettingsCard(
      child: Column(
        children: [
          ListTile(
            title: Text(
              strings.serverSortModeLabel,
              style: AppTypography.heading(
                '',
                color: colors.textPrimary,
                size: 15,
              ),
            ),
            trailing: DropdownButton<ServerSortMode>(
              value: settings.serverSortMode,
              underline: const SizedBox.shrink(),
              items: ServerSortMode.values
                  .map(
                    (mode) => DropdownMenuItem(
                      value: mode,
                      child: Text(
                        strings.serverSortModeName(mode.name),
                        style: AppTypography.mono(
                          '',
                          color: colors.textPrimary,
                          size: 12,
                        ),
                      ),
                    ),
                  )
                  .toList(),
              onChanged: loaded
                  ? (value) {
                      if (value != null) onSortModeChanged(value);
                    }
                  : null,
            ),
          ),
          const Divider(height: 1),
          ListTile(
            title: Text(
              strings.pingCacheTtlLabel,
              style: AppTypography.heading(
                '',
                color: colors.textPrimary,
                size: 15,
              ),
            ),
            trailing: DropdownButton<int>(
              value: DevSettings.pingCacheTtlOptions.contains(
                    settings.pingCacheTtlMin,
                  )
                  ? settings.pingCacheTtlMin
                  : 30,
              underline: const SizedBox.shrink(),
              items: DevSettings.pingCacheTtlOptions
                  .map(
                    (minutes) => DropdownMenuItem(
                      value: minutes,
                      child: Text(
                        strings.pingCacheTtlName(minutes),
                        style: AppTypography.mono(
                          '',
                          color: colors.textPrimary,
                          size: 12,
                        ),
                      ),
                    ),
                  )
                  .toList(),
              onChanged: loaded
                  ? (value) {
                      if (value != null) onPingCacheTtlChanged(value);
                    }
                  : null,
            ),
          ),
          const Divider(height: 1),
          SwitchListTile(
            title: Text(
              strings.pingNodeEnabledLabel,
              style: AppTypography.heading(
                '',
                color: colors.textPrimary,
                size: 15,
              ),
            ),
            subtitle: Text(
              strings.pingNodeEnabledSubtitle,
              style: AppTypography.label(
                '',
                color: colors.textSecondary,
                size: 12,
              ),
            ),
            value: settings.pingNodeEnabled,
            onChanged: loaded ? onPingNodeEnabledChanged : null,
          ),
          const Divider(height: 1),
          ListTile(
            title: Text(
              strings.pingTargetLabel,
              style: AppTypography.heading(
                '',
                color: colors.textPrimary,
                size: 15,
              ),
            ),
            trailing: DropdownButton<PingTarget>(
              value: settings.pingTarget,
              underline: const SizedBox.shrink(),
              items: PingTarget.values
                  .map(
                    (target) => DropdownMenuItem(
                      value: target,
                      child: Text(
                        target == PingTarget.telegram
                            ? strings.pingTargetTelegram
                            : strings.pingTargetGoogle,
                        style: AppTypography.mono(
                          '',
                          color: colors.textPrimary,
                          size: 12,
                        ),
                      ),
                    ),
                  )
                  .toList(),
              onChanged: loaded
                  ? (value) {
                      if (value != null) onTargetChanged(value);
                    }
                  : null,
            ),
          ),
          const Divider(height: 1),
          ListTile(
            title: Text(
              strings.devSettingsTimeoutLabel,
              style: AppTypography.heading(
                '',
                color: colors.textPrimary,
                size: 15,
              ),
            ),
            subtitle: Text(
              '${settings.urlTestTimeoutSec}s',
              style: AppTypography.mono(
                '',
                color: colors.textSecondary,
                size: 11,
              ),
            ),
            trailing: SizedBox(
              width: 160,
              child: Slider(
                value: settings.urlTestTimeoutSec.toDouble(),
                min: 5,
                max: 30,
                divisions: 25,
                label: '${settings.urlTestTimeoutSec}s',
                onChanged: loaded ? (v) => onTimeoutChanged(v.round()) : null,
              ),
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  strings.pingThresholdLabel,
                  style: AppTypography.heading(
                    '',
                    color: colors.textPrimary,
                    size: 15,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  strings.pingThresholdSubtitle(
                    settings.pingThresholds.greenMaxMs,
                    settings.pingThresholds.yellowMaxMs,
                  ),
                  style: AppTypography.mono(
                    '',
                    color: colors.textSecondary,
                    size: 11,
                  ),
                ),
                const SizedBox(height: 8),
                RangeSlider(
                  values: RangeValues(
                    settings.pingThresholds.greenMaxMs.toDouble(),
                    settings.pingThresholds.yellowMaxMs.toDouble(),
                  ),
                  min: PingThresholds.minMs.toDouble(),
                  max: PingThresholds.maxMs.toDouble(),
                  divisions:
                      ((PingThresholds.maxMs - PingThresholds.minMs) / 50)
                          .round(),
                  labels: RangeLabels(
                    '${settings.pingThresholds.greenMaxMs}',
                    '${settings.pingThresholds.yellowMaxMs}',
                  ),
                  onChanged: loaded
                      ? (values) {
                          onThresholdsChanged(
                            PingThresholds(
                              greenMaxMs: values.start.round(),
                              yellowMaxMs: values.end.round(),
                            ).normalized(),
                          );
                        }
                      : null,
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _ThresholdLegend(
                      color: AppColors.connected,
                      label: strings.pingThresholdGreenLegend,
                    ),
                    _ThresholdLegend(
                      color: AppColors.connecting,
                      label: strings.pingThresholdYellowLegend,
                    ),
                    _ThresholdLegend(
                      color: AppColors.disconnected,
                      label: strings.pingThresholdRedLegend,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ThresholdLegend extends StatelessWidget {
  final Color color;
  final String label;

  const _ThresholdLegend({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: AppTypography.label(
            label,
            color: context.colors.textSecondary,
            size: 10,
          ),
        ),
      ],
    );
  }
}

class _SettingsTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;

  const _SettingsTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    this.subtitle,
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
        subtitle: subtitle != null
            ? Text(
                subtitle!,
                style:
                    AppTypography.mono('', color: colors.textSecondary, size: 11),
              )
            : null,
        trailing: trailing,
      ),
    );
  }
}

/// Lets the user override the app's key theme colors (primary, accent, VPN
/// status colors). Applies live via [ThemeCustomizationCubit] to anything
/// that reads colors through `Theme.of`/`context.colors` — buttons,
/// switches, focus borders, the nav bar, status chips built from these.
///
/// It does *not* reach the many places that reference `AppColors.primary`
/// etc. directly as compile-time constants — those keep the original
/// indigo/teal regardless. A full "any color anywhere" rework would mean
/// replacing every such literal with a theme lookup across the codebase.
class _ColorCustomizationSection extends StatelessWidget {
  const _ColorCustomizationSection();

  @override
  Widget build(BuildContext context) {
    final cubit = context.watch<ThemeCustomizationCubit>();
    final custom = cubit.state;
    final colors = context.colors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(title: 'Цвета оформления'),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Text(
            'Меняет основные цвета интерфейса — кнопки, акценты, статусы. '
            'Часть иконок в приложении зашита жёстко и цвет не меняет.',
            style: AppTypography.mono('', color: colors.textSecondary, size: 11),
          ),
        ),
        _ColorPickTile(
          label: 'Основной цвет',
          color: custom.primary ?? AppColors.primary,
          onPick: (c) => context.read<ThemeCustomizationCubit>().setPrimary(c),
        ),
        _ColorPickTile(
          label: 'Акцент',
          color: custom.accent ?? AppColors.accent,
          onPick: (c) => context.read<ThemeCustomizationCubit>().setAccent(c),
        ),
        _ColorPickTile(
          label: 'Статус: подключено',
          color: custom.connected ?? AppColors.connected,
          onPick: (c) =>
              context.read<ThemeCustomizationCubit>().setConnected(c),
        ),
        _ColorPickTile(
          label: 'Статус: подключение',
          color: custom.connecting ?? AppColors.connecting,
          onPick: (c) =>
              context.read<ThemeCustomizationCubit>().setConnecting(c),
        ),
        _ColorPickTile(
          label: 'Статус: отключено',
          color: custom.disconnected ?? AppColors.disconnected,
          onPick: (c) =>
              context.read<ThemeCustomizationCubit>().setDisconnected(c),
        ),
        if (custom.isCustomized)
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 4),
            child: TextButton.icon(
              onPressed: () =>
                  context.read<ThemeCustomizationCubit>().resetAll(),
              icon: const Icon(Icons.restart_alt_rounded, size: 18),
              label: const Text('Сбросить цвета по умолчанию'),
            ),
          ),
      ],
    );
  }
}

class _ColorPickTile extends StatelessWidget {
  final String label;
  final Color color;
  final ValueChanged<Color> onPick;

  const _ColorPickTile({
    required this.label,
    required this.color,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return _SettingsCard(
      child: ListTile(
        onTap: () => _openPicker(context),
        leading: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: colors.border),
          ),
        ),
        title: Text(
          label,
          style: AppTypography.heading('', color: colors.textPrimary, size: 15),
        ),
        trailing:
            Icon(Icons.chevron_right_rounded, color: colors.textSecondary),
      ),
    );
  }

  Future<void> _openPicker(BuildContext context) async {
    Color picked = color;
    final result = await showDialog<Color>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(label),
        content: SingleChildScrollView(
          child: ColorPicker(
            pickerColor: color,
            onColorChanged: (c) => picked = c,
            enableAlpha: false,
            labelTypes: const [],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, picked),
            child: const Text('Готово'),
          ),
        ],
      ),
    );
    if (result != null) onPick(result);
  }
}
