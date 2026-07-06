import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:vless_vpn_app/core/constants/route_constants.dart';
import 'package:vless_vpn_app/core/di/injection.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/presentation/blocs/locale/locale_cubit.dart';
import 'package:vless_vpn_app/domain/entities/dev_settings.dart';
import 'package:vless_vpn_app/domain/usecases/get_dev_settings.dart';
import 'package:vless_vpn_app/domain/usecases/set_dev_settings.dart';
import 'package:vless_vpn_app/presentation/blocs/server_list/server_list_cubit.dart';
import 'package:vless_vpn_app/presentation/widgets/section_header.dart';
import 'package:vless_vpn_app/presentation/widgets/vk_turn_subscription_info_card.dart';
import 'package:vless_vpn_app/presentation/widgets/vk_turn_tunnel_params_card.dart';
import 'package:vless_vpn_app/presentation/widgets/tech_grid_background.dart';
import 'package:vless_vpn_app/services/tunnel_config_storage.dart';

class DevSettingsPage extends StatefulWidget {
  const DevSettingsPage({super.key});

  @override
  State<DevSettingsPage> createState() => _DevSettingsPageState();
}

class _DevSettingsPageState extends State<DevSettingsPage> {
  final _getDevSettings = sl<GetDevSettings>();
  final _setDevSettings = sl<SetDevSettings>();
  final _customUrlController = TextEditingController();

  DevSettings _settings = DevSettings.defaults;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await TunnelConfigStorage.instance.ensureLegacyMigration();
    final settings = await _getDevSettings();
    if (!mounted) return;
    setState(() {
      _settings = settings;
      _customUrlController.text = settings.customPingUrl ?? '';
      _loaded = true;
    });
  }

  Future<void> _save(DevSettings settings) async {
    setState(() => _settings = settings);
    await _setDevSettings(settings);
    if (!mounted) return;
    try {
      await context.read<ServerListCubit>().syncConfigEditingEnabled();
      await context.read<ServerListCubit>().syncVkTurnProxySettings();
    } catch (_) {
      // ServerListCubit may be unavailable outside main shell.
    }
  }

  @override
  void dispose() {
    _customUrlController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final strings = context.strings;

    return TechGridBackground(
      showGlow: false,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: Text(
            strings.devSettingsTitle,
            style: AppTypography.display('', color: colors.textPrimary, size: 22),
          ),
        ),
        body: !_loaded
            ? const Center(
                child: CircularProgressIndicator(color: AppColors.primary),
              )
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  SectionHeader(title: strings.devSettingsCustomUrlSection),
                  _Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TextField(
                            controller: _customUrlController,
                            decoration: InputDecoration(
                              labelText: strings.devSettingsCustomUrlLabel,
                              hintText: strings.devSettingsCustomUrlHint,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            style: AppTypography.mono(
                              '',
                              color: colors.textPrimary,
                              size: 12,
                            ),
                            onSubmitted: (value) {
                              final trimmed = value.trim();
                              _save(
                                trimmed.isEmpty
                                    ? _settings.copyWith(clearCustomPingUrl: true)
                                    : _settings.copyWith(customPingUrl: trimmed),
                              );
                            },
                          ),
                          const SizedBox(height: 8),
                          Text(
                            strings.devSettingsCustomUrlHelp,
                            style: AppTypography.mono(
                              '',
                              color: colors.textSecondary,
                              size: 10,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SectionHeader(title: strings.configEditingTitle),
                  _Card(
                    child: SwitchListTile(
                      title: Text(
                        strings.configEditingTitle,
                        style: AppTypography.heading(
                          '',
                          color: colors.textPrimary,
                          size: 15,
                        ),
                      ),
                      subtitle: Text(
                        strings.configEditingSubtitle,
                        style: AppTypography.mono(
                          '',
                          color: colors.textSecondary,
                          size: 11,
                        ),
                      ),
                      value: _settings.configEditingEnabled,
                      activeThumbColor: AppColors.primary,
                      onChanged: (value) => _save(
                        _settings.copyWith(configEditingEnabled: value),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SectionHeader(title: strings.vkTurnProxyDevSectionTitle),
                  _Card(
                    child: SwitchListTile(
                      title: Text(
                        strings.vkTurnProxySectionVisibleLabel,
                        style: AppTypography.heading(
                          '',
                          color: colors.textPrimary,
                          size: 15,
                        ),
                      ),
                      subtitle: Text(
                        strings.vkTurnProxySectionVisibleSubtitle,
                        style: AppTypography.mono(
                          '',
                          color: colors.textSecondary,
                          size: 11,
                        ),
                      ),
                      value: _settings.vkTurnProxySectionVisible,
                      activeThumbColor: AppColors.primary,
                      onChanged: (value) => _save(
                        _settings.copyWith(vkTurnProxySectionVisible: value),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const SectionHeader(title: 'VK TURN · подписка'),
                  const VkTurnSubscriptionInfoCard(),
                  const SizedBox(height: 8),
                  SectionHeader(title: strings.vkTurnProxyTunnelParamsTitle),
                  const VkTurnTunnelParamsCard(),
                  const SizedBox(height: 16),
                  Center(
                    child: TextButton(
                      onPressed: () => context.go(RouteConstants.settings),
                      child: Text(strings.backToSettings),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  final Widget child;

  const _Card({required this.child});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: colors.border),
        color: colors.card,
      ),
      child: child,
    );
  }
}
