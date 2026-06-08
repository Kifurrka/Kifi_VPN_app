import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:vless_vpn_app/core/constants/route_constants.dart';
import 'package:vless_vpn_app/core/di/injection.dart';
import 'package:vless_vpn_app/core/localization/app_strings.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/presentation/blocs/locale/locale_cubit.dart';
import 'package:vless_vpn_app/domain/entities/dev_settings.dart';
import 'package:vless_vpn_app/domain/entities/ping_target.dart';
import 'package:vless_vpn_app/domain/usecases/get_dev_settings.dart';
import 'package:vless_vpn_app/domain/usecases/set_dev_settings.dart';
import 'package:vless_vpn_app/presentation/widgets/section_header.dart';
import 'package:vless_vpn_app/presentation/widgets/tech_grid_background.dart';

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
                  SectionHeader(title: strings.devSettingsPingSection),
                  _Card(
                    child: Column(
                      children: PingTarget.values.map((target) {
                        return RadioListTile<PingTarget>(
                          value: target,
                          groupValue: _settings.pingTarget,
                          title: Text(
                            target == PingTarget.telegram
                                ? strings.pingTargetTelegram
                                : strings.pingTargetGoogle,
                            style: AppTypography.heading(
                              '',
                              color: colors.textPrimary,
                              size: 14,
                            ),
                          ),
                          subtitle: Text(
                            target.testUrl,
                            style: AppTypography.mono(
                              '',
                              color: colors.textSecondary,
                              size: 10,
                            ),
                          ),
                          onChanged: (value) {
                            if (value == null) return;
                            _save(_settings.copyWith(pingTarget: value));
                          },
                        );
                      }).toList(),
                    ),
                  ),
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
                  SectionHeader(title: strings.devSettingsTimeoutSection),
                  _Card(
                    child: ListTile(
                      title: Text(
                        strings.devSettingsTimeoutLabel,
                        style: AppTypography.heading(
                          '',
                          color: colors.textPrimary,
                          size: 14,
                        ),
                      ),
                      subtitle: Text(
                        '${_settings.urlTestTimeoutSec}s',
                        style: AppTypography.mono(
                          '',
                          color: colors.textSecondary,
                          size: 11,
                        ),
                      ),
                      trailing: SizedBox(
                        width: 120,
                        child: Slider(
                          value: _settings.urlTestTimeoutSec.toDouble(),
                          min: 5,
                          max: 120,
                          divisions: 23,
                          label: '${_settings.urlTestTimeoutSec}s',
                          onChanged: (value) {
                            _save(
                              _settings.copyWith(
                                urlTestTimeoutSec: value.round(),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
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
